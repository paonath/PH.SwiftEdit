#if os(macOS)
import Foundation
import Testing
@testable import SwiftEditCore
@testable import SwiftEditUI

private final class RecordingDiagnostics: DiagnosticsReporting, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [(DiagnosticEvent, [DiagnosticKey: DiagnosticValue])] = []

    func report(_ event: DiagnosticEvent, metadata: [DiagnosticKey: DiagnosticValue]) {
        lock.withLock { storage.append((event, metadata)) }
    }

    var events: [DiagnosticEvent] { lock.withLock { storage.map(\.0) } }

    func metadata(of event: DiagnosticEvent) -> [String] {
        lock.withLock { storage.filter { $0.0 == event } }
            .flatMap { $0.1.map { "\($0.key.rawValue)=\($0.value)" } }
            .sorted()
    }
}

/// Delegates to the in-memory fake but fails every write with an error that carries a path.
private struct WriteFailingFileSystem: FileSystemProviding {
    let base: InMemoryFileSystemFake

    func fileAttributes(at url: URL, withinScope scopeURL: URL?) throws -> FileAttributesDescriptor {
        try base.fileAttributes(at: url, withinScope: scopeURL)
    }
    func readData(at url: URL, maxBytes: Int?, withinScope scopeURL: URL?) throws -> Data {
        try base.readData(at: url, maxBytes: maxBytes, withinScope: scopeURL)
    }
    func writeAtomic(data: Data, to url: URL, withinScope scopeURL: URL?) throws {
        throw NSError(domain: "FakeDomain", code: 28, userInfo: [NSFilePathErrorKey: url.path])
    }
    func createDirectory(named name: String, in parentURL: URL, withinScope scopeURL: URL?) throws -> URL {
        try base.createDirectory(named: name, in: parentURL, withinScope: scopeURL)
    }
    func createFile(named name: String, contents: Data, in parentURL: URL, withinScope scopeURL: URL?) throws -> URL {
        try base.createFile(named: name, contents: contents, in: parentURL, withinScope: scopeURL)
    }
    func renameItem(at itemURL: URL, toName newName: String, withinScope scopeURL: URL?) throws -> URL {
        try base.renameItem(at: itemURL, toName: newName, withinScope: scopeURL)
    }
    func pasteItem(from sourceURL: URL, toDirectory destinationDirectoryURL: URL, mode: PasteMode, withinScope scopeURL: URL?) throws -> URL {
        try base.pasteItem(from: sourceURL, toDirectory: destinationDirectoryURL, mode: mode, withinScope: scopeURL)
    }
    func trashItem(at itemURL: URL, withinScope scopeURL: URL?) throws {
        try base.trashItem(at: itemURL, withinScope: scopeURL)
    }
}

private struct FailingFetcher: HTTPDataFetching {
    func fetch(request: URLRequest) async throws -> (Data, Int) { throw URLError(.notConnectedToInternet) }
}

@MainActor
@Suite("WorkbenchDiagnosticsTests")
struct WorkbenchDiagnosticsTests {

