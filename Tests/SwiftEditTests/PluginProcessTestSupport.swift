import Foundation

private final class PluginProductsToken {}

/// Failure of the local-only real-process plugin harness.
struct PluginHarnessError: Error, CustomStringConvertible {
    let description: String
}

/// Stages the built helper and fixture dylib in a unique temporary folder and signs them ad hoc.
///
/// The helper is copied next to the plugin folder because its sandbox only reads its own directory
/// and `~/.SwiftEdit/plugins/`; the real `~/.SwiftEdit` is never touched.
struct PluginSandboxStage {
    static let manifestJSON = """
    {"schemaVersion":1,"id":"it.ph.fixture","name":"Fixture","version":"1.0.0",\
    "protocolVersion":{"min":1,"max":1},"entry":"fixture.dylib","capabilities":[]}
    """

    let root: URL
    let helperURL: URL
    let libraryURL: URL

    static func make(signingLibrary: Bool = true, exportingEntryPoint: Bool = true) throws -> PluginSandboxStage {
        let products = Bundle(for: PluginProductsToken.self).bundleURL.deletingLastPathComponent()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("swiftedit-plugin-\(UUID().uuidString)")
        let folder = root.appendingPathComponent("plugins/it.ph.fixture")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stage = PluginSandboxStage(
            root: root,
            helperURL: root.appendingPathComponent("SwiftEditPluginHost"),
            libraryURL: folder.appendingPathComponent("fixture.dylib")
        )
        try FileManager.default.copyItem(at: products.appendingPathComponent("SwiftEditPluginHost"), to: stage.helperURL)
        try FileManager.default.copyItem(at: products.appendingPathComponent("libSwiftEditPluginFixture.dylib"), to: stage.libraryURL)
        if !exportingEntryPoint {
            try buildLibraryWithoutEntryPoint(at: stage.libraryURL)
        }
        let entitlements = RepoRootLocator.rootURL.appendingPathComponent("XcodeApp/PH.SwiftEdit.PluginHost.entitlements")
        try codesign(["-f", "-s", "-", "--options", "runtime", "--entitlements", entitlements.path, stage.helperURL.path])
        try codesign(signingLibrary ? ["-f", "-s", "-", stage.libraryURL.path] : ["--remove-signature", stage.libraryURL.path])
        return stage
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }

    private static func buildLibraryWithoutEntryPoint(at url: URL) throws {
        let source = url.deletingLastPathComponent().appendingPathComponent("empty.c")
        try Data("int swiftedit_unrelated(void) { return 0; }\n".utf8).write(to: source)
        try run("/usr/bin/xcrun", ["clang", "-dynamiclib", "-o", url.path, source.path])
    }

    private static func codesign(_ arguments: [String]) throws {
        try run("/usr/bin/codesign", arguments)
    }

    private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw PluginHarnessError(description: "\(tool) failed with \(process.terminationStatus)")
        }
    }
}

/// One running helper with a minimal framed JSON client and a hard read deadline.
final class PluginHelperProbe {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var buffer = Data()

    init(stage: PluginSandboxStage) throws {
        process.executableURL = stage.helperURL
        process.arguments = [stage.libraryURL.path, PluginSandboxStage.manifestJSON]
        process.standardInput = input
        process.standardOutput = output
        try process.run()
    }

    func send(_ message: [String: Any]) throws {
        let body = try JSONSerialization.data(withJSONObject: message)
        var frame = Data("Content-Length: \(body.count)\r\n\r\n".utf8)
        frame.append(body)
        try input.fileHandleForWriting.write(contentsOf: frame)
    }

    func receive(timeout: TimeInterval = 10) throws -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let message = try nextBufferedMessage() {
                return message
            }
            var descriptor = pollfd(fd: output.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
            if poll(&descriptor, 1, 100) > 0 {
                var chunk = [UInt8](repeating: 0, count: 4096)
                let count = read(descriptor.fd, &chunk, chunk.count)
                guard count > 0 else { break }
                buffer.append(contentsOf: chunk[0..<count])
            }
        }
        throw PluginHarnessError(description: "no frame from helper")
    }

    /// Closes stdin and returns the helper exit status.
    func finish() -> Int32 {
        try? input.fileHandleForWriting.close()
        let watchdog = DispatchWorkItem { [process] in process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 10, execute: watchdog)
        process.waitUntilExit()
        watchdog.cancel()
        return process.terminationStatus
    }

    private func nextBufferedMessage() throws -> [String: Any]? {
        guard let separator = buffer.range(of: Data("\r\n\r\n".utf8)),
              let header = String(data: buffer[buffer.startIndex..<separator.lowerBound], encoding: .utf8),
              let length = Int(header.replacingOccurrences(of: "Content-Length: ", with: "")),
              buffer.distance(from: separator.upperBound, to: buffer.endIndex) >= length else {
            return nil
        }
        let body = buffer[separator.upperBound..<buffer.index(separator.upperBound, offsetBy: length)]
        buffer = Data(buffer[body.endIndex...])
        return try JSONSerialization.jsonObject(with: Data(body)) as? [String: Any]
    }
}

/// Loopback listener: a connection that would succeed without a sandbox.
struct LoopbackListener {
    let descriptor: Int32
    let port: Int

    static func open() throws -> LoopbackListener {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let status = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { rebound in
                bind(descriptor, rebound, length) == 0 && listen(descriptor, 4) == 0
                    && getsockname(descriptor, rebound, &length) == 0
            }
        }
        guard status else { throw PluginHarnessError(description: "cannot open loopback listener") }
        return LoopbackListener(descriptor: descriptor, port: Int(UInt16(bigEndian: address.sin_port)))
    }

    func close() {
        _ = Darwin.close(descriptor)
    }
}
