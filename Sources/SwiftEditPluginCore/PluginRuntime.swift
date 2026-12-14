import Foundation
import SwiftEditPluginProtocol

/// The plugin message loop: negotiates on `initialize` and answers every request with a result or a typed error.
public final class PluginRuntime {
    private let plugin: any SwiftEditPlugin
    private let transport: any PluginTransport
    private let context: PluginContext

    public init(plugin: any SwiftEditPlugin, manifest: PluginManifest, transport: any PluginTransport) {
        self.plugin = plugin
        self.transport = transport
        self.context = PluginContext(manifest: manifest, transport: transport)
    }

    /// Serves messages until `shutdown` or until the channel closes.
    public func run() {
        while let message = nextMessage() {
            // Notifications and stray responses need no answer.
            guard let id = message.id, let method = message.method else { continue }
            transport.send(response(to: method, id: id, params: message.params ?? [:]))
            if method == "shutdown" {
                return
            }
        }
    }

    private func nextMessage() -> PluginMessage? {
        context.deferred.isEmpty ? transport.receive() : context.deferred.removeFirst()
    }

    private func response(to method: String, id: Int, params: PluginValue) -> PluginMessage {
        do {
            switch method {
            case "initialize":
                let version = try negotiate(params)
                return PluginMessage(id: id, method: "initialized", result: ["protocolVersion": .int(version)])
            case "action.invoke":
                return PluginMessage(id: id, result: try invoke(params))
            case "shutdown":
                return PluginMessage(id: id, result: .null)
            default:
                throw PluginErrorPayload(code: .methodNotFound)
            }
        } catch let error as PluginErrorPayload {
            return PluginMessage(id: id, error: error)
        } catch {
            // Only the type name: error descriptions may hold paths (`API-006`).
            return PluginMessage(id: id, error: PluginErrorPayload(code: .pluginError, message: "\(type(of: error))"))
        }
    }

    private func negotiate(_ params: PluginValue) throws -> Int {
        if let level = params["logLevel"]?.stringValue.flatMap(PluginLogLevel.init(rawValue:)) {
            context.logLevel = level
        }
        guard case .array(let offered) = params["protocolVersions"] ?? .null,
              let version = offered.compactMap(\.intValue).filter(PluginProtocolVersion.supported.contains).max() else {
            throw PluginErrorPayload(code: .unsupportedProtocol)
        }
        return version
    }

    private func invoke(_ params: PluginValue) throws -> PluginValue {
        guard let action = params["action"]?.stringValue else {
            throw PluginErrorPayload(code: .invalidParams)
        }
        return try plugin.handle(action: action, params: params, context: context)
    }
}
