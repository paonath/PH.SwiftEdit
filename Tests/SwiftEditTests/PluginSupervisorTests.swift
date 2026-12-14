import Foundation
import Testing
import SwiftEditPluginProtocol
@testable import SwiftEditUI

/// REQ-006: on-demand start, idle stop, timeouts, crashes, back-off and auto-disable.
@Suite("PluginSupervisorTests")
struct PluginSupervisorTests {
    private struct Harness {
        let supervisor: PluginSupervisor
        let launcher: FakePluginLauncher
        let clock = FakePluginClock()
        let recorder = PluginSupervisorRecorder()

        init(_ script: FakePluginBehaviour..., services: @escaping PluginHostServices = { _, _ in .null }) {
            let launcher = FakePluginLauncher(script[0])
            self.init(launcher: launcher, services: services)
        }

        init(launcher: FakePluginLauncher, services: @escaping PluginHostServices = { _, _ in .null }) {
            self.launcher = launcher
            let spec = PluginLaunchSpec(
                helperURL: URL(fileURLWithPath: "/helper"),
                libraryURL: URL(fileURLWithPath: "/plugin.dylib"),
                manifestJSON: "{}"
            )
            supervisor = PluginSupervisor(spec: spec, launcher: launcher, clock: clock, services: services, observer: recorder.observer)
        }

        /// Sends a request that is expected to fail and returns its typed error.
        func failure(timeout: Duration = .seconds(5)) async -> PluginSupervisorError? {
            do {
                _ = try await supervisor.request("action.invoke", timeout: timeout)
                return nil
            } catch {
                return error as? PluginSupervisorError
            }
        }

        /// Sends a request that will crash, releasing any back-off delay first.
        func crash() async throws -> PluginSupervisorError? {
            let launched = launcher.processes.count
            async let failed = failure()
            try await eventually {
                clock.advance(by: .seconds(1))
                return launcher.processes.count > launched
            }
            return await failed
        }
    }

    @Test("P1: a request starts one helper and 121 idle seconds ask it to shut down")
    func p1OnDemandStartAndIdleStop() async throws {
        let harness = Harness(.answer)
        #expect(harness.launcher.processes.isEmpty)

        let first = try await harness.supervisor.request("action.invoke")
        let second = try await harness.supervisor.request("menu.query")
        try await eventually { harness.clock.sleeperCount == 1 }
        harness.clock.advance(by: .seconds(121))
        try await eventually { harness.recorder.events.contains(.stopped) }

        #expect(first == ["method": "action.invoke"])
        #expect(second == ["method": "menu.query"])
        #expect(harness.launcher.processes.count == 1)
        #expect(harness.launcher.processes[0].trail == ["initialize", "action.invoke", "menu.query", "shutdown"])
        #expect(harness.recorder.events == [.started, .stopped])
    }

    @Test("P1: plugin requests are served by the host services and log notifications reach the observer")
    func p1HostServicesAndLogs() async throws {
        let harness = Harness(.askHost, services: { method, _ in .string("served \(method)") })

        _ = try await harness.supervisor.request("action.invoke")
        try await eventually { harness.launcher.processes[0].received.contains { $0.id == 90 } }

        let answer = harness.launcher.processes[0].received.first { $0.id == 90 }
        #expect(answer == PluginMessage(id: 90, result: "served storage.list"))
        #expect(harness.recorder.logs == ["info hello"])
    }

    @Test("N1 [Security]: a crash fails the pending request with pluginCrashed and the next one restarts after back-off")
    func n1CrashFailsPendingAndRestarts() async throws {
        let harness = Harness(launcher: FakePluginLauncher(.crash, .answer))

        #expect(await harness.failure() == .pluginCrashed)
        async let retried = harness.supervisor.request("action.invoke")
        try await eventually { harness.clock.sleeperCount == 1 }
        #expect(harness.launcher.processes.count == 1)
        harness.clock.advance(by: .seconds(1))

        #expect(try await retried == ["method": "action.invoke"])
        #expect(harness.recorder.events == [.started, .crashed(status: 11), .restarted])
    }

    @Test("N1 [Security]: a hung helper gets cancel, SIGTERM and SIGKILL in order")
    func n1HangEscalates() async throws {
        let harness = Harness(.hang)

        async let failed = harness.failure(timeout: .seconds(5))
        // The timeout timer must be registered before the fake clock moves.
        try await eventually { harness.launcher.processes.first?.trail.contains("action.invoke") == true && harness.clock.sleeperCount == 1 }
        harness.clock.advance(by: .seconds(5))
        #expect(await failed == .timedOut)
        try await eventually { harness.clock.sleeperCount == 1 }
        harness.clock.advance(by: .seconds(2))
        try await eventually { harness.clock.sleeperCount == 1 && harness.launcher.processes[0].trail.contains("SIGTERM") }
        harness.clock.advance(by: .seconds(2))
        try await eventually { harness.recorder.events.contains(.crashed(status: 9)) }

        #expect(harness.launcher.processes[0].trail == ["initialize", "action.invoke", "cancel", "SIGTERM", "SIGKILL"])
        #expect(harness.recorder.events == [.started, .timedOut, .crashed(status: 9)])
    }

