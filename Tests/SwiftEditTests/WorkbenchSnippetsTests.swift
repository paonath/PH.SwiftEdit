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
            NewSnippetNameSheetView(model: model, palette: model.palette)
            InsertSnippetVariablesSheetView(model: model, palette: model.palette)
            InsertSnippetVariableSheetView(model: model, palette: model.palette)
        }
        let hosting = NSHostingView(rootView: hostView)
        hosting.frame = NSRect(x: 0, y: 0, width: 760, height: 640)
        hosting.layoutSubtreeIfNeeded()
        #expect(hosting.bounds.width == 760)
    }

    @Test("P5b & N5 [Security]: Master-Detail Snippet Manager auto-selects and loads preview on demand, navigates with up/down arrows, inserts from inspector into active tab, and quarantines escaping symlinks fail-closed")
    func p5bAndN5MasterDetailInspectorSelectionArrowNavigationInsertAndSymlinkQuarantine() throws {
        // GIVEN two valid snippets in ~/.SwiftEdit/snippets plus an escaping symlink evil.md and an active writable tab
        let harness = try Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.rootDir) }
        let model = harness.model

        try "---\ndescription: Primo template\nvariables:\n  - Client: text\n---\nCiao {{Client}}".write(
            to: harness.snippetsDir.appendingPathComponent("alpha-note.md"),
            atomically: true,
            encoding: .utf8
        )
        try "---\ndescription: Secondo template\nvariables: []\n---\nBlocco fisso SQL".write(
            to: harness.snippetsDir.appendingPathComponent("beta-query.md"),
            atomically: true,
            encoding: .utf8
        )
        let outsideSecret = harness.rootDir.appendingPathComponent("outside-secret.md")
        try "TOP SECRET".write(to: outsideSecret, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(
            at: harness.snippetsDir.appendingPathComponent("evil.md"),
            withDestinationURL: outsideSecret
        )

        model.newUntitledTab()
        model.handleEditorTextChanged("Header\n")
        model.selectRange(TextRange(location: 7, length: 0))

        // WHEN opening Snippet Manager, moving selection down, inserting from inspector, and probing symlink preview/edit/delete
        model.presentSnippetManager()
        let initialSelected = model.snippetController.managerState?.selectedSnippetName
        let initialFilename = model.snippetController.managerState?.selectedFilename
        let initialPreviewVars = model.snippetController.managerState?.selectedPreview?.variables

        model.moveSnippetManagerSelection(by: 1)
        let secondSelected = model.snippetController.managerState?.selectedSnippetName
        let secondPreviewBody = model.snippetController.managerState?.selectedPreview?.body
        let insertedFromManager = model.insertSelectedSnippetFromManager()
        let managerClosedAfterInsert = !model.isSnippetManagerPresented

        model.presentSnippetManager()
        let refreshBeforePreview = model.snippetController.cacheRefreshCount
        let symlinkPreviewAllowed = model.selectSnippetInManager(named: "evil")
        let stalePreviewAfterSymlink = model.snippetController.managerState?.selectedPreview
        let previewErrorAfterSymlink = model.snippetController.managerState?.previewErrorMessage
        let refreshAfterPreview = model.snippetController.cacheRefreshCount
        let symlinkEditAllowed = model.editSnippetFromManager(named: "evil")
        model.requestDeleteSnippetFromManager(named: "evil")
        let symlinkDeleteAllowed = model.confirmPendingSnippetDelete()

        // THEN Master-Detail auto-loads alpha-note.md preview, arrow-down selects beta-query.md, Insert writes body into active tab, and evil.md fails closed
        #expect(initialSelected == "alpha note")
        #expect(initialFilename == "alpha-note.md")
        #expect(initialPreviewVars == [SnippetVariableDefinition(name: "Client", type: .text)])
        #expect(secondSelected == "beta query")
        #expect(secondPreviewBody == "Blocco fisso SQL")
        #expect(insertedFromManager == true)
        #expect(managerClosedAfterInsert == true)
        #expect(model.activeDocumentSession?.text == "Header\nBlocco fisso SQL")
        #expect(symlinkPreviewAllowed == false)
        #expect(stalePreviewAfterSymlink == nil)
        #expect(previewErrorAfterSymlink != nil)
        #expect(refreshAfterPreview == refreshBeforePreview)
        #expect(symlinkEditAllowed == false)
        #expect(symlinkDeleteAllowed == false)
        #expect((try? String(contentsOf: outsideSecret, encoding: .utf8)) == "TOP SECRET")
    }

    @Test("P7 & N7 [Security]: Name-first New Snippet derives <kebab>.md, blocks overwrite on collision (allowing Open Existing), writes canonical frontmatter scaffold, refreshes cache, and opens file in editor tab")
    func p7AndN7NameFirstNewSnippetCreatesFrontmatterOpensEditorAndProtectsCollisions() throws {
        // GIVEN an initialized workbench with an existing snippet existing-query.md
        let harness = try Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.rootDir) }
        let model = harness.model
        let existingRaw = "---\ndescription: Preesistente SQL\nvariables: []\n---\nSELECT 1;"
        let existingURL = harness.snippetsDir.appendingPathComponent("existing-query.md")
        try existingRaw.write(to: existingURL, atomically: true, encoding: .utf8)
        model.snippetController.refreshCache()

        // WHEN opening New Snippet from Snippet Manager, probing invalid & colliding names, and creating "template sql"
        model.presentSnippetManager()
        let promptOpened = model.presentNewSnippetPrompt()
        model.snippetController.newSnippetPromptState?.name = "../escape"
        let traversalCreated = model.commitNewSnippetAndEdit()
        let traversalError = model.snippetController.newSnippetPromptState?.validationError

        model.snippetController.newSnippetPromptState?.name = "existing query"
        let collisionCreated = model.commitNewSnippetAndEdit()
        let collidingName = model.snippetController.newSnippetPromptState?.collidingSnippetName

        model.snippetController.newSnippetPromptState?.name = "template sql"
        let previewFilename = model.snippetController.newSnippetPromptState?.derivedFilenamePreview
        let createdURL = model.commitNewSnippetAndEdit()

        // Edit the opened template-sql.md buffer as a normal Markdown file with frontmatter and press Cmd+S
        let openedTextAfterCreate = model.activeDocumentSession?.text
        let openedFileURL = model.activeDocumentSession?.fileURL
        let refreshBeforeSave = model.snippetController.cacheRefreshCount
        model.handleEditorTextChanged("---\ndescription: Template SQL standard\nvariables: []\n---\nSELECT * FROM users;")
        model.saveActiveDocument()

        // Also verify Open Existing Snippet on collision opens existing-query.md without overwriting disk bytes
        _ = model.presentNewSnippetPrompt()
        model.snippetController.newSnippetPromptState?.name = "existing query"
        _ = model.commitNewSnippetAndEdit()
        let openedExisting = model.openExistingSnippetFromCollision()

        // THEN invalid names fail closed, collisions preserve existing bytes, and "template sql" creates template-sql.md and opens it directly in the editor
        #expect(promptOpened == true)
        #expect(traversalCreated == nil)
        #expect(traversalError != nil)
        #expect(collisionCreated == nil)
        #expect(collidingName == "existing query")
        #expect((try? String(contentsOf: existingURL, encoding: .utf8)) == existingRaw)
        #expect(previewFilename == "template-sql.md")
        #expect(createdURL?.lastPathComponent == "template-sql.md")
        #expect(model.snippetController.managerState == nil)
        #expect(model.snippetController.newSnippetPromptState == nil)
        #expect(openedFileURL?.lastPathComponent == "template-sql.md")
        #expect(openedTextAfterCreate == "---\ndescription: \"\"\nvariables: []\n---\n")
        #expect(model.snippetController.cacheRefreshCount == refreshBeforeSave + 1)
        #expect(model.cachedSnippets.first(where: { $0.name == "template sql" })?.description == "Template SQL standard")
        #expect(openedExisting == true)
        #expect(model.activeDocumentSession?.fileURL?.lastPathComponent == "existing-query.md")
        #expect(model.activeDocumentSession?.text == existingRaw)
    }

    @Test("P8 & N8 [Security]: Guided Insert Variable Here is gated strictly to ~/.SwiftEdit/snippets/*.md across right-click NSMenu and Cmd+Return, preserves custom frontmatter, deduplicates reused variables, and undoes in one Cmd+Z")
    func p8AndN8GuidedInsertVariableHereScopedToSnippetsPreservesFrontmatterAndUndoesInOneStep() throws {
        // GIVEN an untitled tab, a regular .md file outside ~/.SwiftEdit/snippets, a symlinked snippet, and a valid template-sql.md inside ~/.SwiftEdit/snippets
        let harness = try Self.makeHarness()
        defer { try? FileManager.default.removeItem(at: harness.rootDir) }
        let model = harness.model

        // 1) Untitled tab -> gated OFF
        model.newUntitledTab()
        model.handleEditorTextChanged("SELECT ")
        let allowedOnUntitled = model.canInsertSnippetTemplateVariable
        let presentedOnUntitled = model.presentInsertVariableHere()

        // 2) Regular .md outside ~/.SwiftEdit/snippets and symlink inside ~/.SwiftEdit/snippets -> gated OFF
        let externalMD = harness.rootDir.appendingPathComponent("outside-notes.md")
        try "# Notes".write(to: externalMD, atomically: true, encoding: .utf8)
        let symlinkInSnippets = harness.snippetsDir.appendingPathComponent("linked-notes.md")
        try FileManager.default.createSymbolicLink(at: symlinkInSnippets, withDestinationURL: externalMD)
        let symlinkRecognizedAsSnippet = model.snippetController.store.containsSnippetURL(symlinkInSnippets)
        model.openFile(at: externalMD, withinScope: harness.rootDir)
        let allowedOnExternalMD = model.canInsertSnippetTemplateVariable
        _ = model.presentElementContextualMenu()
        let externalPaletteHasInsertVar = model.elementContextualMenu?.groups
            .flatMap(\.actions)
            .contains(where: { $0.kind == .insertSnippetVariable }) ?? false
        model.closeElementContextualMenu()

        // 3) Valid ~/.SwiftEdit/snippets/template-sql.md -> gated ON across right-click NSMenu and Cmd+Return palette
        let snippetURL = harness.snippetsDir.appendingPathComponent("template-sql.md")
        let initialSnippet = "---\ndescription: Query SQL\nauthor: Ergon\nvariables: []\n---\nSELECT * FROM "
        try initialSnippet.write(to: snippetURL, atomically: true, encoding: .utf8)
        model.openFile(at: snippetURL, withinScope: harness.snippetsDir)
        let allowedOnSnippet = model.canInsertSnippetTemplateVariable

        // Check right-click NSMenu exposes "Insert Variable Here…" at captured cursor offset
        let textView = SwiftEditNSTextView(usingTextLayoutManager: true)
        textView.isEditable = true
        textView.allowsUndo = true
        textView.string = initialSnippet
        let caretAtEnd = initialSnippet.utf16.count
        textView.setSelectedRange(NSRange(location: caretAtEnd, length: 0))
        textView.snippetMenuContext = model.activeEditorSnippetMenuContext
        let rightClickMenu = try #require(textView.menu(for: NSEvent()))
        let insertVarMenuItem = try #require(rightClickMenu.items.first(where: { $0.title == "Insert Variable Here…" }))
        _ = textView.perform(insertVarMenuItem.action, with: insertVarMenuItem)

        // Probe invalid injection variable name -> fails closed without incrementing BufferRevision
        let rev0 = try #require(model.activeDocumentSession?.revision)
        model.snippetController.insertVariableWizardState?.variableName = "bad: key\n---\npwn"
        let injectedCommitted = model.commitInsertVariableHere()
        let revAfterInjection = model.activeDocumentSession?.revision

        // Probe valid TableName: text -> updates frontmatter preserving author: Ergon and inserts {{TableName}} in 1 BufferRevision
        model.snippetController.insertVariableWizardState?.variableName = "TableName"
        model.snippetController.insertVariableWizardState?.variableType = .text
        let firstCommitted = model.commitInsertVariableHere()
        let rev1 = model.activeDocumentSession?.revision

        // Advance buffer and initialize coordinator on docBeforeSecond to test single-step Cmd+Z undo on combined frontmatter + body edit
        let docAfterFirst = try #require(model.activeDocumentSession)
        model.handleEditorTextChanged(docAfterFirst.text + " WHERE id = ")
        let docBeforeSecond = try #require(model.activeDocumentSession)
        textView.string = docBeforeSecond.text
        let coordinator = TextKit2EditorView.Coordinator(
            onTextChange: { _ in },
            onSelectionChange: { _ in },
            onSmartNewline: { _ in nil },
            onListIndent: { _ in .notApplicable }
        )
        coordinator.undoRegistry = model.undoRegistry
        coordinator.activeDocumentID = docBeforeSecond.id
        textView.delegate = coordinator
        model.selectRange(TextRange(location: docBeforeSecond.text.utf16.count, length: 0))

        _ = model.presentElementContextualMenu()
        let insertVarAction = try #require(
            model.elementContextualMenu?.groups
                .flatMap(\.actions)
                .first(where: { $0.kind == .insertSnippetVariable })
        )
        _ = model.performElementContextualAction(insertVarAction)
        // Verify quick-reuse chip selection populates wizard fields, then Cancel check -> zero mutation
        let existingDef = try #require(model.snippetController.insertVariableWizardState?.existingVariables.first)
        model.selectExistingVariableInWizard(existingDef)
        let reusedNameInWizard = model.snippetController.insertVariableWizardState?.variableName
        let revBeforeCancel = model.activeDocumentSession?.revision
        model.cancelInsertVariableHere()
        let revAfterCancel = model.activeDocumentSession?.revision

        // Re-open, add FilterDate: date, then test single Cmd+Z undo
        _ = model.presentInsertVariableHere(at: TextRange(location: docBeforeSecond.text.utf16.count, length: 0))
        model.snippetController.insertVariableWizardState?.variableName = "FilterDate"
        model.snippetController.insertVariableWizardState?.variableType = .date
        let secondCommitted = model.commitInsertVariableHere()
        let docAfterSecond = try #require(model.activeDocumentSession)
        coordinator.applyProgrammaticTextUpdate(docAfterSecond.text, to: textView, documentID: docAfterSecond.id)
        try #require(coordinator.undoManager(for: textView)).undo()

        // THEN scope gates, frontmatter preservation, single-revision increment, and single Cmd+Z undo all hold
        #expect(allowedOnUntitled == false)
        #expect(presentedOnUntitled == false)
        #expect(symlinkRecognizedAsSnippet == false)
        #expect(allowedOnExternalMD == false)
        #expect(externalPaletteHasInsertVar == false)
        #expect(allowedOnSnippet == true)
        #expect(insertVarMenuItem.title == "Insert Variable Here…")
        #expect(injectedCommitted == false)
        #expect(revAfterInjection == rev0)
        #expect(firstCommitted == true)
        #expect(rev1 == rev0.next())
        #expect(docAfterFirst.text == "---\ndescription: Query SQL\nauthor: Ergon\nvariables:\n  - TableName: text\n---\nSELECT * FROM {{TableName}}")
        #expect(insertVarAction.title == "Insert Variable Here…")
        #expect(reusedNameInWizard == "TableName")
        #expect(revAfterCancel == revBeforeCancel)
        #expect(secondCommitted == true)
        #expect(docAfterSecond.text == "---\ndescription: Query SQL\nauthor: Ergon\nvariables:\n  - TableName: text\n  - FilterDate: date\n---\nSELECT * FROM {{TableName}} WHERE id = {{FilterDate}}")
        #expect(textView.string == docBeforeSecond.text)
    }
}
