#if os(macOS)
import Foundation
import Testing
@testable import SwiftEditCore
@testable import SwiftEditUI

@MainActor
private final class FolderOpenSpy: DesktopWorkspaceIntegrating {
    private(set) var openedFolders: [URL] = []

    func revealInFinder(itemURL: URL, withinScope scopeURL: URL?) throws {}

    func openFolderInFinder(folderURL: URL, withinScope scopeURL: URL?) throws {
        try DesktopWorkspaceValidator.verifyDirectoryConfinement(folderURL: folderURL, withinScope: scopeURL)
        openedFolders.append(folderURL)
    }

    func openInTerminal(targetURL: URL, withinScope scopeURL: URL?, explicitBundleIdentifier: String?) throws -> TerminalLaunchResolution {
        throw CocoaError(.featureUnsupported)
    }
}

@MainActor
@Suite("ShowLogFilesTests")
struct ShowLogFilesTests {

    private let desktop = FolderOpenSpy()
    private let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftEditShowLogs-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    private func makeModel(logs: URL) -> SwiftEditWorkbenchModel {
        SwiftEditWorkbenchModel(
            preferencesStore: InMemoryKeyValueStore(),
            recentFilesStore: InMemoryKeyValueStore(),
            recoveryDirectoryURL: root.appendingPathComponent("Recovery", isDirectory: true),
            desktopWorkspace: desktop,
            systemDarkDetector: { true },
            logDirectoryURL: logs
        )
    }

    @Test("P1: the log folder is opened in Finder")
    func p1FolderOpened() throws {
        let logs = root.appendingPathComponent("logs", isDirectory: true)
        try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)

        makeModel(logs: logs).showLogFiles()

        #expect(desktop.openedFolders.map(\.lastPathComponent) == ["logs"])
    }

    @Test("N1: a missing folder shows the unavailable banner and opens nothing")
    func n1MissingFolder() {
        let model = makeModel(logs: root.appendingPathComponent("absent", isDirectory: true))

        model.showLogFiles()

        #expect(model.statusBannerMessage == "Log files are unavailable.")
        #expect(desktop.openedFolders.isEmpty)
    }

    @Test("N1 [Security]: a symlinked log folder is never opened")
    func n1SymlinkedFolder() throws {
        let link = root.appendingPathComponent("link", isDirectory: true)
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: root.path)
        let model = makeModel(logs: link)

        model.showLogFiles()

        #expect(model.statusBannerMessage == "Log files are unavailable.")
        #expect(desktop.openedFolders.isEmpty)
    }
}
#endif
