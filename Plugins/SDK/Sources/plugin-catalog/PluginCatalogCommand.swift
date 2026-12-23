import Foundation

/// `plugin-catalog` command line.
///
/// ```text
/// plugin-catalog merge  --input <dir> --base-url <https://github.com/...> --output <index.json>
/// plugin-catalog sign   --catalog <index.json> --output <index.json.sig>   (key: PLUGIN_CATALOG_SIGNING_KEY)
/// plugin-catalog verify --catalog <index.json> --signature <index.json.sig> --public-key <file>
/// plugin-catalog keygen --public-key-out <file>                             (private key on stdout, once)
/// plugin-catalog sign-file   --file <archive> --output <archive.sig>       (key: PLUGIN_CATALOG_SIGNING_KEY)
/// plugin-catalog verify-file --file <archive> --signature <archive.sig> --public-key <file>
/// ```
///
/// `sign-file` / `verify-file` produce the same detached Ed25519 signature for any regular file up to 512 MiB,
/// such as the app release zip; the same key signs the plugin catalog.
///
/// Exit codes: `0` success, `1` invalid input, key or signature, `2` usage error.
/// The private key is read only from the environment, so it never appears in argv, a file or a log.
@main
struct PluginCatalogCommand {
    static let signingKeyVariable = "PLUGIN_CATALOG_SIGNING_KEY"

    static func main() {
        let status = run(
            Array(CommandLine.arguments.dropFirst()),
            environment: ProcessInfo.processInfo.environment,
            out: { print($0) },
            err: { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }
        )
        exit(status)
    }

    private struct UsageError: Error {}

    static func run(_ arguments: [String], environment: [String: String], out: (String) -> Void, err: (String) -> Void) -> Int32 {
        guard let command = arguments.first else {
            err("usage: plugin-catalog merge|sign|verify|sign-file|verify-file|keygen [options]")
            return 2
        }
        do {
            let options = try parse(Array(arguments.dropFirst()))
            switch command {
            case "merge":
                try merge(options)
            case "sign":
                try sign(options, key: environment[signingKeyVariable])
            case "verify":
                try verify(options)
                out("signature valid")
            case "sign-file":
                try signFile(options, key: environment[signingKeyVariable])
            case "verify-file":
                try verifyFile(options)
                out("signature valid")
            case "keygen":
                let keys = CatalogSigner.keygen()
                try write(Data((keys.publicKey + "\n").utf8), to: try value("--public-key-out", in: options))
                out(keys.privateKey)
            default:
                throw UsageError()
            }
            return 0
        } catch let error as CatalogError {
            err("plugin-catalog: \(error)")
            return 1
        } catch is UsageError {
            err("usage: plugin-catalog merge|sign|verify|sign-file|verify-file|keygen [options]")
            return 2
        } catch {
            // File errors: only the type name, because descriptions can hold paths.
            err("plugin-catalog: \(type(of: error))")
            return 1
        }
    }

    private static func merge(_ options: [String: String]) throws {
        let base = try value("--base-url", in: options)
        let outputPath = try value("--output", in: options)
        let folder = URL(fileURLWithPath: try value("--input", in: options), isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        let metadata = try files.map { try read($0) }
        let catalog = try CatalogBuilder.merge(metadata: metadata, baseURL: base)
        try write(catalog, to: outputPath)
    }

    private static func sign(_ options: [String: String], key: String?) throws {
        let catalogPath = try value("--catalog", in: options)
        let outputPath = try value("--output", in: options)
        let signature = try CatalogSigner.sign(catalog: try read(URL(fileURLWithPath: catalogPath)), privateKey: key)
        try write(Data((signature + "\n").utf8), to: outputPath)
    }

    private static func verify(_ options: [String: String]) throws {
        // All options first, so a missing one is a usage error rather than a file error.
        let catalogPath = try value("--catalog", in: options)
        let signaturePath = try value("--signature", in: options)
        let publicKeyPath = try value("--public-key", in: options)
        let catalog = try read(URL(fileURLWithPath: catalogPath))
        let signature = String(decoding: try read(URL(fileURLWithPath: signaturePath)), as: UTF8.self)
        let publicKey = String(decoding: try read(URL(fileURLWithPath: publicKeyPath)), as: UTF8.self)
        try CatalogSigner.verify(catalog: catalog, signature: signature, publicKey: publicKey)
    }

    private static func signFile(_ options: [String: String], key: String?) throws {
        let filePath = try value("--file", in: options)
        let outputPath = try value("--output", in: options)
        let signature = try CatalogSigner.sign(catalog: try SigningInput.read(URL(fileURLWithPath: filePath)), privateKey: key)
        try write(Data((signature + "\n").utf8), to: outputPath)
    }

    private static func verifyFile(_ options: [String: String]) throws {
        let filePath = try value("--file", in: options)
        let signaturePath = try value("--signature", in: options)
        let publicKeyPath = try value("--public-key", in: options)
        let file = try SigningInput.read(URL(fileURLWithPath: filePath))
        let signature = String(decoding: try read(URL(fileURLWithPath: signaturePath)), as: UTF8.self)
        let publicKey = String(decoding: try read(URL(fileURLWithPath: publicKeyPath)), as: UTF8.self)
        try CatalogSigner.verify(catalog: file, signature: signature, publicKey: publicKey)
    }

    /// Reads a file after checking its size, so an oversized input is refused before it is loaded (`API-005`).
    private static func read(_ url: URL) throws -> Data {
        let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        guard size <= CatalogBuilder.maximumByteCount else { throw CatalogError.tooLarge }
        return try Data(contentsOf: url)
    }

    private static func write(_ data: Data, to path: String) throws {
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    private static func parse(_ arguments: [String]) throws -> [String: String] {
        guard arguments.count.isMultiple(of: 2) else { throw UsageError() }
        var options: [String: String] = [:]
        for index in stride(from: 0, to: arguments.count, by: 2) {
            let name = arguments[index]
            guard name.hasPrefix("--") else { throw UsageError() }
            options[name] = arguments[index + 1]
        }
        return options
    }

    private static func value(_ name: String, in options: [String: String]) throws -> String {
        guard let value = options[name], !value.isEmpty else { throw UsageError() }
        return value
    }
}
