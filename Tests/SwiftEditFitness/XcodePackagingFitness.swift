import Foundation

/// Typed errors raised during `XcodeApp/` bundle manifest, `AppIcon.appiconset`, or `nbgv` `Info.plist` validation (`AR-001`, `AR-014`).
public enum PackagingFitnessError: Error, Equatable, Sendable {
    case invalidVersionManifest
    case invalidPlistPayload
    case missingAppIconSlot(String)
}

/// Canonical bundle version pair extracted from `version.json` (`Nerdbank.GitVersioning`) (`AR-014`, `TEST-008`).
public struct VersionStampDescriptor: Equatable, Sendable {
    public let shortVersionString: String
    public let fullBuildVersionString: String

    public init(shortVersionString: String, fullBuildVersionString: String) {
        self.shortVersionString = shortVersionString
        self.fullBuildVersionString = fullBuildVersionString
    }
}

/// Single entitlement policy violation detected in a macOS or iOS `.entitlements` plist (`SEC-001`).
public struct EntitlementViolation: Equatable, Sendable {
    public let key: String
    public let reason: String

    public init(key: String, reason: String) {
        self.key = key
        self.reason = reason
    }
}

/// Audits `XcodeApp/` `.entitlements` manifests and `AppIcon.appiconset` asset catalogs (`AR-001`, `SEC-001`, `SEC-004`, `SEC-008`, `TEST-007`).
///
/// Security invariants:
/// - `com.apple.security.app-sandbox` MUST be explicitly `true` on both macOS and iOS (`SEC-001`).
/// - Only the plugin helper profile may carry `cs.disable-library-validation` and one read-only home exception, limited to the plugins folder.
/// - On macOS, only user-selected read-write, app-scoped bookmark, and outbound `network.client` (strictly for manual GitHub Releases HTTPS check) keys are allowlisted; `network.server`, `files.all`, `temporary-exception`, or library-validation-relaxation keys are rejected fail-closed (`SEC-001`, `SEC-004`, `SEC-008`).
public enum EntitlementsFitnessValidator {
    public enum TargetPlatform: String, Sendable {
        case macOS
        case iOS
        /// `SwiftEditPluginHost`: App Sandbox is mandatory and library validation may be relaxed (`SEC-001`).
        case macOSPluginHelper
    }

    private static let helperReadOnlyExceptionKey = "com.apple.security.temporary-exception.files.home-relative-path.read-only"
    private static let helperReadOnlyPaths = ["/.SwiftEdit/plugins/"]

    public static let allowedPluginHelperEntitlements: Set<String> = [
        "com.apple.security.app-sandbox",
        "com.apple.security.cs.disable-library-validation",
        helperReadOnlyExceptionKey,
    ]

    public static let allowedMacOSEntitlements: Set<String> = [
        "com.apple.security.app-sandbox",
        "com.apple.security.files.user-selected.read-write",
        "com.apple.security.files.bookmarks.app-scope",
        "com.apple.security.network.client",
    ]

    public static let allowedIOSEntitlements: Set<String> = [
        "com.apple.security.app-sandbox",
    ]

    /// Parses an XML or binary `.entitlements` plist and returns any security policy violations sorted by entitlement key.
    public static func validate(plistData: Data, platform: TargetPlatform) throws -> [EntitlementViolation] {
        guard let dict = (try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil)) as? [String: Any] else {
            throw PackagingFitnessError.invalidPlistPayload
        }

        var violations: [EntitlementViolation] = []
        if platform != .macOS, (dict["com.apple.security.app-sandbox"] as? Bool) != true {
            violations.append(EntitlementViolation(
                key: "com.apple.security.app-sandbox",
                reason: "App Sandbox must be enabled on \(platform.rawValue) (SEC-001)"
            ))
        }

        if platform == .macOSPluginHelper,
           let exception = dict[helperReadOnlyExceptionKey],
           (exception as? [String]) != helperReadOnlyPaths {
            violations.append(EntitlementViolation(
                key: helperReadOnlyExceptionKey,
                reason: "The plugin helper read-only exception is limited to the plugins folder (SEC-001)"
            ))
        }

        let allowedKeys = allowedEntitlements(for: platform)
        for key in dict.keys where !allowedKeys.contains(key) {
            violations.append(EntitlementViolation(
                key: key,
                reason: "Forbidden entitlement key outside SEC-001 least-privilege allowlist"
            ))
        }

