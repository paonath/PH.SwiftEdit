import Foundation
import Testing
import SwiftEditPluginProtocol
@testable import SwiftEditUI

/// Local-only smoke test of the supervisor over the real sandboxed helper.
@Suite("PluginSupervisorProcessTests", .serialized, .enabled(if: ReleasePipelineTestGate.shouldRunE2EUIAndStressTests))
struct PluginSupervisorProcessTests {

    @Test("P1: the real helper answers, survives a crash with a restart and shuts down")
    func p1RealProcessLifecycle() async throws {
        let stage = try PluginSandboxStage.make()
        defer { stage.remove() }
        let recorder = PluginSupervisorRecorder()
        let spec = PluginLaunchSpec(helperURL: stage.helperURL, libraryURL: stage.libraryURL, manifestJSON: PluginSandboxStage.manifestJSON)
        let supervisor = PluginSupervisor(spec: spec, observer: recorder.observer)

        let echo = try await supervisor.request("action.invoke", params: ["action": "fixture.echo", "text": "ciao"])
        await #expect(throws: PluginSupervisorError.pluginCrashed) {
            _ = try await supervisor.request("action.invoke", params: ["action": "fixture.crash"])
        }
        let again = try await supervisor.request("action.invoke", params: ["action": "fixture.echo", "text": "ancora"])
        await supervisor.shutdown()
        try await eventually { recorder.events.last == .stopped }

        #expect(echo == ["text": "ciao"])
        #expect(again == ["text": "ancora"])
        #expect(recorder.events == [.started, .crashed(status: 6), .restarted, .stopped])
    }
}
