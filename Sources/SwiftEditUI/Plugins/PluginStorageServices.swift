#if os(macOS)
import Foundation
import SwiftEditCore
import SwiftEditPluginProtocol

/// The `storage.*` protocol handlers: maps plugin parameters to `PluginStorageBroker` and errors to closed codes.
public enum PluginStorageServices {
    public static func make(broker: PluginStorageBroker) -> PluginHostServices {
        { method, params in
            do {
                return try storageResult(method, params: params, broker: broker)
            } catch let error as PluginStorageError {
                let code: PluginErrorPayload.Code = error == .scopeViolation ? .storageScopeViolation : .storageFailure
                throw PluginErrorPayload(code: code)
            }
        }
    }

    private static func storageResult(_ method: String, params: PluginValue, broker: PluginStorageBroker) throws -> PluginValue {
        switch method {
        case "storage.list":
            let entries = try broker.listEntries(in: params["path"]?.stringValue ?? "")
            return ["entries": .array(entries.map { describe($0) })]
        case "storage.read":
            let data = try broker.readContent(of: try string("path", in: params))
            guard let content = String(data: data, encoding: .utf8) else { throw PluginStorageError.ioFailure }
            return ["content": .string(content)]
        case "storage.readPrefix":
            return try prefixes(params: params, broker: broker)
        case "storage.write":
            let content = try string("content", in: params)
            try broker.writeContent(Data(content.utf8), to: try string("path", in: params))
            return .null
        default:
            throw PluginErrorPayload(code: .methodNotFound)
        }
    }

    /// A prefix may cut a character, so it is decoded leniently.
    private static func prefixes(params: PluginValue, broker: PluginStorageBroker) throws -> PluginValue {
        guard case .array(let values) = params["paths"] ?? .null, let maximum = params["maxBytes"]?.intValue else {
            throw PluginErrorPayload(code: .invalidParams)
        }
        let paths = values.compactMap(\.stringValue)
        guard paths.count == values.count else { throw PluginErrorPayload(code: .invalidParams) }
        let contents = try broker.readPrefixes(of: paths, maximumBytes: maximum)
        let items: [PluginValue] = zip(paths, contents).map { path, data in
            ["path": .string(path), "content": .string(String(decoding: data, as: UTF8.self))]
        }
        return ["items": .array(items)]
    }

    private static func describe(_ entry: PluginStorageEntry) -> PluginValue {
        ["name": .string(entry.name), "directory": .bool(entry.isDirectory), "size": .int(entry.byteCount)]
    }

    private static func string(_ key: String, in params: PluginValue) throws -> String {
        guard let value = params[key]?.stringValue else { throw PluginErrorPayload(code: .invalidParams) }
        return value
    }
}
#endif
