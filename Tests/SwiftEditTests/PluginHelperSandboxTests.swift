import Foundation
import Testing

/// Spike S1 / REQ-002: the ad-hoc signed, sandboxed helper loads an ad-hoc plugin library.
/// Signs and launches real processes; never gated, because `[Security]` tests also run in the release pipeline.
@Suite("PluginHelperSandboxTests", .serialized)
struct PluginHelperSandboxTests {
    private static var initialize: [String: Any] {
        ["id": 1, "method": "initialize", "params": ["protocolVersions": [1]]]
    }

    @Test("P1: ad-hoc helper loads ad-hoc library and answers initialized")
    func p1SandboxedHelperLoadsLibrary() throws {
        let stage = try PluginSandboxStage.make()
        defer { stage.remove() }
        let helper = try PluginHelperProbe(stage: stage)

        try helper.send(Self.initialize)
        let answer = try helper.receive()

        #expect(answer["method"] as? String == "initialized")
        #expect((answer["result"] as? [String: Any])?["protocolVersion"] as? Int == 1)
        #expect(helper.finish() == 0)
    }

    @Test("N1 [Security]: the sandbox denies reading ~/Documents and opening a TCP connection")
    func n1SandboxDeniesHomeAndNetwork() throws {
        let stage = try PluginSandboxStage.make()
        defer { stage.remove() }
        let listener = try LoopbackListener.open()
        defer { listener.close() }
        let helper = try PluginHelperProbe(stage: stage)
        defer { _ = helper.finish() }

        try helper.send(Self.initialize)
        _ = try helper.receive()
        try helper.send(["id": 2, "method": "action.invoke", "params": ["action": "fixture.probeSandbox", "port": listener.port]])
        let result = try #require(try helper.receive()["result"] as? [String: Any])

        #expect(result["documents"] as? String == "denied")
        #expect(result["network"] as? String == "denied")
    }

    @Test("N2 [Security]: an unsigned library is refused with libraryRejected and no frame")
    func n2UnsignedLibraryRefused() throws {
        let stage = try PluginSandboxStage.make(signingLibrary: false)
        defer { stage.remove() }
        let helper = try PluginHelperProbe(stage: stage)

        #expect(throws: PluginHarnessError.self) { try helper.receive() }
        #expect(helper.finish() == 65)
    }

    @Test("N2 [Security]: a signed library without the entry symbol is refused with entryPointMissing")
    func n2MissingEntryPointRefused() throws {
        let stage = try PluginSandboxStage.make(exportingEntryPoint: false)
        defer { stage.remove() }
        let helper = try PluginHelperProbe(stage: stage)

        #expect(throws: PluginHarnessError.self) { try helper.receive() }
        #expect(helper.finish() == 67)
    }
}
