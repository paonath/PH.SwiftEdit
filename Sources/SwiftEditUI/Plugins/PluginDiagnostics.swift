#if os(macOS)
import Foundation
import os
import SwiftEditCore

/// Splits what one plugin produces (`SEC-006`): closed `plugin.*` events go to the app log, the plugin's free
/// text only to its own file, cut at 4 KiB per message and 200 messages a second.
public final class PluginDiagnostics: Sendable {
    public static let maximumMessageByteCount = 4 * 1024
    private static let messagesPerSecond = 200
    private static let window = Duration.seconds(1)

    private struct Bucket {
        var start = Duration.zero
        var accepted = 0
        var dropped = 0
    }

    private let plugin: DiagnosticPluginID
    private let sink: PluginLogSink
    private let reporter: any DiagnosticsReporting
    private let clock: any PluginClock
    private let home: String
    private let bucket = OSAllocatedUnfairLock(initialState: Bucket())

    public init(
        plugin: DiagnosticPluginID,
        logDirectory: URL = AppLogging.defaultLogDirectory(),
        reporter: any DiagnosticsReporting = SwiftLogDiagnosticsReporter(),
        clock: any PluginClock = SystemPluginClock(),
        home: String = NSHomeDirectory()
    ) {
        self.plugin = plugin
        self.sink = PluginLogSink(plugin: plugin, logDirectory: logDirectory)
        self.reporter = reporter
        self.clock = clock
        self.home = home
    }

    /// Plug into a `PluginSupervisor`.
    public var observer: PluginSupervisorObserver {
        PluginSupervisorObserver(
            event: { self.record($0) },
            log: { self.appendMessage(level: $0, text: $1) }
        )
    }

    public func flush() {
        sink.flush()
    }

    private func record(_ event: PluginSupervisorEvent) {
        switch event {
        case .started: emit(.pluginStarted)
        case .restarted: emit(.pluginRestarted)
        case .stopped: emit(.pluginStopped)
        case .crashed(let status):
            let error = NSError(domain: "PluginHost", code: Int(status))
            emit(.pluginCrashed, [.error: .error(DiagnosticErrorCode(error))])
        case .timedOut: emit(.pluginTimeout)
        case .protocolError: emit(.pluginProtocolError)
        case .disabled: emit(.pluginAutoDisabled)
        }
    }

    private func emit(_ event: DiagnosticEvent, _ metadata: [DiagnosticKey: DiagnosticValue] = [:]) {
        reporter.report(event, metadata: metadata.merging([.plugin: .plugin(plugin)]) { _, id in id })
    }

    private func appendMessage(level: String, text: String) {
        guard admit() else { return }
        let severity = ["debug", "info", "warning", "error"].contains(level) ? level : "info"
        let time = Date().formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .current))
        // One message is one line: a plugin cannot forge further entries.
        let message = String(Self.truncated(text).map { $0.isNewline ? " " : $0 })
        let line = "\(time) \(severity.uppercased()) [ph.swiftedit.plugin.\(plugin)] \(message)"
        sink.appendPluginLine(RedactingLogFormatter.redactingHome(line, home: home))
    }

    private static func truncated(_ text: String) -> String {
        guard text.utf8.count > maximumMessageByteCount else { return text }
        var prefix = Array(text.utf8.prefix(maximumMessageByteCount))
        while !prefix.isEmpty, String(bytes: prefix, encoding: .utf8) == nil {
            prefix.removeLast()
        }
        return String(bytes: prefix, encoding: .utf8) ?? ""
    }

    /// Token bucket per second; the first drop of a window schedules its single report.
    private func admit() -> Bool {
        let now = clock.now()
        let (isAccepted, isFirstDrop, remaining) = bucket.withLock { state -> (Bool, Bool, Duration) in
            if now - state.start >= Self.window {
                state.start = now
                state.accepted = 0
            }
            guard state.accepted >= Self.messagesPerSecond else {
                state.accepted += 1
                return (true, false, .zero)
            }
            state.dropped += 1
            return (false, state.dropped == 1, state.start + Self.window - now)
        }
        if isFirstDrop {
            scheduleDropReport(after: remaining)
        }
        return isAccepted
    }

    private func scheduleDropReport(after delay: Duration) {
        let clock = clock
        Task {
            try? await clock.sleep(for: delay)
            reportDropped()
        }
    }

    private func reportDropped() {
        let count = bucket.withLock { state in
            defer { state.dropped = 0 }
            return state.dropped
        }
        if count > 0 {
            emit(.pluginLogDropped, [.count: .count(count)])
        }
    }
}
#endif
