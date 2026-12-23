import CryptoKit
import Foundation
import SwiftEditPluginProtocol

/// Why a catalog operation failed. Cases carry no value, so no key, path or input text reaches a log (`API-006`, `SEC-005`).
enum CatalogError: Error, Equatable, CustomStringConvertible {
    case tooLarge, malformed, invalidID, invalidVersion, invalidSHA256, invalidURL, duplicateEntry
    case missingKey, invalidKey, badSignature
    case fileTooLarge, notRegularFile

    var description: String {
        switch self {
        case .tooLarge: "input larger than 1 MiB"
        case .malformed: "input is not valid metadata JSON"
        case .invalidID: "plugin id is not valid"
        case .invalidVersion: "plugin version is not a semantic version"
        case .invalidSHA256: "sha256 is not 64 lowercase hex characters"
        case .invalidURL: "download URL must start with https://github.com/"
        case .duplicateEntry: "the same plugin version appears twice"
        case .missingKey: "PLUGIN_CATALOG_SIGNING_KEY is not set"
        case .invalidKey: "key is not a base64 32-byte Ed25519 key"
        case .badSignature: "signature does not match the signed bytes"
        case .fileTooLarge: "file larger than 512 MiB"
        case .notRegularFile: "input is not a regular file"
        }
    }
}

/// One plugin in `index.json` schema version 1.
struct CatalogEntry: Codable, Equatable {
    let id: String
    let name: String
    let version: String
    let kind: String
    let protocolVersion: PluginProtocolRange
    let minAppVersion: String?
    let url: String
    let sha256: String
    let size: Int
    let capabilities: [String]
}

/// `index.json` schema version 1.
struct CatalogDocument: Codable, Equatable {
    var schemaVersion = 1
    let plugins: [CatalogEntry]
}

/// Metadata JSON written by `package-plugin.sh` next to each zip.
private struct PluginMetadata: Decodable {
    let id: String
    let name: String
    let version: String
    let kind: String
    let protocolVersion: PluginProtocolRange
    let minAppVersion: String?
    let file: String
    let sha256: String
    let size: Int
    let capabilities: [String]
}

/// Builds `index.json` from per-plugin metadata.
enum CatalogBuilder {
    /// Upper bound for every input and for the merged catalog (`API-005`).
    static let maximumByteCount = 1_048_576
    private static let allowedURLPrefix = "https://github.com/"

    /// Keeps the highest version per id, sorts by id and encodes with sorted keys, so the bytes
    /// (and therefore the signature) depend only on the content, never on input order.
    static func merge(metadata: [Data], baseURL: String) throws(CatalogError) -> Data {
        let base = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
        guard base.hasPrefix(allowedURLPrefix) else { throw .invalidURL }
        var latest: [String: CatalogEntry] = [:]
        var seen: Set<String> = []
        for data in metadata {
            let entry = try entry(from: data, base: base)
            guard seen.insert("\(entry.id)@\(entry.version)").inserted else { throw .duplicateEntry }
            if let current = latest[entry.id], !SemanticVersion.isNewer(entry.version, than: current.version) { continue }
            latest[entry.id] = entry
        }
        let document = CatalogDocument(plugins: latest.keys.sorted().compactMap { latest[$0] })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        guard let output = try? encoder.encode(document), output.count <= maximumByteCount else { throw .tooLarge }
        return output
    }

