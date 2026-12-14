import Foundation
import Testing
import SwiftEditPluginCore
import SwiftEditPluginFixture
import SwiftEditPluginProtocol

/// In-memory transport: a scripted host on one side, the recorded plugin output on the other.
final class ScriptedPluginTransport: PluginTransport {
    private var incoming: [PluginMessage]
    private(set) var sent: [PluginMessage] = []

    init(_ incoming: [PluginMessage]) {
        self.incoming = incoming
    }

    func receive() -> PluginMessage? {
        incoming.isEmpty ? nil : incoming.removeFirst()
    }

    func send(_ message: PluginMessage) {
        sent.append(message)
    }
}

/// REQ-005: negotiation, routing and typed errors of `SwiftEditPluginCore`.
@Suite("PluginCoreRuntimeTests")
struct PluginCoreRuntimeTests {
    private static func initialize(versions: PluginValue = [1], logLevel: String = "info") -> PluginMessage {
        PluginMessage(id: 1, method: "initialize", params: ["protocolVersions": versions, "logLevel": .string(logLevel)])
    }

    private static func invoke(_ action: String, id: Int = 2, text: String = "hi") -> PluginMessage {
        PluginMessage(id: id, method: "action.invoke", params: ["action": .string(action), "text": .string(text)])
    }

    private static func run(_ messages: [PluginMessage]) throws -> [PluginMessage] {
        let manifest = try PluginManifest.decode(Data("""
        {"schemaVersion":1,"id":"it.ph.fixture","name":"Fixture","version":"1.0.0",
         "protocolVersion":{"min":1,"max":1},"entry":"fixture.dylib","capabilities":[]}
        """.utf8))
        let transport = ScriptedPluginTransport(messages)
        PluginRuntime(plugin: FixturePlugin(), manifest: manifest, transport: transport).run()
        return transport.sent
    }

    @Test("P1: initialize negotiates version 1 and action.invoke is routed with the same id")
    func p1ActionRoutedToPlugin() throws {
        let sent = try Self.run([Self.initialize(versions: [1, 9]), Self.invoke("fixture.echo", id: 42)])

        #expect(sent.first == PluginMessage(id: 1, method: "initialized", result: ["protocolVersion": 1]))
        #expect(sent.last == PluginMessage(id: 42, result: ["text": "hi"]))
    }

    @Test("P1: a plugin request to the host returns the host answer")
    func p1PluginCallsHost() throws {
        let answer = PluginMessage(id: 1, result: ["entries": ["a.md"]])

        let sent = try Self.run([Self.initialize(), Self.invoke("fixture.list"), answer])

        #expect(sent[1].method == "storage.list")
        #expect(sent[2] == PluginMessage(id: 2, result: ["entries": ["a.md"]]))
    }

    @Test("N1: unknown method, unknown action and a throwing handler answer typed errors and keep serving")
    func n1ErrorsKeepServing() throws {
        let sent = try Self.run([
            Self.initialize(),
            PluginMessage(id: 2, method: "menu.unknown"),
            Self.invoke("fixture.missing", id: 3),
            Self.invoke("fixture.throw", id: 4),
            Self.invoke("fixture.echo", id: 5),
        ])

        #expect(sent.map(\.error?.code) == [nil, .methodNotFound, .methodNotFound, .pluginError, nil])
        #expect(sent.map(\.id) == [1, 2, 3, 4, 5])
    }

    @Test("N1 [Security]: no common protocol version answers unsupportedProtocol")
    func n1NoCommonVersion() throws {
        let sent = try Self.run([Self.initialize(versions: [7])])

        #expect(sent.map(\.error?.code) == [.unsupportedProtocol])
    }

    @Test("P1: log messages below the configured level are never serialised", arguments: [
        ("debug", ["debug", "info"]), ("info", ["info"]), ("error", []),
    ])
    func p1LogLevelGate(level: String, expected: [String]) throws {
        let sent = try Self.run([Self.initialize(logLevel: level), Self.invoke("fixture.log")])

        let logged = sent.filter { $0.method == "log" }.compactMap { $0.params?["level"]?.stringValue }
        #expect(logged == expected)
    }

    @Test("P1: shutdown is acknowledged and stops the loop")
    func p1ShutdownStopsLoop() throws {
        let sent = try Self.run([Self.initialize(), PluginMessage(id: 2, method: "shutdown"), Self.invoke("fixture.echo", id: 3)])

        #expect(sent.map(\.id) == [1, 2])
    }
}
