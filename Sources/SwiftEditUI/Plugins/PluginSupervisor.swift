#if os(macOS)
import Foundation
import SwiftEditPluginProtocol

/// Owns the helper process of one plugin so that a faulty plugin can never crash or block the editor.
///
/// Starts on the first request, stops when idle, times out requests with cancel, `SIGTERM` and `SIGKILL`,
/// fails pending requests when the helper exits and disables a plugin that keeps crashing.
public actor PluginSupervisor {
    public static let defaultTimeout = Duration.seconds(5)
    static let maximumTimeout = Duration.seconds(30)
    private static let idleInterval = Duration.seconds(120)
    private static let grace = Duration.seconds(2)
    private static let maximumHostRequests = 8

    /// One helper launch; `isStopping` separates a requested exit from a crash.
    private struct Session {
        let process: any PluginProcess
        var decoder = PluginFrameDecoder()
        var isStopping = false
        var stopEscalation: Task<Void, Never>?
        /// Escalations of timed-out requests; while any is active the helper counts as hung.
        var hung: [Int: Task<Void, Never>] = [:]
        var activeHostRequests = 0
    }

    private struct PendingRequest {
        let session: Int
        let continuation: CheckedContinuation<PluginMessage, any Error>
        let timeout: Task<Void, Never>
    }

    private let spec: PluginLaunchSpec
    private let launcher: any PluginProcessLaunching
    private let clock: any PluginClock
    private let services: PluginHostServices
    private let observer: PluginSupervisorObserver

    /// Every helper that has not exited yet; `current` is the one that takes new requests.
    private var sessions: [Int: Session] = [:]
    private var current: Int?
    private var lastSession = 0
    private var startTask: Task<Int, any Error>?
    private var idleTask: Task<Void, Never>?
    private var pending: [Int: PendingRequest] = [:]
    private var lastRequest = 0
    private var history = PluginCrashHistory()
    private var isDisabled = false

    public init(
        spec: PluginLaunchSpec,
        launcher: any PluginProcessLaunching = SystemPluginProcessLauncher(),
        clock: any PluginClock = SystemPluginClock(),
        services: @escaping PluginHostServices = { _, _ in throw PluginErrorPayload(code: .methodNotFound) },
        observer: PluginSupervisorObserver = PluginSupervisorObserver()
    ) {
        self.spec = spec
        self.launcher = launcher
        self.clock = clock
        self.services = services
        self.observer = observer
    }

    /// Sends one request, starting the helper when needed. `timeout` is capped at 30 seconds.
    ///
    /// - Throws: `PluginSupervisorError`, or the `PluginErrorPayload` the plugin answered with.
    public func request(
        _ method: String,
        params: PluginValue = [:],
        timeout: Duration = PluginSupervisor.defaultTimeout
    ) async throws -> PluginValue {
        let session = try await runningSession()
        // Also after a failure: the helper must not outlive its idle time.
        defer { scheduleIdleStop() }
        let answer = try await exchangeRequest(method, params: params, session: session, timeout: min(timeout, Self.maximumTimeout))
        history.recordSuccess()
        if let error = answer.error {
            throw error
        }
        return answer.result ?? .null
    }

    /// Clears an auto-disable after the user enables the plugin again.
    public func enable() {
        isDisabled = false
        history = PluginCrashHistory()
    }

    /// Asks the helper to exit, escalating to `SIGTERM` and `SIGKILL` if it does not.
    public func shutdown() {
        idleTask?.cancel()
        guard let id = current, var session = sessions[id] else { return }
        current = nil
        session.isStopping = true
        lastRequest += 1
        transmit(PluginMessage(id: lastRequest, method: "shutdown"), to: session.process)
        session.process.closeInput()
        session.stopEscalation = escalationTask(of: id)
        sessions[id] = session
        failPendingRequests(of: id, with: .pluginCrashed)
    }
}

// MARK: - Start

