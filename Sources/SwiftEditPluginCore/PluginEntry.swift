import Darwin
import Foundation
import SwiftEditPluginProtocol

/// Bridge from the C entry point to a Swift plugin type.
///
/// A plugin library declares:
/// ```swift
/// @_cdecl("swiftedit_plugin_main")
/// public func entry(_ input: Int32, _ output: Int32, _ manifest: UnsafePointer<CChar>) -> Int32 {
///     PluginEntry.export(MyPlugin.self, input: input, output: output, manifest: manifest)
/// }
/// ```
public enum PluginEntry {
    /// Runs `type` until the host closes the channel.
    ///
    /// - Returns: The helper exit status: `0`, or `1` when the manifest cannot be decoded.
    public static func export(
        _ type: any SwiftEditPlugin.Type,
        input: Int32,
        output: Int32,
        manifest: UnsafePointer<CChar>
    ) -> Int32 {
        guard let decoded = try? PluginManifest.decode(Data(String(cString: manifest).utf8)) else { return 1 }
        let transport = DescriptorPluginTransport(input: input, output: output)
        PluginRuntime(plugin: type.init(), manifest: decoded, transport: transport).run()
        return 0
    }
}
