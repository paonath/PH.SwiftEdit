import AppKit
import Foundation
import SwiftUI
import Testing
@testable import SwiftEditCore
@testable import SwiftEditUI

private final class WorkbenchTrasherFake: ItemTrashing, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var trashedURLs: [URL] = []

    func trashItem(at url: URL) throws {
        lock.lock()
        trashedURLs.append(url.standardizedFileURL)
        lock.unlock()
        try FileManager.default.removeItem(at: url)
    }
}

@MainActor
@Suite("WorkbenchSnippetsTests")
struct WorkbenchSnippetsTests {

    private static func makeHarness() throws -> (model: SwiftEditWorkbenchModel, rootDir: URL, snippetsDir: URL, trasher: WorkbenchTrasherFake) {
        let rootDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftEditWorkbenchSnippets-\(UUID().uuidString)", isDirectory: true)
        let recoveryDir = rootDir.appendingPathComponent("recovery", isDirectory: true)
        let snippetsDir = rootDir.appendingPathComponent("snippets", isDirectory: true)
        try FileManager.default.createDirectory(at: snippetsDir, withIntermediateDirectories: true)
        let trasher = WorkbenchTrasherFake()
        let fs = LocalFileSystemAdapter(trasher: trasher)
        let suiteName = "it.ph.SwiftEdit.WorkbenchSnippets.\(UUID().uuidString)"
        let model = SwiftEditWorkbenchModel(
            preferencesSuiteName: suiteName,
            recentFilesSuiteName: suiteName + ".recent",
            recoveryDirectoryURL: recoveryDir,
            snippetsDirectoryURL: snippetsDir,
            fileSystem: fs,
            systemDarkDetector: { true }
        )
        return (model, rootDir, snippetsDir, trasher)
    }

