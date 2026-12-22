/// Exit status of `SwiftEditPluginHost` when it stops before running plugin code.
public enum PluginHostExitCode: Int32, Sendable {
    /// Wrong launch arguments.
    case usage = 64
    /// The library has no valid code signature.
    case libraryRejected = 65
    /// The signed library cannot be loaded (also when the sandbox cannot read it).
    case libraryLoadFailed = 66
    /// The library does not export `swiftedit_plugin_main`.
    case entryPointMissing = 67
}
