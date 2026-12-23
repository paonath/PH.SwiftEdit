import Foundation
import SwiftEditPluginCore
import SwiftEditPluginProtocol
import SwiftEditPluginTesting
import Testing

/// Change 049 REQ-002 (plugin-sdk-and-distribution): the public in-memory harness for plugin tests.
@Suite("PluginTestHarnessTests")
struct PluginTestHarnessTests {
    private struct StoragePlugin: SwiftEditPlugin {
        private struct Failure: Error {}

        func handle(action: String, params: PluginValue, context: PluginContext) throws -> PluginValue {
            switch action {
            case "list":
                return try context.request("storage.list")
            case "read":
                return try context.request("storage.read", params: ["path": params["path"] ?? .null])
            case "save":
                return try context.request("storage.write", params: ["path": "c.md", "content": "new"])
            case "boom":
                throw Failure()
            case "net":
                return try context.request("http.request", params: ["url": "https://example.com"])
            default:
                throw PluginErrorPayload(code: .methodNotFound)
            }
        }
    }

    private static let manifest = try! PluginManifest.decode(Data("""
    {"schemaVersion":1,"id":"it.ph.harness","name":"Harness","version":"1.0.0",
     "protocolVersion":{"min":1,"max":1},"entry":"harness.dylib","capabilities":["storage"]}
    """.utf8))

    private static func harness(_ files: [String: String] = [:]) -> (PluginTestHarness, FakePluginHost) {
        let host = FakePluginHost(files: files.mapValues { Data($0.utf8) })
        return (PluginTestHarness(plugin: StoragePlugin(), manifest: manifest, host: host), host)
    }

    @Test("P3: an action listing storage receives the fake files and the request is recorded")
    func p3ActionWithFakeStorage() throws {
        // GIVEN a fake host holding a.md and b.md
        let (harness, _) = Self.harness(["a.md": "A", "b.md": "B"])

        // WHEN the list action runs
        let result = try harness.invoke("list").get()

        // THEN both names are returned and one storage.list request was recorded
        guard case .array(let entries) = result["entries"] ?? .null else {
            Issue.record("no entries in \(result)")
            return
        }
        #expect(entries.compactMap { $0["name"]?.stringValue } == ["a.md", "b.md"])
        #expect(harness.recordedRequests.map(\.method) == ["storage.list"])
    }

    @Test("P3: read returns file content and write updates the fake host")
    func p3ReadAndWrite() throws {
        // GIVEN a fake host holding a.md
        let (harness, host) = Self.harness(["a.md": "hello"])

        // WHEN reading a.md and saving c.md
        let read = try harness.invoke("read", params: ["path": "a.md"]).get()
        _ = try harness.invoke("save").get()

        // THEN the content is returned and c.md exists in the fake host
        #expect(read["content"] == "hello")
        #expect(host.files["c.md"] == Data("new".utf8))
    }

    @Test("N3: unknown action, throwing handler and unserved host method answer typed errors")
    func n3TypedErrors() {
        // GIVEN the harness
        let (harness, _) = Self.harness()

        // WHEN invoking an unknown action, a throwing handler and an action calling http.request
        let unknown = harness.invoke("missing")
        let boom = harness.invoke("boom")
        let net = harness.invoke("net")

        // THEN each fails with the expected code and the runtime keeps serving
        #expect(unknown == .failure(PluginErrorPayload(code: .methodNotFound)))
        #expect((try? boom.get()) == nil)
        if case .failure(let error) = boom { #expect(error.code == .pluginError) }
        if case .failure(let error) = net { #expect(error.code == .methodNotFound) } else { Issue.record("net succeeded") }
        #expect(harness.recordedRequests.map(\.method) == ["http.request"])
    }

    @Test("N3: a read of a missing file answers storageFailure")
    func n3MissingFile() {
        // GIVEN an empty fake host
        let (harness, _) = Self.harness()

        // WHEN reading a missing file
        let result = harness.invoke("read", params: ["path": "nope.md"])

        // THEN the host answer is a storage failure
        if case .failure(let error) = result { #expect(error.code == .storageFailure) } else { Issue.record("read succeeded") }
    }
}
