import Foundation
import Testing
import SwiftEditPluginProtocol
@testable import SwiftEditCore
@testable import SwiftEditUI

/// REQ-007: the broker never reads or writes outside the plugin data folder.
@Suite("PluginStorageBrokerTests")
struct PluginStorageBrokerTests {
    private struct Sandbox {
        let base: URL
        let data: URL
        let outside: URL

        init() throws {
            base = FileManager.default.temporaryDirectory.appendingPathComponent("broker-\(UUID().uuidString)")
            data = base.appendingPathComponent("data")
            outside = base.appendingPathComponent("outside")
            try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
            for name in ["a", "b", "c"] {
                try Data("# \(name)\n".utf8).write(to: data.appendingPathComponent("\(name).md"))
            }
            try Data("secret".utf8).write(to: outside.appendingPathComponent("secret.md"))
            try FileManager.default.createSymbolicLink(at: data.appendingPathComponent("link"), withDestinationURL: outside)
            try FileManager.default.createSymbolicLink(
                at: data.appendingPathComponent("link.md"),
                withDestinationURL: outside.appendingPathComponent("secret.md")
            )
        }

        var broker: PluginStorageBroker { PluginStorageBroker(rootURL: data) }

        func remove() {
            try? FileManager.default.removeItem(at: base)
        }

        func outsideContents() throws -> [String: String] {
            try FileManager.default.contentsOfDirectory(atPath: outside.path).reduce(into: [:]) { contents, name in
                contents[name] = try String(contentsOf: outside.appendingPathComponent(name), encoding: .utf8)
            }
        }
    }

    @Test("P1: list, batch prefix read and atomic write inside the data folder")
    func p1DataFolderAccess() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.remove() }
        let services = PluginStorageServices.make(broker: sandbox.broker)

        let listed = try await services("storage.list", [:])
        let prefixes = try await services("storage.readPrefix", ["paths": ["a.md", "b.md", "c.md"], "maxBytes": 65_536])
        _ = try await services("storage.write", ["path": "sub/d.md", "content": "# d\n"])
        let written = try await services("storage.read", ["path": "sub/d.md"])

        #expect(listed == ["entries": [
            ["name": "a.md", "directory": false, "size": 4],
            ["name": "b.md", "directory": false, "size": 4],
            ["name": "c.md", "directory": false, "size": 4],
        ]])
        #expect(prefixes == ["items": [
            ["path": "a.md", "content": "# a\n"],
            ["path": "b.md", "content": "# b\n"],
            ["path": "c.md", "content": "# c\n"],
        ]])
        #expect(written == ["content": "# d\n"])
    }

    @Test("P1: a prefix read returns at most the requested bytes")
    func p1PrefixIsBounded() throws {
        let sandbox = try Sandbox()
        defer { sandbox.remove() }

        #expect(try sandbox.broker.readPrefixes(of: ["a.md"], maximumBytes: 3) == [Data("# a".utf8)])
    }

    @Test("N1 [Security]: escapes are rejected and nothing outside the folder is touched", arguments: [
        "../outside/secret.md", "/etc/hosts", "sub/../../outside/secret.md", "link/secret.md", "link.md", "./a.md", "", "a//b",
    ])
    func n1EscapesRejected(path: String) throws {
        let sandbox = try Sandbox()
        defer { sandbox.remove() }

        #expect(throws: PluginStorageError.scopeViolation) { try sandbox.broker.readContent(of: path) }
        #expect(throws: PluginStorageError.scopeViolation) { try sandbox.broker.readPrefixes(of: [path], maximumBytes: 16) }
        #expect(throws: PluginStorageError.scopeViolation) { try sandbox.broker.writeContent(Data("x".utf8), to: path) }
        #expect(try sandbox.outsideContents() == ["secret.md": "secret"])
    }

    @Test("N1 [Security]: a refused request answers storageScopeViolation without the path")
    func n1ServiceErrorHasNoPath() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.remove() }
        let services = PluginStorageServices.make(broker: sandbox.broker)

        await #expect(throws: PluginErrorPayload(code: .storageScopeViolation)) {
            _ = try await services("storage.list", ["path": "link"])
        }
        await #expect(throws: PluginErrorPayload(code: .methodNotFound)) {
            _ = try await services("storage.delete", ["path": "a.md"])
        }
        await #expect(throws: PluginErrorPayload(code: .invalidParams)) {
            _ = try await services("storage.read", [:])
        }
    }

    @Test("N1 [Security]: files above 1 MiB are neither read nor written, and a symlinked root is refused")
    func n1SizeCapsAndSymlinkedRoot() throws {
        let sandbox = try Sandbox()
        defer { sandbox.remove() }
        let oversized = Data(count: 1024 * 1024 + 1)
        try oversized.write(to: sandbox.data.appendingPathComponent("big.md"))
        let linkedRoot = sandbox.base.appendingPathComponent("linked-root")
        try FileManager.default.createSymbolicLink(at: linkedRoot, withDestinationURL: sandbox.data)

        #expect(throws: PluginStorageError.tooLarge) { try sandbox.broker.readContent(of: "big.md") }
        #expect(throws: PluginStorageError.tooLarge) { try sandbox.broker.writeContent(oversized, to: "new.md") }
        #expect(throws: PluginStorageError.scopeViolation) { try PluginStorageBroker(rootURL: linkedRoot).readContent(of: "a.md") }
    }
}