        return violations.sorted { $0.key < $1.key }
    }

    private static func allowedEntitlements(for platform: TargetPlatform) -> Set<String> {
        switch platform {
        case .macOS: allowedMacOSEntitlements
        case .iOS: allowedIOSEntitlements
        case .macOSPluginHelper: allowedPluginHelperEntitlements
        }
    }

    /// Verifies that `Contents.json` inside `appiconsetURL` exists and every referenced PNG slot resolves on disk with `expectedPNGCount` unique PNG files (`AR-001`, `UI-001`, `TEST-007`).
    public static func verifyAppIconCatalog(at appiconsetURL: URL, expectedPNGCount: Int) throws -> Bool {
        let contentsURL = appiconsetURL.appendingPathComponent("Contents.json")
        let rawData: Data
        do {
            rawData = try Data(contentsOf: contentsURL)
        } catch {
            throw PackagingFitnessError.missingAppIconSlot("Contents.json")
        }

        struct CatalogManifest: Decodable {
            struct Slot: Decodable {
                let filename: String?
            }
            let images: [Slot]
        }

        let manifest: CatalogManifest
        do {
            manifest = try JSONDecoder().decode(CatalogManifest.self, from: rawData)
        } catch {
            throw PackagingFitnessError.invalidPlistPayload
        }

        var uniquePNGs: Set<String> = []
        for slot in manifest.images {
            guard let filename = slot.filename, !filename.isEmpty else {
                throw PackagingFitnessError.missingAppIconSlot("<unassigned-slot>")
            }
            let fileURL = appiconsetURL.appendingPathComponent(filename)
            guard FileManager.default.fileExists(atPath: fileURL.path) else {
                throw PackagingFitnessError.missingAppIconSlot(filename)
            }
            uniquePNGs.insert(filename)
        }

        return uniquePNGs.count == expectedPNGCount
    }
}

/// Deterministically stamps and validates `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist` from `version.json` (`AR-014`, `TEST-008`).
public enum InfoPlistVersionStamper {
    private struct NbgvManifest: Decodable {
        let version: String
    }

    /// Parses `version.json` (`Nerdbank.GitVersioning`), extracting `shortVersionString` (`X.Y.Z`) and `fullBuildVersionString` (`X.Y.Z-prerelease`).
    public static func parseVersionDescriptor(from versionJsonData: Data) throws -> VersionStampDescriptor {
        let manifest: NbgvManifest
        do {
            manifest = try JSONDecoder().decode(NbgvManifest.self, from: versionJsonData)
        } catch {
            throw PackagingFitnessError.invalidVersionManifest
        }
        let trimmed = manifest.version.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw PackagingFitnessError.invalidVersionManifest
        }
        let shortPrefix = extractNumericSemVerPrefix(from: trimmed)
        guard !shortPrefix.isEmpty else {
            throw PackagingFitnessError.invalidVersionManifest
        }
        return VersionStampDescriptor(
            shortVersionString: shortPrefix,
            fullBuildVersionString: trimmed
        )
    }

    /// Returns a new XML `Info.plist` `Data` payload with `CFBundleShortVersionString` and `CFBundleVersion` stamped from `descriptor`.
    public static func stampInfoPlist(plistData: Data, descriptor: VersionStampDescriptor) throws -> Data {
        guard var plistDict = (try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil)) as? [String: Any] else {
            throw PackagingFitnessError.invalidPlistPayload
        }
        plistDict["CFBundleShortVersionString"] = descriptor.shortVersionString
        plistDict["CFBundleVersion"] = descriptor.fullBuildVersionString
        do {
            return try PropertyListSerialization.data(fromPropertyList: plistDict, format: .xml, options: 0)
        } catch {
            throw PackagingFitnessError.invalidPlistPayload
        }
    }

    /// Reads `CFBundleShortVersionString` and `CFBundleVersion` from an `Info.plist` payload.
    public static func readStampedVersions(from plistData: Data) throws -> VersionStampDescriptor {
        guard let plistDict = (try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil)) as? [String: Any],
              let shortVersion = plistDict["CFBundleShortVersionString"] as? String,
              let fullVersion = plistDict["CFBundleVersion"] as? String else {
            throw PackagingFitnessError.invalidPlistPayload
        }
        return VersionStampDescriptor(
            shortVersionString: shortVersion,
            fullBuildVersionString: fullVersion
        )
    }

    /// Synchronizes `CFBundleShortVersionString` and `CFBundleVersion` in `infoPlistURL` from `versionJsonURL` whenever out of date (`AR-014`, `TEST-008`).
    /// - Parameters:
    ///   - infoPlistURL: File URL of `XcodeApp/Info.plist`.
    ///   - versionJsonURL: File URL of `version.json` (`Nerdbank.GitVersioning`).
    /// - Returns: The synchronized `VersionStampDescriptor` persisted on disk.
    @discardableResult
    public static func synchronizeInfoPlistIfNeeded(at infoPlistURL: URL, from versionJsonURL: URL) throws -> VersionStampDescriptor {
        let versionData = try Data(contentsOf: versionJsonURL)
        let descriptor = try parseVersionDescriptor(from: versionData)
        let currentPlistData = try Data(contentsOf: infoPlistURL)
        let currentVersions = try? readStampedVersions(from: currentPlistData)
        if currentVersions != descriptor {
            let updatedData = try stampInfoPlist(plistData: currentPlistData, descriptor: descriptor)
            try updatedData.write(to: infoPlistURL, options: .atomic)
        }
        return try readStampedVersions(from: Data(contentsOf: infoPlistURL))
    }

    private static func extractNumericSemVerPrefix(from rawVersion: String) -> String {
        let base = rawVersion.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: true).first.map(String.init) ?? ""
        return base.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: true).first.map(String.init) ?? ""
    }
}
