#if os(macOS)
import Foundation
import SwiftEditCore

extension SwiftEditWorkbenchModel {
    /// `Help > Show Log Files`: opens the log folder in Finder.
    /// A missing folder or a symbolic link is reported as unavailable and never followed (`SEC-003`).
    public func showLogFiles() {
        let folder = deps.logDirectoryURL
        let type = (try? FileManager.default.attributesOfItem(atPath: folder.path))?[.type] as? FileAttributeType
        guard type == .typeDirectory else {
            statusBannerMessage = "Log files are unavailable."
            return
        }
        do {
            try deps.desktopWorkspace.openFolderInFinder(folderURL: folder, withinScope: folder)
        } catch {
            deps.diagnostics.report(.logFilesRevealFailed, metadata: [.error: .error(DiagnosticErrorCode(error))])
            statusBannerMessage = "Log files are unavailable."
        }
    }
}
#endif
