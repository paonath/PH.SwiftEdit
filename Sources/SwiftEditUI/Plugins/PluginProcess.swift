#if os(macOS)
import Darwin
import Foundation
import os

/// Everything needed to start the helper for one installed plugin.
public struct PluginLaunchSpec: Sendable, Equatable {
    public let helperURL: URL
    public let libraryURL: URL
    public let manifestJSON: String

    public init(helperURL: URL, libraryURL: URL, manifestJSON: String) {
        self.helperURL = helperURL
        self.libraryURL = libraryURL
        self.manifestJSON = manifestJSON
    }
}

/// What a running helper reports, in order; `exited` is always last.
public enum PluginProcessEvent: Sendable, Equatable {
    case output(Data)
    case exited(Int32)
}

/// Seam over one helper process. Calls never block the caller.
public protocol PluginProcess: Sendable {
    var events: AsyncStream<PluginProcessEvent> { get }
    func send(_ data: Data)
    func closeInput()
    func terminate()
    func kill()
}

/// Seam that starts helper processes.
public protocol PluginProcessLaunching: Sendable {
    func launch(_ spec: PluginLaunchSpec) throws -> any PluginProcess
}

/// Monotonic time seam for timeouts, idle stop and back-off.
public protocol PluginClock: Sendable {
    /// Time elapsed since an arbitrary, fixed origin.
    func now() -> Duration
    func sleep(for duration: Duration) async throws
}

public struct SystemPluginClock: PluginClock {
    private let origin = ContinuousClock.now

    public init() {}

    public func now() -> Duration {
        origin.duration(to: .now)
    }

    public func sleep(for duration: Duration) async throws {
        try await Task.sleep(for: duration)
    }
}

/// Starts the bundled `SwiftEditPluginHost` with pipes for the protocol.
public struct SystemPluginProcessLauncher: PluginProcessLaunching {
    public init() {}

    public func launch(_ spec: PluginLaunchSpec) throws -> any PluginProcess {
        // A dead helper must surface as a write error, not as a signal that ends the app.
        signal(SIGPIPE, SIG_IGN)
        return try SystemPluginProcess(spec: spec)
    }
}

/// Reads the helper output only when asked: a fast plugin blocks on its pipe instead of filling the app memory.
///
/// The exit status comes from the process termination handler: `waitUntilExit` spins the calling thread's
/// run loop and can miss the exit on a dispatch queue.
///
/// `@unchecked`: the handle and the flag are only touched on `queue`.
private final class PluginOutputPump: @unchecked Sendable {
    private let handle: FileHandle
    private let exitStatus: AsyncStream<Int32>
    private let queue = DispatchQueue(label: "ph.swiftedit.plugin.reader")
    private var isClosed = false

    init(handle: FileHandle, exitStatus: AsyncStream<Int32>) {
        self.handle = handle
        self.exitStatus = exitStatus
    }

    func nextEvent() async -> PluginProcessEvent? {
        guard let chunk = await nextChunk() else { return nil }
        guard chunk.isEmpty else { return .output(chunk) }
        for await status in exitStatus {
            return .exited(status)
        }
        return nil
    }

    /// Empty once at end of output, `nil` afterwards.
    private func nextChunk() async -> Data? {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.readChunk())
            }
        }
    }

    private func readChunk() -> Data? {
        guard !isClosed else { return nil }
        let chunk = handle.availableData
        isClosed = chunk.isEmpty
        return chunk
    }
}

/// `@unchecked`: the pipes are written only on `writer` and read only by the pump; `Process`
/// is only asked for its pid and state after launch.
private final class SystemPluginProcess: PluginProcess, @unchecked Sendable {
    /// Room for several maximum-size frames; a plugin that leaves more unread is not reading at all.
    private static let maximumUnsentByteCount = 32 * 1024 * 1024

    let events: AsyncStream<PluginProcessEvent>

    private let process = Process()
    private let input = Pipe()
    private let writer = DispatchQueue(label: "ph.swiftedit.plugin.writer")
    private let unsentByteCount = OSAllocatedUnfairLock(initialState: 0)

    init(spec: PluginLaunchSpec) throws {
        let output = Pipe()
        process.executableURL = spec.helperURL
        process.arguments = [spec.libraryURL.path, spec.manifestJSON]
        // Untrusted code gets no environment variables, and its stderr text is not kept.
        process.environment = [:]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let (exitStatus, exit) = AsyncStream<Int32>.makeStream()
        process.terminationHandler = { child in
            exit.yield(child.terminationStatus)
            exit.finish()
        }
        let pump = PluginOutputPump(handle: output.fileHandleForReading, exitStatus: exitStatus)
        events = AsyncStream(unfolding: { await pump.nextEvent() })
        try process.run()
    }

    /// Writes off the caller: a plugin that stopped reading cannot block the supervisor, and one that
    /// lets too much pile up is killed.
    func send(_ data: Data) {
        let unsent = unsentByteCount
        let isAccepted = unsent.withLock { count in
            guard count + data.count <= Self.maximumUnsentByteCount else { return false }
            count += data.count
            return true
        }
        guard isAccepted else { return kill() }
        let handle = input.fileHandleForWriting
        writer.async {
            try? handle.write(contentsOf: data)
            unsent.withLock { $0 -= data.count }
        }
    }

    func closeInput() {
        let handle = input.fileHandleForWriting
        writer.async {
            try? handle.close()
        }
    }

    func terminate() {
        if process.isRunning {
            process.terminate()
        }
    }

    func kill() {
        if process.isRunning {
            Darwin.kill(process.processIdentifier, SIGKILL)
        }
    }
}
#endif
