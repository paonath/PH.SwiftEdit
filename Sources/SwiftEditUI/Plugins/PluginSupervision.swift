#if os(macOS)
import Foundation
import SwiftEditPluginProtocol

/// Lifecycle facts about one plugin. Carries no plugin text.
public enum PluginSupervisorEvent: Sendable, Equatable {
    case started
    case restarted
    case stopped
    case crashed(status: Int32)
    case timedOut
    case protocolError
    case disabled
}

/// Why a request to a plugin failed. A plugin's own failure arrives as `PluginErrorPayload`.
public enum PluginSupervisorError: Error, Equatable, Sendable {
    case disabled
    case launchFailed
    case pluginCrashed
    case timedOut
    case protocolViolation
}

/// Answers the requests a plugin sends to the host; throws `PluginErrorPayload` to refuse.
public typealias PluginHostServices = @Sendable (_ method: String, _ params: PluginValue) async throws -> PluginValue

/// Receives lifecycle events and the raw log messages of one plugin.
public struct PluginSupervisorObserver: Sendable {
    public let event: @Sendable (PluginSupervisorEvent) -> Void
    public let log: @Sendable (_ level: String, _ message: String) -> Void

    public init(
        event: @escaping @Sendable (PluginSupervisorEvent) -> Void = { _ in },
        log: @escaping @Sendable (_ level: String, _ message: String) -> Void = { _, _ in }
    ) {
        self.event = event
        self.log = log
    }
}

/// Crash bookkeeping: growing back-off between consecutive failures, auto-disable inside a sliding window.
struct PluginCrashHistory: Sendable {
    private static let window = Duration.seconds(600)
    private static let limit = 3
    private static let delays: [Duration] = [.seconds(1), .seconds(4), .seconds(16)]

    private var crashes: [Duration] = []
    private var consecutive = 0
    private var lastCrash = Duration.zero

    var hasCrashed: Bool { lastCrash > .zero || consecutive > 0 }

    /// Records a crash; `true` when the plugin must be disabled.
    mutating func recordCrash(at now: Duration) -> Bool {
        consecutive += 1
        lastCrash = now
        crashes = crashes.filter { now - $0 < Self.window } + [now]
        return crashes.count >= Self.limit
    }

    mutating func recordSuccess() {
        consecutive = 0
    }

    func restartDelay(at now: Duration) -> Duration {
        guard consecutive > 0 else { return .zero }
        let delay = Self.delays[min(consecutive, Self.delays.count) - 1]
        return max(.zero, lastCrash + delay - now)
    }
}
#endif
