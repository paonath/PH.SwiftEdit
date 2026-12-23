import Foundation
import SwiftEditFitness
@testable import SwiftEditUI

/// Test-only bridge from `version.json` to the About descriptor; the shipped app reads `Info.plist` instead (`AR-014`).
extension AboutSheetDescriptor {
    /// Parses a `version.json` (`Nerdbank.GitVersioning`) payload via `InfoPlistVersionStamper`.
    /// - Throws: `PackagingFitnessError.invalidVersionManifest` for a malformed manifest.
    static func resolve(versionManifestData: Data) throws -> AboutSheetDescriptor {
        let stamp = try InfoPlistVersionStamper.parseVersionDescriptor(from: versionManifestData)
        return AboutSheetDescriptor(
            appName: officialAppName,
            shortVersion: stamp.shortVersionString,
            fullVersion: stamp.fullBuildVersionString,
            repositoryURL: officialRepositoryURL,
            licenseName: officialLicenseName,
            licenseURL: officialLicenseURL
        )
    }
}
