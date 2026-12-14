import Darwin
import Foundation
import Security
import SwiftEditPluginProtocol

/// Sandboxed child process that runs exactly one plugin library.
///
/// Arguments: `<library path> <manifest JSON>`. Frames flow over the original stdin and stdout.
@main
enum PluginHost {
    /// The only ABI between the helper and a plugin library.
    private typealias PluginMain = @convention(c) (Int32, Int32, UnsafePointer<CChar>) -> Int32

    static func main() {
        exit(run(arguments: Array(CommandLine.arguments.dropFirst())))
    }

    private static func run(arguments: [String]) -> Int32 {
        guard arguments.count == 2 else { return PluginHostExitCode.usage.rawValue }
        signal(SIGPIPE, SIG_IGN)
        let channel = isolateProtocolDescriptors()
        restrictProcess()
        let parentWatch = exitWhenParentExits()
        defer { parentWatch.cancel() }

        guard hasValidSignature(path: arguments[0]) else { return PluginHostExitCode.libraryRejected.rawValue }
        guard let handle = dlopen(arguments[0], RTLD_NOW | RTLD_LOCAL) else {
            return PluginHostExitCode.libraryLoadFailed.rawValue
        }
        guard let symbol = dlsym(handle, "swiftedit_plugin_main") else {
            return PluginHostExitCode.entryPointMissing.rawValue
        }
        let entry = unsafeBitCast(symbol, to: PluginMain.self)
        return arguments[1].withCString { entry(channel.input, channel.output, $0) }
    }

    /// Moves the protocol to private descriptors so a stray `print` in a plugin cannot corrupt a frame.
    private static func isolateProtocolDescriptors() -> (input: Int32, output: Int32) {
        let channel = (input: dup(STDIN_FILENO), output: dup(STDOUT_FILENO))
        let null = open("/dev/null", O_RDONLY)
        dup2(null, STDIN_FILENO)
        close(null)
        dup2(STDERR_FILENO, STDOUT_FILENO)
        return channel
    }

    /// No core dumps (they would hold document data) and no child processes.
    private static func restrictProcess() {
        var core = rlimit(rlim_cur: 0, rlim_max: 0)
        setrlimit(RLIMIT_CORE, &core)
        var processes = rlimit(rlim_cur: 1, rlim_max: 1)
        setrlimit(RLIMIT_NPROC, &processes)
    }

    /// Stdin EOF covers a normal stop; this also covers a plugin that no longer reads.
    private static func exitWhenParentExits() -> DispatchSourceProcess {
        let source = DispatchSource.makeProcessSource(identifier: getppid(), eventMask: .exit, queue: .global())
        source.setEventHandler { _exit(0) }
        source.resume()
        return source
    }

    private static func hasValidSignature(path: String) -> Bool {
        var code: SecStaticCode?
        let url = URL(fileURLWithPath: path) as CFURL
        guard SecStaticCodeCreateWithPath(url, SecCSFlags(), &code) == errSecSuccess, let code else { return false }
        return SecStaticCodeCheckValidity(code, SecCSFlags(), nil) == errSecSuccess
    }
}