extension PluginSupervisor {
    private func runningSession() async throws -> Int {
        guard !isDisabled else { throw PluginSupervisorError.disabled }
        idleTask?.cancel()
        if let startTask {
            return try await startTask.value
        }
        if let current {
            return current
        }
        let task = Task { try await startSession() }
        startTask = task
        defer { startTask = nil }
        return try await task.value
    }

    private func startSession() async throws -> Int {
        let delay = history.restartDelay(at: clock.now())
        if delay > .zero {
            try await clock.sleep(for: delay)
        }
        let id = try launchSession()
        let params: PluginValue = [
            "protocolVersions": .array(PluginProtocolVersion.supported.map(PluginValue.int)),
            "logLevel": "info",
        ]
        let answer: PluginMessage
        do {
            answer = try await exchangeRequest("initialize", params: params, session: id, timeout: Self.defaultTimeout)
        } catch {
            if current == id {
                current = nil
            }
            throw error
        }
        guard let version = answer.result?["protocolVersion"]?.intValue,
              PluginProtocolVersion.supported.contains(version) else {
            observer.event(.protocolError)
            shutdown()
            throw PluginSupervisorError.protocolViolation
        }
        return id
    }

    private func launchSession() throws -> Int {
        guard let process = try? launcher.launch(spec) else { throw PluginSupervisorError.launchFailed }
        lastSession += 1
        let id = lastSession
        sessions[id] = Session(process: process)
        current = id
        let events = process.events
        Task {
            for await event in events {
                handleHelperEvent(event, from: id)
            }
        }
        observer.event(history.hasCrashed ? .restarted : .started)
        return id
    }
}

// MARK: - Requests

extension PluginSupervisor {
    private func exchangeRequest(
        _ method: String,
        params: PluginValue,
        session: Int,
        timeout: Duration
    ) async throws -> PluginMessage {
        guard current == session, let process = sessions[session]?.process else {
            throw PluginSupervisorError.pluginCrashed
        }
        idleTask?.cancel()
        lastRequest += 1
        let id = lastRequest
        let message = PluginMessage(id: id, method: method, params: params)
        guard let frame = try? PluginFrameCodec.encode(message) else { throw PluginSupervisorError.protocolViolation }
        return try await withCheckedThrowingContinuation { continuation in
            let expiry = delayed(timeout) { supervisor in await supervisor.expireRequest(id) }
            pending[id] = PendingRequest(session: session, continuation: continuation, timeout: expiry)
            process.send(frame)
        }
    }

    private func expireRequest(_ id: Int) {
        guard let request = pending.removeValue(forKey: id) else { return }
        defer { request.continuation.resume(throwing: PluginSupervisorError.timedOut) }
        guard let process = sessions[request.session]?.process else { return }
        observer.event(.timedOut)
        transmit(PluginMessage(method: "cancel", params: ["id": .int(id)]), to: process)
        sessions[request.session]?.hung[id] = escalationTask(of: request.session)
    }

    private func failPendingRequests(of session: Int, with error: PluginSupervisorError) {
        for (id, request) in pending where request.session == session {
            pending[id] = nil
            request.timeout.cancel()
            request.continuation.resume(throwing: error)
        }
    }
}

// MARK: - Timers

extension PluginSupervisor {
    /// Runs `action` after `duration` unless the task is cancelled first.
    private func delayed(_ duration: Duration, run action: @escaping @Sendable (PluginSupervisor) async -> Void) -> Task<Void, Never> {
        let clock = clock
        return Task { [weak self] in
            guard (try? await clock.sleep(for: duration)) != nil, !Task.isCancelled, let self else { return }
            await action(self)
        }
    }

    private func escalationTask(of session: Int) -> Task<Void, Never> {
        let clock = clock
        return Task { [weak self] in
            guard (try? await clock.sleep(for: Self.grace)) != nil, !Task.isCancelled else { return }
            await self?.escalateHelper(session, force: false)
            guard (try? await clock.sleep(for: Self.grace)) != nil, !Task.isCancelled else { return }
            await self?.escalateHelper(session, force: true)
        }
    }

    private func escalateHelper(_ session: Int, force: Bool) {
        guard let process = sessions[session]?.process else { return }
        if force {
            process.kill()
        } else {
            process.terminate()
        }
    }

