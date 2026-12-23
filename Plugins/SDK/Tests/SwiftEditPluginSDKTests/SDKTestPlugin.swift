import SwiftEditPluginCore
import SwiftEditPluginProtocol

/// In-process plugin for SDK tests; the root `FixturePlugin` stays with the helper tests that load it as a dylib.
struct SDKTestPlugin: SwiftEditPlugin {
    private struct Failure: Error {}

    func handle(action: String, params: PluginValue, context: PluginContext) throws -> PluginValue {
        switch action {
        case "fixture.echo":
            return ["text": params["text"] ?? .null]
        case "fixture.list":
            return try context.request("storage.list")
        case "fixture.log":
            context.log(.debug, "fixture debug")
            context.log(.info, "fixture info")
            return .null
        case "fixture.throw":
            throw Failure()
        default:
            throw PluginErrorPayload(code: .methodNotFound)
        }
    }
}
