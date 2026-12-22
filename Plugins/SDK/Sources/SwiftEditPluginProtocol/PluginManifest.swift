import Foundation

/// Protocol versions this build of the host and of `SwiftEditPluginCore` speak.
public enum PluginProtocolVersion {
    public static let supported = [1]

    /// Highest version common to this build and `range`, or `nil` when they do not overlap.
    public static func negotiate(_ range: PluginProtocolRange) -> Int? {
        supported.filter { $0 >= range.min && $0 <= range.max }.max()
    }
}

/// Inclusive protocol version range a plugin declares.
public struct PluginProtocolRange: Sendable, Equatable, Codable {
    public let min: Int
    public let max: Int

    public init(min: Int, max: Int) {
        self.min = min
        self.max = max
    }
}

/// Why a `manifest.json` was rejected. Cases carry no value, so no path or plugin text can leak (`API-006`).
public enum PluginManifestError: Error, Equatable, Sendable, CaseIterable, LocalizedError {
    case tooLarge
    case malformed
    case unsupportedSchema
    case invalidID
    case invalidVersion
    case invalidEntry
    case unsupportedProtocol

    public var errorDescription: String? {
        switch self {
        case .tooLarge: "The plugin manifest is larger than 64 KiB."
        case .malformed: "The plugin manifest is not valid UTF-8 JSON."
        case .unsupportedSchema: "The plugin manifest schema version is not supported."
        case .invalidID: "The plugin identifier is not valid."
        case .invalidVersion: "The plugin version is not a semantic version."
        case .invalidEntry: "The plugin library name is not valid."
        case .unsupportedProtocol: "The plugin requires a protocol version this app does not support."
        }
    }
}

/// `manifest.json` schema version 1. Unknown keys are ignored so later additive fields stay loadable.
public struct PluginManifest: Sendable, Equatable, Codable {
    public static let schemaVersion = 1
    public static let maximumByteCount = 64 * 1024

    public let schemaVersion: Int
    public let id: String
    public let name: String
    public let version: String
    public let protocolVersion: PluginProtocolRange
    /// File name of the library inside the plugin folder.
    public let entry: String
    public let capabilities: [String]

    /// Decodes and validates a manifest; the size is checked before the JSON is parsed (`API-005`).
    public static func decode(_ data: Data) throws(PluginManifestError) -> PluginManifest {
        guard data.count <= maximumByteCount else { throw .tooLarge }
        guard String(data: data, encoding: .utf8) != nil,
              let manifest = try? JSONDecoder().decode(PluginManifest.self, from: data) else {
            throw .malformed
        }
        try manifest.validate()
        return manifest
    }

    /// An identifier is also a folder and log file name, so it cannot start with a dot.
    public static func isValidID(_ id: String) -> Bool {
        id.wholeMatch(of: /[a-z0-9\-][a-z0-9.\-]{2,63}/) != nil
    }

    private func validate() throws(PluginManifestError) {
        guard schemaVersion == Self.schemaVersion else { throw .unsupportedSchema }
        guard Self.isValidID(id) else { throw .invalidID }
        let semanticVersion = /(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9A-Za-z.\-]+)?(\+[0-9A-Za-z.\-]+)?/
        guard version.wholeMatch(of: semanticVersion) != nil else { throw .invalidVersion }
        guard !entry.isEmpty, !entry.hasPrefix("."), !entry.contains("/"), !entry.contains("\0") else {
            throw .invalidEntry
        }
        guard PluginProtocolVersion.negotiate(protocolVersion) != nil else { throw .unsupportedProtocol }
    }
}
