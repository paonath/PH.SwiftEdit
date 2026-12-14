import Foundation
import os
import Testing
import SwiftEditCore
@testable import SwiftEditUI

private final class RecordingReporter: DiagnosticsReporting {
    struct Record: Equatable {
        let event: DiagnosticEvent
        let metadata: [DiagnosticKey: DiagnosticValue]
    }

    private let state = OSAllocatedUnfairLock(initialState: [Record]())

    var records: [Record] { state.withLock { $0 } }

    func report(_ event: DiagnosticEvent, metadata: [DiagnosticKey: DiagnosticValue]) {
        state.withLock { $0.append(Record(event: event, metadata: metadata)) }
    }
}

/// REQ-008: closed events in the app log, bounded plugin text in the plugin's own file.
@Suite("PluginDiagnosticsTests")
struct PluginDiagnosticsTests {
    private struct Harness {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("plugin-log-\(UUID().uuidString)")
        let reporter = RecordingReporter()
        let clock = FakePluginClock()
        let identifier: DiagnosticPluginID
        let diagnostics: PluginDiagnostics

        init() throws {
            identifier = try #require(DiagnosticPluginID("it.ph.fixture"))
            diagnostics = PluginDiagnostics(plugin: identifier, logDirectory: directory, reporter: reporter, clock: clock, home: "/Users/someone")
        }

        func log(_ name: String = "it.ph.fixture.log") -> String {
            diagnostics.flush()
            return (try? String(contentsOf: directory.appendingPathComponent("plugins/\(name)"), encoding: .utf8)) ?? ""
        }

        func remove() {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    @Test("P1: lifecycle events are reported with the plugin id and the log line goes to <id>.log with ~ for home")
    func p1EventsAndPluginLog() throws {
        let harness = try Harness()
        defer { harness.remove() }
        let observer = harness.diagnostics.observer

        observer.event(.started)
        observer.log("info", "opened /Users/someone/notes.md\nsecond line")
        observer.event(.crashed(status: 11))

        let plugin = DiagnosticValue.plugin(harness.identifier)
        #expect(harness.reporter.records.map(\.event) == [.pluginStarted, .pluginCrashed])
        #expect(harness.reporter.records.allSatisfy { $0.metadata[.plugin] == plugin })
        #expect(harness.reporter.records.last?.metadata[.error]?.description == "PluginHost#11")
        #expect(harness.log().hasSuffix("INFO [ph.swiftedit.plugin.it.ph.fixture] opened ~/notes.md second line\n"))
    }

    @Test("P1: every supervisor event maps to one closed plugin event")
    func p1EveryEventIsMapped() throws {
        let harness = try Harness()
        defer { harness.remove() }
        let events: [PluginSupervisorEvent] = [.started, .restarted, .stopped, .crashed(status: 6), .timedOut, .protocolError, .disabled]

        events.forEach(harness.diagnostics.observer.event)

        #expect(harness.reporter.records.map(\.event.rawValue) == [
            "plugin.started", "plugin.restarted", "plugin.stopped", "plugin.crashed",
            "plugin.timeout", "plugin.protocol.error", "plugin.autodisabled",
        ])
    }

    @Test("N1 [Security]: a flood is capped at 200 lines a second, long lines are cut and no text reaches the app log")
    func n1FloodThrottled() async throws {
        let harness = try Harness()
        defer { harness.remove() }
        let observer = harness.diagnostics.observer

        observer.log("info", String(repeating: "é", count: 32_768))
        for index in 1..<10_000 {
            observer.log("info", "secret-\(index)")
        }
        try await eventually { harness.clock.sleeperCount == 1 }
        harness.clock.advance(by: .seconds(1))
        try await eventually { !harness.reporter.records.isEmpty }

        let lines = harness.log().split(separator: "\n")
        #expect(lines.count == 200)
        #expect(lines[0].utf8.count <= PluginDiagnostics.maximumMessageByteCount + 100)
        #expect(harness.reporter.records == [RecordingReporter.Record(
            event: .pluginLogDropped,
            metadata: [.plugin: .plugin(harness.identifier), .count: .count(9_800)]
        )])
        observer.log("info", "after the window")
        #expect(harness.log().split(separator: "\n").count == 201)
    }

    @Test("N1 [Security]: the plugin log rotates at 1 MiB and keeps three files")
    func n1LogRotates() throws {
        let harness = try Harness()
        defer { harness.remove() }
        let line = String(repeating: "x", count: 4_000)

        for _ in 0..<5 {
            for _ in 0..<200 {
                harness.diagnostics.observer.log("info", line)
            }
            harness.clock.advance(by: .seconds(1))
        }
        harness.diagnostics.flush()

        let folder = harness.directory.appendingPathComponent("plugins")
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
        let sizes = try files.map { try #require(FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent($0).path)[.size] as? Int) }
        #expect(files == ["it.ph.fixture.log", "it.ph.fixture.log.1", "it.ph.fixture.log.2"])
        #expect(sizes.allSatisfy { $0 <= 1024 * 1024 })
    }

    @Test("N1 [Security]: an id that could carry a path is refused", arguments: ["../x", "Bad Id", "ab", ".hidden", "a/b"])
    func n1InvalidIdentifierRefused(text: String) {
        #expect(DiagnosticPluginID(text) == nil)
    }
}