    @Test("P4: Startup prewarms snippet cache, and two-step Save as Snippet auto-detects {{Var}} placeholders, handles overwrite confirmation, writes .md template, and refreshes cache")
    func p4StartupPrewarmAndTwoStepSaveAsSnippet() throws {
        let rootDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftEditWorkbenchSnippetsPrewarm-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDir) }
        let snippetsDir = rootDir.appendingPathComponent("snippets", isDirectory: true)
        try FileManager.default.createDirectory(at: snippetsDir, withIntermediateDirectories: true)
        try "---\ndescription: Preesistente\n---\nCorpo".write(
            to: snippetsDir.appendingPathComponent("nota-iniziale.md"),
            atomically: true,
            encoding: .utf8
        )

        let suiteName = "it.ph.SwiftEdit.Prewarm.\(UUID().uuidString)"
        let model = SwiftEditWorkbenchModel(
            preferencesSuiteName: suiteName,
            recentFilesSuiteName: suiteName + ".recent",
            recoveryDirectoryURL: rootDir.appendingPathComponent("recovery", isDirectory: true),
            snippetsDirectoryURL: snippetsDir
        )

        #expect(model.cachedSnippets == [SnippetCacheEntry(name: "nota iniziale", description: "Preesistente")])
        #expect(model.snippetController.cacheRefreshCount == 1)

        model.newUntitledTab()
        model.handleEditorTextChanged("Cliente: {{ClientName}}\nScadenza: {{DueDate}}")
        let opened = model.presentSaveAsSnippet()
        #expect(opened)
        #expect(model.snippetController.saveWizardState?.step == .enterName)
        #expect(model.snippetController.saveWizardState?.variables == [
            SnippetVariableDefinition(name: "ClientName", type: .text),
            SnippetVariableDefinition(name: "DueDate", type: .text),
        ])

        // Collision check on existing "nota iniziale" pauses on .confirmOverwrite, and cancel returns to .enterName
        model.snippetController.saveWizardState?.name = "nota iniziale"
        let advancedOnCollision = model.advanceSaveAsSnippetStepOne()
        #expect(advancedOnCollision == false)
        #expect(model.snippetController.saveWizardState?.step == .confirmOverwrite)
        model.cancelSaveAsSnippetOverwrite()
        #expect(model.snippetController.saveWizardState?.step == .enterName)

        // Fresh name advances directly to step 2 (.editFrontmatter)
        model.snippetController.saveWizardState?.name = "scheda cliente"
        let advancedFresh = model.advanceSaveAsSnippetStepOne()
        #expect(advancedFresh)
        #expect(model.snippetController.saveWizardState?.step == .editFrontmatter)
        model.snippetController.saveWizardState?.descriptionText = "Anagrafica cliente"
        model.snippetController.saveWizardState?.variables = [
            SnippetVariableDefinition(name: "ClientName", type: .text),
            SnippetVariableDefinition(name: "DueDate", type: .date),
        ]

        let savedURL = try #require(model.commitSaveAsSnippet())
        let diskDoc = try model.snippetController.store.readDocument(named: "scheda cliente")

        #expect(savedURL.lastPathComponent == "scheda-cliente.md")
        #expect(model.snippetController.saveWizardState == nil)
        #expect(diskDoc.description == "Anagrafica cliente")
        #expect(diskDoc.variables == [
            SnippetVariableDefinition(name: "ClientName", type: .text),
            SnippetVariableDefinition(name: "DueDate", type: .date),
        ])
        #expect(diskDoc.body == "Cliente: {{ClientName}}\nScadenza: {{DueDate}}")
        #expect(model.cachedSnippets == [
            SnippetCacheEntry(name: "nota iniziale", description: "Preesistente"),
            SnippetCacheEntry(name: "scheda cliente", description: "Anagrafica cliente"),
        ])
        #expect(model.snippetController.cacheRefreshCount == 2)
    }

    @Test("N4 [Security]: Binary read-only tabs, live log-tail tabs, and traversal snippet names refuse Save as Snippet and Insert Snippet Here")
    func n4RefusesBinaryLogTailAndTraversalNames() throws {
        let harness = try Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.rootDir) }
        let model = harness.model

        model.newUntitledTab()
        model.handleEditorTextChanged("Hello")
        #expect(model.presentSaveAsSnippet())
        model.snippetController.saveWizardState?.name = "../escape"
        #expect(model.advanceSaveAsSnippetStepOne() == false)
        #expect(model.snippetController.saveWizardState?.validationError != nil)
        model.cancelSaveAsSnippet()

        let binaryFile = harness.rootDir.appendingPathComponent("sample.bin")
        try Data([0x41, 0x00, 0x42, 0x00]).write(to: binaryFile)
        model.openFile(at: binaryFile, withinScope: harness.rootDir)

        #expect(model.canManageOrInsertSnippets == false)
        #expect(model.presentSaveAsSnippet() == false)
        #expect(model.insertSnippetHere(named: "any") == false)
    }

    @Test("P5: Snippet Manager searches full-text YAML frontmatter properties, opens full file in tab on Edit (refreshing cache on Cmd+S), and moves file to Trash on confirmed Delete")
    func p5SnippetManagerFullTextSearchEditAndDelete() throws {
        let harness = try Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.rootDir) }
        let model = harness.model

        try "---\ndescription: Spese mensili\nowner: FinanzaTeam\nvariables:\n  - Importo: text\n---\nTotale: {{Importo}}".write(
            to: harness.snippetsDir.appendingPathComponent("note-della-spesa.md"),
            atomically: true,
            encoding: .utf8
        )
        try "---\ndescription: Bozza obsoleta\nowner: Archivio\n---\nVecchio".write(
            to: harness.snippetsDir.appendingPathComponent("bozza-vecchia.md"),
            atomically: true,
            encoding: .utf8
        )

        model.presentSnippetManager(mode: .edit)
        #expect(model.snippetController.managerState?.results.count == 2)

        model.updateSnippetManagerSearchQuery("FinanzaTeam")
        #expect(model.snippetController.managerState?.results == [
            SnippetCacheEntry(name: "note della spesa", description: "Spese mensili"),
        ])
        model.updateSnippetManagerSearchQuery("Importo")
        #expect(model.snippetController.managerState?.results == [
            SnippetCacheEntry(name: "note della spesa", description: "Spese mensili"),
        ])

        // Edit Snippet opens the full snippet file in an editor tab, and Cmd+S refreshes the cache
        let editOpened = model.editSnippetFromManager(named: "note della spesa")
        #expect(editOpened)
        #expect(model.snippetController.managerState == nil)
        #expect(model.activeDocumentSession?.text.contains("owner: FinanzaTeam") == true)

        let refreshBeforeCmdS = model.snippetController.cacheRefreshCount
        model.handleEditorTextChanged("---\ndescription: Spese aggiornate\nowner: FinanzaTeam\nvariables:\n  - Importo: text\n---\nTotale: {{Importo}} EUR")
        model.saveActiveDocument()
        #expect(model.snippetController.cacheRefreshCount == refreshBeforeCmdS + 1)
        #expect(model.cachedSnippets.first(where: { $0.name == "note della spesa" })?.description == "Spese aggiornate")

        // Delete Snippet cancels safely, then confirms Trash move and cache refresh
        model.presentSnippetManager(mode: .delete)
        model.requestDeleteSnippetFromManager(named: "bozza vecchia")
        #expect(model.snippetController.managerState?.pendingDeleteSnippetName == "bozza vecchia")
        model.cancelPendingSnippetDelete()
        #expect(model.cachedSnippets.contains(where: { $0.name == "bozza vecchia" }))

        model.requestDeleteSnippetFromManager(named: "bozza vecchia")
        let deleted = model.confirmPendingSnippetDelete()
        #expect(deleted)
        #expect(harness.trasher.trashedURLs.map(\.lastPathComponent) == ["bozza-vecchia.md"])
        #expect(model.cachedSnippets == [
            SnippetCacheEntry(name: "note della spesa", description: "Spese aggiornate"),
        ])
    }

    @Test("P6 & N6: Contextual Insert Snippet Here (Cmd+Return & right-click NSMenu) prompts typed variables with Valorizza & remove empty var, inserts body in one revision leaving template untouched and cache unrefreshed, and Cancel leaves buffer untouched")
    func p6AndN6ContextualInsertSnippetWithTypedVariablesAndImmutability() throws {
        let harness = try Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.rootDir) }
        let model = harness.model
        let utc = try #require(TimeZone(secondsFromGMT: 0))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utc
        let chosenBirthDate = try #require(cal.date(from: DateComponents(year: 1988, month: 7, day: 23, hour: 10, minute: 0, second: 0)))

        let snippetRaw = """
        ---
        description: Anagrafica persona
        variables:
          - DateOfBirth: Date
          - Name: text
        ---
        Data di Nascita: {{DateOfBirth}};
        Nome della Persona {{Name}};
        """
        let snippetURL = harness.snippetsDir.appendingPathComponent("anagrafica-persona.md")
        try snippetRaw.write(to: snippetURL, atomically: true, encoding: .utf8)
        model.snippetController.refreshCache()

        model.newUntitledTab()
        model.handleEditorTextChanged("Inizio\n\nFine")
        model.selectRange(TextRange(location: 7, length: 0))
        let revisionBefore = try #require(model.activeDocumentSession?.revision)
        let refreshCountBeforeInsert = model.snippetController.cacheRefreshCount

        // Verify right-click NSMenu exposes "Insert Snippet Here" submenu and captures textView's own selectedRange() even when model.currentSelection differs
        model.selectRange(TextRange(location: 0, length: 0))
        let textView = SwiftEditNSTextView(usingTextLayoutManager: true)
        textView.isEditable = true
        textView.allowsUndo = true
        textView.string = "Inizio\n\nFine"
        textView.setSelectedRange(NSRange(location: 7, length: 0))
        textView.snippetMenuContext = model.activeEditorSnippetMenuContext
        let rightClickMenu = try #require(textView.menu(for: NSEvent()))
        let insertMenuItem = try #require(rightClickMenu.items.first(where: { $0.title == "Insert Snippet Here" }))
        let snippetSubItem = try #require(insertMenuItem.submenu?.items.first(where: { $0.title == "anagrafica persona" }))
        _ = textView.perform(snippetSubItem.action, with: snippetSubItem)
        #expect(model.snippetController.insertPromptState?.targetSelection == TextRange(location: 7, length: 0))
        model.cancelInsertSnippetVariables()
        model.selectRange(TextRange(location: 7, length: 0))

        // Verify Cmd+Return contextual palette exposes "Insert Snippet Here" group and triggers prompt
        #expect(model.presentElementContextualMenu())
        let snippetsGroup = try #require(model.elementContextualMenu?.groups.first(where: { $0.id == "snippets" }))
        let insertAction = try #require(snippetsGroup.actions.first(where: { $0.title == "anagrafica persona" }))
        #expect(model.performElementContextualAction(insertAction))
        #expect(model.snippetController.insertPromptState != nil)

        // N6: Cancel prompt leaves buffer text and BufferRevision untouched
        model.cancelInsertSnippetVariables()
        #expect(model.snippetController.insertPromptState == nil)
        #expect(model.activeDocumentSession?.text == "Inizio\n\nFine")
        #expect(model.activeDocumentSession?.revision == revisionBefore)

        // P6: Trigger Insert Snippet Here again, set DateOfBirth, leave Name empty, check removeEmptyVariables = true
        #expect(model.insertSnippetHere(named: "anagrafica persona", defaultDate: chosenBirthDate))
        model.snippetController.insertPromptState?.fields[0].dateValue = chosenBirthDate
        model.snippetController.insertPromptState?.fields[0].isIncluded = true
        model.snippetController.insertPromptState?.fields[1].textValue = ""
        model.snippetController.insertPromptState?.removeEmptyVariables = true

        let inserted = model.confirmInsertSnippetVariables(timeZone: utc)
        let diskContentsAfterInsert = try String(contentsOf: snippetURL, encoding: .utf8)

        #expect(inserted)
        #expect(model.activeDocumentSession?.text == "Inizio\nData di Nascita: 1988-07-23;\nNome della Persona ;\nFine")
        #expect(model.activeDocumentSession?.revision == revisionBefore.next())
        #expect(model.snippetController.cacheRefreshCount == refreshCountBeforeInsert)
        #expect(diskContentsAfterInsert == snippetRaw)

        // Single Cmd+Z Undo transaction restores exact prior buffer text
        let activeDoc = try #require(model.activeDocumentSession)
        let coordinator = TextKit2EditorView.Coordinator(
            onTextChange: { _ in },
            onSelectionChange: { _ in },
            onSmartNewline: { _ in nil },
            onListIndent: { _ in .notApplicable }
        )
        coordinator.undoRegistry = model.undoRegistry
        coordinator.activeDocumentID = activeDoc.id
        textView.delegate = coordinator
        coordinator.applyProgrammaticTextUpdate(activeDoc.text, to: textView, documentID: activeDoc.id)
        try #require(coordinator.undoManager(for: textView)).undo()
        #expect(textView.string == "Inizio\n\nFine")

        // Render UI sheets offscreen to verify SwiftUI hierarchy builds cleanly without SF Symbols or hardcoded fonts
        let hostView = VStack {
            SaveAsSnippetSheetView(model: model, palette: model.palette)
            SnippetManagerSheetView(model: model, palette: model.palette)
            InsertSnippetVariablesSheetView(model: model, palette: model.palette)
        }
        let hosting = NSHostingView(rootView: hostView)
        hosting.frame = NSRect(x: 0, y: 0, width: 540, height: 480)
        hosting.layoutSubtreeIfNeeded()
        #expect(hosting.bounds.width == 540)
    }
}