    private func scheduleIdleStop() {
        idleTask?.cancel()
        guard let current, pending.isEmpty, sessions[current]?.hung.isEmpty == true else { return }
        idleTask = delayed(Self.idleInterval) { supervisor in await supervisor.stopIfIdle() }
    }

    private func stopIfIdle() {
        if pending.isEmpty {
            shutdown()
        }
    }
}

// MARK: - Helper events

extension PluginSupervisor {
    private func handleHelperEvent(_ event: PluginProcessEvent, from id: Int) {
        switch event {
        case .output(let data):
            receiveOutput(data, from: id)
        case .exited(let status):
            finishSession(id, status: status)
        }
    }

    private func receiveOutput(_ data: Data, from id: Int) {
        guard var session = sessions[id], !session.isStopping else { return }
        let messages: [PluginMessage]
        do {
            messages = try session.decoder.consume(data)
        } catch {
            // The stream cannot be resynchronised: stop the helper now.
            observer.event(.protocolError)
            current = current == id ? nil : current
            failPendingRequests(of: id, with: .protocolViolation)
            session.process.kill()
            return
        }
        sessions[id] = session
        messages.forEach { dispatchMessage($0, from: id) }
    }

    private func dispatchMessage(_ message: PluginMessage, from session: Int) {
        if let method = message.method, method != "initialized" {
            if let id = message.id {
                serveHostRequest(method, params: message.params ?? [:], id: id, session: session)
            } else if method == "log", let text = message.params?["message"]?.stringValue {
                observer.log(message.params?["level"]?.stringValue ?? "info", text)
            }
        } else if let id = message.id {
            // A late answer to a timed-out request shows the helper recovered.
            if let escalation = sessions[session]?.hung.removeValue(forKey: id) {
                escalation.cancel()
                scheduleIdleStop()
            }
            guard let request = pending.removeValue(forKey: id) else { return }
            request.timeout.cancel()
            request.continuation.resume(returning: message)
        }
    }

    /// Requests beyond the limit are refused at once, so a flooding plugin cannot pile up work in the host.
    private func serveHostRequest(_ method: String, params: PluginValue, id: Int, session: Int) {
        guard let state = sessions[session] else { return }
        guard state.activeHostRequests < Self.maximumHostRequests else {
            let refusal = PluginErrorPayload(code: .pluginError, message: "too many requests")
            return transmit(PluginMessage(id: id, error: refusal), to: state.process)
        }
        sessions[session]?.activeHostRequests += 1
        let services = services
        Task {
            var reply = PluginMessage(id: id)
            do {
                reply.result = try await services(method, params)
            } catch let error as PluginErrorPayload {
                reply.error = error
            } catch {
                reply.error = PluginErrorPayload(code: .pluginError)
            }
            completeHostRequest(reply, session: session)
        }
    }

    private func completeHostRequest(_ reply: PluginMessage, session: Int) {
        guard let process = sessions[session]?.process else { return }
        sessions[session]?.activeHostRequests -= 1
        transmit(reply, to: process)
    }

    private func transmit(_ message: PluginMessage, to process: any PluginProcess) {
        var frame = try? PluginFrameCodec.encode(message)
        if frame == nil, message.method == nil {
            let failure = PluginErrorPayload(code: .pluginError, message: "response too large")
            frame = try? PluginFrameCodec.encode(PluginMessage(id: message.id, error: failure))
        }
        if let frame {
            process.send(frame)
        }
    }

    private func finishSession(_ id: Int, status: Int32) {
        guard let session = sessions.removeValue(forKey: id) else { return }
        session.stopEscalation?.cancel()
        session.hung.values.forEach { $0.cancel() }
        if current == id {
            current = nil
            idleTask?.cancel()
        }
        guard !session.isStopping else {
            observer.event(.stopped)
            return
        }
        observer.event(.crashed(status: status))
        if history.recordCrash(at: clock.now()) {
            isDisabled = true
            observer.event(.disabled)
        }
        failPendingRequests(of: id, with: .pluginCrashed)
    }
}
#endif
