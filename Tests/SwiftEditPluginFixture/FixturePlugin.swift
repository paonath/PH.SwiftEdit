import Darwin
import Foundation
import SwiftEditPluginCore
import SwiftEditPluginProtocol

/// Test-only plugin: echoes, fails, logs, probes the sandbox, crashes and hangs on request.
public struct FixturePlugin: SwiftEditPlugin {
    private struct Failure: Error {}

    public init() {}

    public func handle(action: String, params: PluginValue, context: PluginContext) throws -> PluginValue {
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
        case "fixture.probeSandbox":
            return SandboxProbe.run(port: params["port"]?.intValue ?? 9)
        case "fixture.crash":
            abort()
        case "fixture.hang":
            while true { pause() }
        default:
            throw PluginErrorPayload(code: .methodNotFound)
        }
    }
}

@_cdecl("swiftedit_plugin_main")
public func swiftEditPluginMain(_ input: Int32, _ output: Int32, _ manifest: UnsafePointer<CChar>) -> Int32 {
    PluginEntry.export(FixturePlugin.self, input: input, output: output, manifest: manifest)
}