    private static func entry(from data: Data, base: String) throws(CatalogError) -> CatalogEntry {
        guard data.count <= maximumByteCount else { throw .tooLarge }
        guard let item = try? JSONDecoder().decode(PluginMetadata.self, from: data) else { throw .malformed }
        guard PluginManifest.isValidID(item.id) else { throw .invalidID }
        guard PluginManifest.isSemanticVersion(item.version) else { throw .invalidVersion }
        if let minimum = item.minAppVersion, !PluginManifest.isSemanticVersion(minimum) { throw .invalidVersion }
        guard item.sha256.wholeMatch(of: /[0-9a-f]{64}/) != nil else { throw .invalidSHA256 }
        guard item.file == "\(item.id)-\(item.version).zip" else { throw .malformed }
        // Plugin tags look like plugin/<id>/v<version>; GitHub serves their assets under that path.
        let url = "\(base)/plugin/\(item.id)/v\(item.version)/\(item.file)"
        guard url.hasPrefix(allowedURLPrefix), URL(string: url)?.host == "github.com" else { throw .invalidURL }
        return CatalogEntry(
            id: item.id, name: item.name, version: item.version, kind: item.kind,
            protocolVersion: item.protocolVersion, minAppVersion: item.minAppVersion,
            url: url, sha256: item.sha256, size: item.size, capabilities: item.capabilities
        )
    }
}

/// Ed25519 signing of the exact catalog bytes; keys are base64 of the 32-byte raw representation.
enum CatalogSigner {
    static func keygen() -> (privateKey: String, publicKey: String) {
        let key = Curve25519.Signing.PrivateKey()
        return (key.rawRepresentation.base64EncodedString(), key.publicKey.rawRepresentation.base64EncodedString())
    }

    /// - Returns: The base64 signature, written as `index.json.sig`.
    static func sign(catalog: Data, privateKey: String?) throws(CatalogError) -> String {
        guard let privateKey, !privateKey.isEmpty else { throw .missingKey }
        guard let raw = Data(base64Encoded: privateKey.trimmingCharacters(in: .whitespacesAndNewlines)),
              let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else {
            throw .invalidKey
        }
        guard let signature = try? key.signature(for: catalog) else { throw .invalidKey }
        return signature.base64EncodedString()
    }

    static func verify(catalog: Data, signature: String, publicKey: String) throws(CatalogError) {
        guard let raw = Data(base64Encoded: publicKey.trimmingCharacters(in: .whitespacesAndNewlines)),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw) else {
            throw .invalidKey
        }
        guard let bytes = Data(base64Encoded: signature.trimmingCharacters(in: .whitespacesAndNewlines)),
              key.isValidSignature(bytes, for: catalog) else {
            throw .badSignature
        }
    }
}

/// Input of `sign-file` / `verify-file`: release archives are larger than the 1 MiB catalog limit, so they get
/// their own ceiling. Only regular files are read, never through a symbolic link (`SEC-003`, `API-005`).
enum SigningInput {
    static let maximumByteCount = 512 * 1024 * 1024

    static func read(_ url: URL, limit: Int = maximumByteCount) throws -> Data {
        // attributesOfItem does not follow a final symbolic link, so a link reports .typeSymbolicLink here.
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else { throw CatalogError.notRegularFile }
        guard let size = attributes[.size] as? Int, size <= limit else { throw CatalogError.fileTooLarge }
        return try Data(contentsOf: url, options: .mappedIfSafe)
    }
}

/// Precedence of semantic versions (SemVer 2.0.0 section 11), enough to pick the latest release.
enum SemanticVersion {
    static func isNewer(_ lhs: String, than rhs: String) -> Bool {
        let left = parts(lhs)
        let right = parts(rhs)
        if left.core != right.core {
            return left.core.lexicographicallyPrecedes(right.core) == false
        }
        switch (left.preRelease, right.preRelease) {
        case (nil, nil): return false
        case (nil, _): return true
        case (_, nil): return false
        case let (l?, r?): return l.compare(r, options: .numeric) == .orderedDescending
        }
    }

    private static func parts(_ version: String) -> (core: [Int], preRelease: String?) {
        let withoutBuild = version.split(separator: "+", maxSplits: 1).first.map(String.init) ?? version
        let pieces = withoutBuild.split(separator: "-", maxSplits: 1).map(String.init)
        let core = pieces[0].split(separator: ".").map { Int($0) ?? 0 }
        return (core, pieces.count > 1 ? pieces[1] : nil)
    }
}
