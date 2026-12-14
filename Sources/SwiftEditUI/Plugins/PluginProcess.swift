#if os(macOS)
import Darwin
import Foundation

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

/// `@unchecked`: the pipes are written only on `writer` and read only on the reader thread; `Process`
/// is only asked for its pid and state after launch.
private final class SystemPluginProcess: PluginProcess, @unchecked Sendable {
    let events: AsyncStream<PluginProcessEvent>

    private let process = Process()
    private let input = Pipe()
    private let writer = DispatchQueue(label: "ph.swiftedit.plugin.writer")

    init(spec: PluginLaunchSpec) throws {
        let output = Pipe()
        let (stream, continuation) = AsyncStream<PluginProcessEvent>.makeStream()
        events = stream
        process.executableURL = spec.helperURL
        process.arguments = [spec.libraryURL.path, spec.manifestJSON]
        // Untrusted code gets no environment variables, and its stderr text is not kept.
        process.environment = [:]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()

        let reader = output.fileHandleForReading
        nonisolated(unsafe) let child = process
        Thread.detachNewThread {
            while case let chunk = reader.availableData, !chunk.isEmpty {
                continuation.yield(.output(chunk))
            }
            child.waitUntilExit()
            continuation.yield(.exited(child.terminationStatus))
            continuation.finish()
        }
    }

    /// Writes off the caller: a plugin that stopped reading cannot block the supervisor.
    func send(_ data: Data) {
        let handle = input.fileHandleForWriting
        writer.async {
            try? handle.write(contentsOf: data)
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
