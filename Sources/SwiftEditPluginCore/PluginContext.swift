import Foundation
import SwiftEditPluginProtocol

/// What a plugin handler can use: its manifest, the log and requests to the host.
public final class PluginContext {
    public let manifest: PluginManifest
    /// Set from `initialize`; messages below it are not even built.
    public internal(set) var logLevel = PluginLogLevel.info

    private let transport: any PluginTransport
    private var nextRequestID = 0
    /// Host messages received while waiting for a response, served after the current handler.
    var deferred: [PluginMessage] = []

    init(manifest: PluginManifest, transport: any PluginTransport) {
        self.manifest = manifest
        self.transport = transport
    }

    public func log(_ level: PluginLogLevel, _ message: @autoclosure () -> String) {
        guard level >= logLevel else { return }
        transport.send(PluginMessage(method: "log", params: ["level": .string(level.rawValue), "message": .string(message())]))
    }

    /// Sends a request to the host (for example `storage.list`) and blocks until it answers.
    ///
    /// - Throws: The host `PluginErrorPayload`, or `pluginError` when the channel closed.
    public func request(_ method: String, params: PluginValue = [:]) throws -> PluginValue {
        nextRequestID += 1
        let id = nextRequestID
        transport.send(PluginMessage(id: id, method: method, params: params))
        while let message = transport.receive() {
            guard message.method == nil, message.id == id else {
                deferred.append(message)
                continue
            }
            if let error = message.error {
                throw error
            }
            return message.result ?? .null
        }
        throw PluginErrorPayload(code: .pluginError, message: "host channel closed")
    }
}
