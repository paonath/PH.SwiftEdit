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
    case invalidKind

    public var errorDescription: String? {
        switch self {
        case .tooLarge: "The plugin manifest is larger than 64 KiB."
        case .malformed: "The plugin manifest is not valid UTF-8 JSON."
        case .unsupportedSchema: "The plugin manifest schema version is not supported."
        case .invalidID: "The plugin identifier is not valid."
        case .invalidVersion: "The plugin version is not a semantic version."
        case .invalidEntry: "The plugin library name is not valid."
        case .unsupportedProtocol: "The plugin requires a protocol version this app does not support."
        case .invalidKind: "The plugin kind is not supported."
        }
    }
}

/// What a plugin package contains.
public enum PluginKind: String, Sendable, Equatable, Codable {
    /// A signed dylib the sandboxed helper loads through `swiftedit_plugin_main`.
    case library
    /// Data files only (for example fonts); the host reads them, no plugin code ever runs.
    case assets
}

/// `manifest.json` schema version 1. Unknown keys are ignored so later additive fields stay loadable.
///
/// Fields added by change 049 are optional on the wire, so every manifest written for 047 still decodes:
/// `kind` defaults to `library`, `entry` is required only for libraries, `minAppVersion` is optional,
/// and `contributes` is reserved for change 051 and ignored here.
public struct PluginManifest: Sendable, Equatable, Codable {
    public static let schemaVersion = 1
    public static let maximumByteCount = 64 * 1024

    public let schemaVersion: Int
    public let id: String
    public let name: String
    public let version: String
    public let protocolVersion: PluginProtocolRange
    public let kind: PluginKind
    /// File name of the library inside the plugin folder; `nil` for asset packs, which carry no code.
    public let entry: String?
    /// Lowest app version the plugin supports, as a semantic version.
    public let minAppVersion: String?
    public let capabilities: [String]

    /// Wire shape: `kind` stays a string so an unknown value maps to `invalidKind` instead of `malformed`.
    private struct WireManifest: Decodable {
        let schemaVersion: Int
        let id: String
        let name: String
        let version: String
        let protocolVersion: PluginProtocolRange
        let kind: String?
        let entry: String?
        let minAppVersion: String?
        let capabilities: [String]
    }

    /// Decodes and validates a manifest; the size is checked before the JSON is parsed (`API-005`).
    public static func decode(_ data: Data) throws(PluginManifestError) -> PluginManifest {
        guard data.count <= maximumByteCount else { throw .tooLarge }
        guard String(data: data, encoding: .utf8) != nil,
              let wire = try? JSONDecoder().decode(WireManifest.self, from: data) else {
            throw .malformed
        }
        guard let kind = PluginKind(rawValue: wire.kind ?? PluginKind.library.rawValue) else { throw .invalidKind }
        let manifest = PluginManifest(
            schemaVersion: wire.schemaVersion,
            id: wire.id,
            name: wire.name,
            version: wire.version,
            protocolVersion: wire.protocolVersion,
            kind: kind,
            entry: wire.entry,
            minAppVersion: wire.minAppVersion,
            capabilities: wire.capabilities
        )
        try manifest.validate()
        return manifest
    }

    /// An identifier is also a folder and log file name, so it cannot start with a dot.
    public static func isValidID(_ id: String) -> Bool {
        id.wholeMatch(of: /[a-z0-9\-][a-z0-9.\-]{2,63}/) != nil
    }

    /// Semantic version `MAJOR.MINOR.PATCH` with optional pre-release and build parts.
    public static func isSemanticVersion(_ value: String) -> Bool {
        value.wholeMatch(of: /(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9A-Za-z.\-]+)?(\+[0-9A-Za-z.\-]+)?/) != nil
    }

    private func validate() throws(PluginManifestError) {
        guard schemaVersion == Self.schemaVersion else { throw .unsupportedSchema }
        guard Self.isValidID(id) else { throw .invalidID }
        guard Self.isSemanticVersion(version) else { throw .invalidVersion }
        if let minAppVersion, !Self.isSemanticVersion(minAppVersion) { throw .invalidVersion }
        switch kind {
        case .library:
            guard let entry, Self.isSafeFileName(entry) else { throw .invalidEntry }
        case .assets:
            // An asset pack must never name code the helper could load.
            guard entry == nil else { throw .invalidEntry }
        }
        guard PluginProtocolVersion.negotiate(protocolVersion) != nil else { throw .unsupportedProtocol }
    }

    private static func isSafeFileName(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") && !name.contains("\0")
    }
}
