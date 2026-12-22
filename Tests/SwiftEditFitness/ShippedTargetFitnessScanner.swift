import Foundation

/// Reports fitness types declared in shipped sources, which must live only in the test-only `SwiftEditFitness` target (`AR-001`).
public enum ShippedTargetFitnessScanner {
    /// Primary fitness types; any of them under `Sources/` means test-only code ships in the app.
    public static let fitnessTypeNames: [String] = [
        "ArchitectureImportScanner",
        "PackageManifestDumpValidator",
        "CodeModularityFitnessScanner",
        "ConstitutionGovernanceValidator",
        "CodeCoverageThresholdEvaluator",
        "PackagingFitnessError",
        "EntitlementsFitnessValidator",
        "InfoPlistVersionStamper",
        "ShippedTargetFitnessScanner",
        "SizeBudgetEvaluator",
    ]

    private static var declaration: Regex<(Substring, Substring)> { /^\s*(?:@\w+\s+)*(?:(?:public|internal|package|private|fileprivate|final|indirect)\s+)*(?:enum|struct|class|actor|protocol)\s+(\w+)\b/ }

    /// Scans one Swift source text and returns one violation per declared fitness type.
    /// - Parameters:
    ///   - content: Raw Swift source.
    ///   - filePath: Path reported on violation.
    public static func scanSource(content: String, filePath: String) -> [ArchitectureFitnessViolation] {
        content.split(separator: "\n", omittingEmptySubsequences: false).compactMap { line in
            guard let match = String(line).firstMatch(of: declaration),
                  fitnessTypeNames.contains(String(match.1)) else { return nil }
            return ArchitectureFitnessViolation(
                filePath: filePath,
                reason: "Fitness type '\(match.1)' must live in the test-only SwiftEditFitness target (AR-001)"
            )
        }
    }

    /// Scans every `.swift` file below `directoryURL` (hidden files skipped), sorted by path.
    /// - Throws: An I/O error when a file cannot be read as UTF-8.
    public static func scanDirectory(at directoryURL: URL) throws -> [ArchitectureFitnessViolation] {
        guard let enumerator = FileManager.default.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        let files = enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }.sorted { $0.path < $1.path }
        return try files.flatMap { try scanSource(content: String(contentsOf: $0, encoding: .utf8), filePath: $0.path) }
    }
}