    @Test("N1 [Security]: a declared timeout above 30 seconds is capped")
    func n1TimeoutIsCapped() async throws {
        let harness = Harness(.hang)

        async let failed = harness.failure(timeout: .seconds(3600))
        // The timeout timer must be registered before the fake clock moves.
        try await eventually { harness.launcher.processes.first?.trail.contains("action.invoke") == true && harness.clock.sleeperCount == 1 }
        harness.clock.advance(by: .seconds(30))

        #expect(await failed == .timedOut)
    }

    @Test("N1 [Security]: the third crash in ten minutes disables the plugin until it is enabled again")
    func n1ThirdCrashDisables() async throws {
        let harness = Harness(.crash)

        #expect(try await harness.crash() == .pluginCrashed)
        #expect(try await harness.crash() == .pluginCrashed)
        #expect(try await harness.crash() == .pluginCrashed)

        #expect(await harness.failure() == .disabled)
        #expect(harness.launcher.processes.count == 3)
        #expect(harness.recorder.events.last == .disabled)
        await harness.supervisor.enable()
        #expect(try await harness.crash() == .pluginCrashed)
    }

    @Test("N1 [Security]: crashes more than ten minutes apart never disable the plugin")
    func n1OldCrashesExpire() async throws {
        let harness = Harness(.crash)

        for _ in 0..<4 {
            #expect(try await harness.crash() == .pluginCrashed)
            harness.clock.advance(by: .seconds(601))
        }

        #expect(!harness.recorder.events.contains(.disabled))
    }

    @Test("N1 [Security]: a helper that never initialises is abandoned and the next request starts a new one")
    func n1HungInitializeIsNotReused() async throws {
        let harness = Harness(launcher: FakePluginLauncher(.mute, .answer))

        async let failed = harness.failure()
        try await eventually { harness.launcher.processes.first?.trail.contains("initialize") == true && harness.clock.sleeperCount == 1 }
        harness.clock.advance(by: .seconds(5))
        #expect(await failed == .timedOut)
        let result = try await harness.supervisor.request("action.invoke")

        #expect(result == ["method": "action.invoke"])
        #expect(harness.launcher.processes.count == 2)
        #expect(harness.launcher.processes[0].trail == ["initialize", "cancel"])
    }

    @Test("N1: shutting down with a request in flight fails that request")
    func n1ShutdownFailsPendingRequest() async throws {
        let harness = Harness(.hang)

        async let failed = harness.failure()
        try await eventually { harness.launcher.processes.first?.trail.contains("action.invoke") == true }
        await harness.supervisor.shutdown()

        #expect(await failed == .pluginCrashed)
    }

    @Test("N1 [Security]: a corrupt stream stops the helper with a protocol error")
    func n1CorruptStreamStopsHelper() async throws {
        let harness = Harness(.garbage)

        #expect(await harness.failure() == .protocolViolation)

        #expect(harness.launcher.processes[0].trail.last == "SIGKILL")
        try await eventually { harness.recorder.events.contains(.crashed(status: 9)) }
        #expect(harness.recorder.events == [.started, .protocolError, .crashed(status: 9)])
    }

    @Test("N1 [Security]: at most eight host requests of a plugin run at once, the others are refused")
    func n1HostRequestsAreBounded() async throws {
        let gate = FakePluginClock()
        let harness = Harness(.floodHost, services: { _, _ in
            try await gate.sleep(for: .seconds(1))
            return .null
        })
        let replies: @Sendable () -> [PluginMessage] = {
            harness.launcher.processes[0].received.filter { (100..<120).contains($0.id ?? 0) }
        }

        _ = try await harness.supervisor.request("action.invoke")
        try await eventually { gate.sleeperCount == 8 && replies().count == 12 }
        gate.advance(by: .seconds(1))
        try await eventually { replies().count == 20 }

        #expect(replies().filter { $0.error?.code == .pluginError }.count == 12)
    }

    @Test("N1: a request that cannot be framed still leaves the idle stop armed")
    func n1IdleStopAfterUnsendableRequest() async throws {
        let harness = Harness(.answer)
        let oversized = PluginValue.string(String(repeating: "a", count: 4 * 1024 * 1024))
        _ = try await harness.supervisor.request("action.invoke")

        await #expect(throws: PluginSupervisorError.protocolViolation) {
            try await harness.supervisor.request("action.invoke", params: oversized)
        }

        try await eventually { harness.clock.sleeperCount == 1 }
        harness.clock.advance(by: .seconds(121))
        try await eventually { harness.recorder.events.contains(.stopped) }
    }
}
