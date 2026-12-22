import Foundation
import SwiftEditPluginCore
import SwiftEditPluginProtocol

/// In-memory stand-in for the host storage broker, keyed by path relative to the plugin data folder.
///
/// It answers `storage.list`, `storage.read`, `storage.readPrefix` and `storage.write` with the same
/// result shapes as the app, and `methodNotFound` for any other host method, so a plugin test fails
/// the same way it would against a host that does not offer the method.
public final class FakePluginHost {
    public var files: [String: Data]

    public init(files: [String: Data] = [:]) {
        self.files = files
    }

    /// Answer to one plugin-to-host request.
    public func answer(_ method: String, params: PluginValue) -> Result<PluginValue, PluginErrorPayload> {
        switch method {
        case "storage.list":
            return .success(["entries": .array(entries(in: params["path"]?.stringValue ?? ""))])
        case "storage.read":
            guard let path = params["path"]?.stringValue else { return .failure(PluginErrorPayload(code: .invalidParams)) }
            guard let data = files[path], let content = String(data: data, encoding: .utf8) else {
                return .failure(PluginErrorPayload(code: .storageFailure))
            }
            return .success(["content": .string(content)])
        case "storage.readPrefix":
            return prefixes(params)
        case "storage.write":
            guard let path = params["path"]?.stringValue, let content = params["content"]?.stringValue else {
                return .failure(PluginErrorPayload(code: .invalidParams))
            }
            files[path] = Data(content.utf8)
            return .success(.null)
        default:
            return .failure(PluginErrorPayload(code: .methodNotFound))
        }
    }

    private func entries(in folder: String) -> [PluginValue] {
        let prefix = folder.isEmpty ? "" : folder.hasSuffix("/") ? folder : folder + "/"
        var names: [String: Bool] = [:]
        for (path, _) in files where path.hasPrefix(prefix) {
            let rest = path.dropFirst(prefix.count)
            if let slash = rest.firstIndex(of: "/") {
                names[String(rest[..<slash])] = true
            } else {
                names[String(rest)] = false
            }
        }
        return names.keys.sorted().map { name in
            let isDirectory = names[name] ?? false
            let size = isDirectory ? 0 : files[prefix + name]?.count ?? 0
            return ["name": .string(name), "directory": .bool(isDirectory), "size": .int(size)]
        }
    }

    private func prefixes(_ params: PluginValue) -> Result<PluginValue, PluginErrorPayload> {
        guard case .array(let values) = params["paths"] ?? .null, let maximum = params["maxBytes"]?.intValue else {
            return .failure(PluginErrorPayload(code: .invalidParams))
        }
        var items: [PluginValue] = []
        for value in values {
            guard let path = value.stringValue else { return .failure(PluginErrorPayload(code: .invalidParams)) }
            guard let data = files[path] else { return .failure(PluginErrorPayload(code: .storageFailure)) }
            items.append(["path": .string(path), "content": .string(String(decoding: data.prefix(maximum), as: UTF8.self))])
        }
        return .success(["items": .array(items)])
    }
}

/// Runs a plugin in-process through the real `PluginRuntime`, without a helper process or pipes.
///
/// Each `invoke` replays `initialize` and one `action.invoke`; host requests the plugin makes are
/// answered synchronously by `host` and recorded, so a test reads like the plugin's real traffic:
///
/// ```swift
/// let harness = PluginTestHarness(plugin: MyPlugin(), manifest: manifest, host: FakePluginHost(files: [:]))
/// let result = try harness.invoke("my.action", params: ["text": "hi"]).get()
/// ```
public final class PluginTestHarness {
    /// Plugin-to-host requests (`storage.*`, `http.request`, ...) in the order they were sent.
    public private(set) var recordedRequests: [PluginMessage] = []
    /// `log` notifications the plugin sent.
    public private(set) var recordedLogs: [PluginMessage] = []

    private let plugin: any SwiftEditPlugin
    private let manifest: PluginManifest
    private let host: FakePluginHost

    public init(plugin: any SwiftEditPlugin, manifest: PluginManifest, host: FakePluginHost = FakePluginHost()) {
        self.plugin = plugin
        self.manifest = manifest
        self.host = host
    }

    /// Runs one action and returns its result or the typed error the host would receive.
    public func invoke(_ action: String, params: [String: PluginValue] = [:]) -> Result<PluginValue, PluginErrorPayload> {
        var invokeParams = params
        invokeParams["action"] = .string(action)
        let transport = QueueTransport(host: host, incoming: [
            PluginMessage(id: QueueTransport.initializeID, method: "initialize", params: ["protocolVersions": [1], "logLevel": "debug"]),
            PluginMessage(id: QueueTransport.invokeID, method: "action.invoke", params: .object(invokeParams)),
        ])
        PluginRuntime(plugin: plugin, manifest: manifest, transport: transport).run()
        recordedRequests += transport.requests
        recordedLogs += transport.logs
        guard let response = transport.responses.first(where: { $0.id == QueueTransport.invokeID }) else {
            return .failure(PluginErrorPayload(code: .pluginError, message: "no response"))
        }
        if let error = response.error {
            return .failure(error)
        }
        return .success(response.result ?? .null)
    }
}

/// Host side of the in-memory channel: plugin requests are answered before the next queued host message.
private final class QueueTransport: PluginTransport {
    /// Host ids are far above the plugin's own request counter, which starts at 1.
    static let initializeID = 1_000_001
    static let invokeID = 1_000_002

    private let host: FakePluginHost
    private var incoming: [PluginMessage]
    private(set) var requests: [PluginMessage] = []
    private(set) var logs: [PluginMessage] = []
    private(set) var responses: [PluginMessage] = []

    init(host: FakePluginHost, incoming: [PluginMessage]) {
        self.host = host
        self.incoming = incoming
    }

    func receive() -> PluginMessage? {
        incoming.isEmpty ? nil : incoming.removeFirst()
    }

    func send(_ message: PluginMessage) {
        if let id = message.id, id == Self.initializeID || id == Self.invokeID {
            responses.append(message)
        } else if let id = message.id, let method = message.method {
            requests.append(message)
            let answer: PluginMessage = switch host.answer(method, params: message.params ?? [:]) {
            case .success(let result): PluginMessage(id: id, result: result)
            case .failure(let error): PluginMessage(id: id, error: error)
            }
            incoming.insert(answer, at: 0)
        } else if message.method == "log" {
            logs.append(message)
        }
    }
}