    private let diagnostics = RecordingDiagnostics()
    private let files = InMemoryFileSystemFake()
    private let root: URL
    private let note: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftEditDiagnostics-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        note = root.appendingPathComponent("note.md")
        files.seed(url: note, data: Data("# Title\n".utf8))
    }

    private func makeModel(fileSystem: (any FileSystemProviding)? = nil) -> SwiftEditWorkbenchModel {
        SwiftEditWorkbenchModel(
            preferencesStore: InMemoryKeyValueStore(),
            recentFilesStore: InMemoryKeyValueStore(),
            recoveryDirectoryURL: root.appendingPathComponent("Recovery", isDirectory: true),
            fileSystem: fileSystem ?? files,
            systemDarkDetector: { true },
            updateFetcher: FailingFetcher(),
            diagnostics: diagnostics
        )
    }

    @Test("P1: opening and saving a document report one event each with its kind")
    func p1OpenAndSave() {
        let model = makeModel()

        model.openFile(at: note, withinScope: nil)
        model.saveDocument(to: note)

        #expect(diagnostics.events == [.documentOpened, .documentSaved])
        #expect(diagnostics.metadata(of: .documentSaved) == ["kind=markdown"])
    }

    @Test("P1: an asynchronous open reports one event")
    func p1AsyncOpen() async {
        let model = makeModel()

        await model.openFileAsync(at: note, withinScope: nil)

        #expect(diagnostics.events == [.documentOpened])
    }

    @Test("N1 [Security]: a failed save reports kind, error domain and code only")
    func n1FailedSave() {
        let model = makeModel(fileSystem: WriteFailingFileSystem(base: files))
        model.openFile(at: note, withinScope: nil)

        model.saveDocument(to: note)

        #expect(diagnostics.events == [.documentOpened, .documentSaveFailed])
        #expect(diagnostics.metadata(of: .documentSaveFailed) == ["error=FakeDomain#28", "kind=markdown"])
    }

    @Test("N1 [Security]: failed synchronous and asynchronous opens report without the name")
    func n1FailedOpen() async {
        let model = makeModel()
        let missing = root.appendingPathComponent(".secret")

        model.openFile(at: missing, withinScope: nil)
        await model.openFileAsync(at: missing, withinScope: nil)

        #expect(diagnostics.events == [.documentOpenFailed, .documentOpenFailed])
        #expect(diagnostics.metadata(of: .documentOpenFailed).contains("kind=dotfile"))
    }

    @Test("P1: a session restore reports the number of restored tabs")
    func p1RecoveryCompleted() throws {
        let store = SessionRecoveryStore(recoveryDirectoryURL: root.appendingPathComponent("Recovery", isDirectory: true))
        let draft = DocumentSession(fileURL: nil, text: "draft")
        try store.saveRecoverySnapshot(draft.snapshot)
        try store.saveManifest(SessionRecoveryManifest(
            tabs: [TabDescriptor(id: draft.id, title: "Untitled", isDirty: true)], activeTabID: draft.id))

        _ = makeModel()

        #expect(diagnostics.events == [.recoveryRestoreCompleted])
        #expect(diagnostics.metadata(of: .recoveryRestoreCompleted) == ["count=1"])
    }

    @Test("N1: an unreadable recovery manifest is reported")
    func n1RecoveryUnreadable() throws {
        let recovery = root.appendingPathComponent("Recovery", isDirectory: true)
        try FileManager.default.createDirectory(at: recovery, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: recovery.appendingPathComponent("session-manifest.json"))

        _ = makeModel()

        #expect(diagnostics.events == [.recoveryManifestUnreadable])
    }

    @Test("P1: starting and stopping a log tail report once, and refreshes report nothing")
    func p1LogTail() {
        let log = root.appendingPathComponent("server.log")
        files.seed(url: log, data: Data("INFO up\n".utf8))
        let model = makeModel()
        model.openFile(at: log, withinScope: nil)

        model.startLogTail(mode: .direct)
        model.startLogTail(mode: .inverse)
        model.activeLogTail?.pollNow()
        model.stopLogTail()
        model.stopLogTail()

        #expect(diagnostics.events == [.documentOpened, .logTailStarted, .logTailStopped])
    }

    @Test("P1: closing a tab with a running tail reports the stop")
    func p1CloseRunningTail() throws {
        let model = makeModel()
        model.openFile(at: note, withinScope: nil)
        model.startLogTail(mode: .direct)
        let id = try #require(model.tabSession.activeTabID)

        model.closeTab(id: id)

        #expect(diagnostics.events == [.documentOpened, .logTailStarted, .logTailStopped])
    }

    @Test("N1: a failed update check reports the outcome without the error message")
    func n1UpdateFailed() async {
        let model = makeModel()

        await model.performUpdateCheck(currentVersionOverride: "0.1.10", presentDialog: false)

        #expect(diagnostics.events == [.updateCheckCompleted])
        #expect(diagnostics.metadata(of: .updateCheckCompleted) == ["outcome=failed"])
    }
}
#endif
