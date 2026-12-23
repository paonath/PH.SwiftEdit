import SwiftEditPluginCore
import SwiftEditPluginProtocol

/// Starting point for a new plugin: copy `Plugins/Template`, rename the package, the id and the actions.
///
/// One type per library conforms to `SwiftEditPlugin`; the helper runs it in its own sandboxed process.
public struct TemplatePlugin: SwiftEditPlugin {
    public init() {}

    /// Calls are serialised by the runtime, so handlers need no locking.
    public func handle(action: String, params: PluginValue, context: PluginContext) throws -> PluginValue {
        switch action {
        case "template.hello":
            return ["text": "Hello"]
        default:
            // The host shows this as "action not available" instead of a crash.
            throw PluginErrorPayload(code: .methodNotFound)
        }
    }
}

/// The only symbol the helper looks up in the library (`swiftedit_plugin_main`); keep the name and signature.
@_cdecl("swiftedit_plugin_main")
public func swiftEditPluginMain(_ input: Int32, _ output: Int32, _ manifest: UnsafePointer<CChar>) -> Int32 {
    PluginEntry.export(TemplatePlugin.self, input: input, output: output, manifest: manifest)
}
