import Foundation
import os
import SwiftEditPluginProtocol
@testable import SwiftEditUI

/// Manually advanced clock: nothing sleeps for real.
final class FakePluginClock: PluginClock {
    private struct Sleeper {
        let deadline: Duration
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var now = Duration.zero
        var nextID = 0
        var sleepers: [Int: Sleeper] = [:]
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    var sleeperCount: Int { state.withLock { $0.sleepers.count } }

    func now() -> Duration {
        state.withLock { $0.now }
    }

    func sleep(for duration: Duration) async throws {
        let id = state.withLock { state in
            state.nextID += 1
            return state.nextID
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let cancelled = state.withLock { state -> Bool in
                    if Task.isCancelled { return true }
                    state.sleepers[id] = Sleeper(deadline: state.now + duration, continuation: continuation)
                    return false
                }
                if cancelled { continuation.resume(throwing: CancellationError()) }
            }
        } onCancel: {
            let sleeper = state.withLock { $0.sleepers.removeValue(forKey: id) }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    func advance(by duration: Duration) {
        let due = state.withLock { state -> [Sleeper] in
            state.now += duration
            let ids = state.sleepers.filter { $0.value.deadline <= state.now }.keys
            return ids.compactMap { state.sleepers.removeValue(forKey: $0) }
        }
        due.forEach { $0.continuation.resume() }
    }
}

/// How a scripted helper reacts to a request other than `initialize`.
enum FakePluginBehaviour: Sendable {
    case answer
    case crash
    case hang
    case garbage
    case askHost
    /// Sends 20 host requests at once, then answers.
    case floodHost
    /// Never answers, not even `initialize`.
    case mute
}

/// Scripted helper process; records the messages and signals the supervisor sends.
final class FakePluginProcess: PluginProcess {
    let events: AsyncStream<PluginProcessEvent>
    private let continuation: AsyncStream<PluginProcessEvent>.Continuation
    private let behaviour: FakePluginBehaviour
    private let state = OSAllocatedUnfairLock(initialState: (decoder: PluginFrameDecoder(), trail: [String](), sent: [PluginMessage]()))

    /// Method names and signals in the order they reached the helper.
    var trail: [String] { state.withLock { $0.trail } }
    var received: [PluginMessage] { state.withLock { $0.sent } }

    init(behaviour: FakePluginBehaviour) {
        self.behaviour = behaviour
        (events, continuation) = AsyncStream.makeStream()
    }

    func send(_ data: Data) {
        let messages = state.withLock { state in
            let messages = (try? state.decoder.consume(data)) ?? []
            state.sent += messages
            state.trail += messages.compactMap(\.method)
            return messages
        }
        messages.forEach(react)
    }

    func closeInput() {
        if behaviour != .hang {
            exit(0)
        }
    }

    func terminate() {
        state.withLock { $0.trail.append("SIGTERM") }
    }

    func kill() {
        state.withLock { $0.trail.append("SIGKILL") }
        exit(9)
    }

    func exit(_ status: Int32) {
        continuation.yield(.exited(status))
        continuation.finish()
    }

    private func react(to message: PluginMessage) {
        guard let id = message.id, let method = message.method else { return }
        if method == "initialize", behaviour != .mute {
            return reply(PluginMessage(id: id, method: "initialized", result: ["protocolVersion": 1]))
        }
        if method == "shutdown" {
            return
        }
        switch behaviour {
        case .mute: break
        case .answer: reply(PluginMessage(id: id, result: ["method": .string(method)]))
        case .crash: exit(11)
        case .hang: break
        case .garbage: continuation.yield(.output(Data("not a frame\r\n\r\n".utf8)))
        case .askHost:
            reply(PluginMessage(id: 90, method: "storage.list"))
            reply(PluginMessage(method: "log", params: ["level": "info", "message": "hello"]))
            reply(PluginMessage(id: id, result: .null))
        case .floodHost:
            (100..<120).forEach { reply(PluginMessage(id: $0, method: "storage.list")) }
            reply(PluginMessage(id: id, result: .null))
        }
    }

    private func reply(_ message: PluginMessage) {
        if let frame = try? PluginFrameCodec.encode(message) {
            continuation.yield(.output(frame))
        }
    }
}

/// Launches scripted helpers, one behaviour per launch; the last behaviour repeats.
final class FakePluginLauncher: PluginProcessLaunching {
    private let state: OSAllocatedUnfairLock<(script: [FakePluginBehaviour], processes: [FakePluginProcess])>

    var processes: [FakePluginProcess] { state.withLock { $0.processes } }

    init(_ script: FakePluginBehaviour...) {
        state = OSAllocatedUnfairLock(initialState: (script, []))
    }

    func launch(_ spec: PluginLaunchSpec) -> any PluginProcess {
        state.withLock { state in
            let behaviour = state.script.count > 1 ? state.script.removeFirst() : state.script[0]
            let process = FakePluginProcess(behaviour: behaviour)
            state.processes.append(process)
            return process
        }
    }
}

/// Collects what the supervisor reports.
final class PluginSupervisorRecorder: Sendable {
    private let state = OSAllocatedUnfairLock(initialState: (events: [PluginSupervisorEvent](), logs: [String]()))

    var events: [PluginSupervisorEvent] { state.withLock { $0.events } }
    var logs: [String] { state.withLock { $0.logs } }

    var observer: PluginSupervisorObserver {
        PluginSupervisorObserver(
            event: { event in self.state.withLock { $0.events.append(event) } },
            log: { level, message in self.state.withLock { $0.logs.append("\(level) \(message)") } }
        )
    }
}

/// Waits, yielding, until `condition` holds; fails after five real seconds.
func eventually(_ condition: @Sendable () async -> Bool) async throws {
    let deadline = Date().addingTimeInterval(5)
    while await !condition() {
        guard Date() < deadline else { throw PluginHarnessError(description: "condition not reached") }
        try await Task.sleep(for: .milliseconds(2))
    }
}
