import Foundation
import SwiftEditCore
import SwiftUI

#if os(macOS)
import AppKit

/// Snippet startup cache, two-step `Save as Snippet…`, `Snippet Manager…`, and contextual `Insert Snippet Here` workflows for `SwiftEditWorkbenchModel` (`REQ-003..REQ-006`, `UI-005`).
extension SwiftEditWorkbenchModel {
    public var snippetController: WorkbenchSnippetController { domainControllers.snippet }
    public var cachedSnippets: [SnippetCacheEntry] { snippetController.cachedSnippets }

    public var isSaveAsSnippetPresented: Bool {
        get { snippetController.saveWizardState != nil }
        set { if !newValue { cancelSaveAsSnippet() } }
    }

    public var isSnippetManagerPresented: Bool {
        get { snippetController.managerState != nil }
        set { if !newValue { dismissSnippetManager() } }
    }

    public var isInsertSnippetVariablesPresented: Bool {
        get { snippetController.insertPromptState != nil }
        set { if !newValue { cancelInsertSnippetVariables() } }
    }

    /// `true` when the active document is writable (not binary read-only, not live log-tail) and eligible for `Save as Snippet` or `Insert Snippet Here`.
    public var canManageOrInsertSnippets: Bool {
        guard activeLogTail == nil,
              activeBinaryInspection == nil,
              safetyBanner.canSave,
              let activeID = tabSession.activeTabID,
              !logTailOnlyTabIDs.contains(activeID),
              let session = sessionsByID[activeID],
              !session.isBinaryReadOnly else {
            return false
        }
        return true
    }

    /// Snapshot of right-click snippet menu callbacks and cached snippets for editable `SwiftEditNSTextView` instances (`REQ-006`, `REQ-008`).
    public var activeEditorSnippetMenuContext: TextViewSnippetMenuContext? {
        guard canManageOrInsertSnippets else { return nil }
        return TextViewSnippetMenuContext(
            cachedSnippets: cachedSnippets,
            canInsertVariable: canInsertSnippetTemplateVariable,
            onInsertSnippet: { [weak self] snippetName, range in
                _ = self?.insertSnippetHere(named: snippetName, at: range)
            },
            onInsertVariable: { [weak self] range in
                _ = self?.presentInsertVariableHere(at: range)
            },
            onSaveAsSnippet: { [weak self] in
                _ = self?.presentSaveAsSnippet()
            },
            onOpenSnippetManager: { [weak self] in
                self?.presentSnippetManager()
            }
        )
    }

    /// Opens step 1 of `Save as Snippet…`, pre-detecting `{{<var-name>}}` placeholders and preserving any existing frontmatter metadata (`REQ-004`).
    @discardableResult
    public func presentSaveAsSnippet() -> Bool {
        guard canManageOrInsertSnippets,
              let session = activeDocumentSession else {
            statusBannerMessage = "Save as Snippet is unavailable on binary or live-tail tabs."
            return false
        }
        let prepared = Self.prepareInitialSaveWizardState(from: session, activeTitle: activeTabTitle)
        snippetController.saveWizardState = prepared
        return true
    }

    /// Validates the step-1 snippet `name` and checks `~/.SwiftEdit/snippets` for collisions, pausing on `.confirmOverwrite` when needed (`REQ-004`).
    @discardableResult
    public func advanceSaveAsSnippetStepOne() -> Bool {
        guard var wizard = snippetController.saveWizardState else { return false }
        let trimmedName = wizard.name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            _ = try SnippetTemplateCodec.filenameFromName(trimmedName)
            let alreadyExists = try snippetController.store.snippetExists(named: trimmedName)
            wizard.name = trimmedName
            wizard.validationError = nil
            if alreadyExists {
                wizard.step = .confirmOverwrite
                snippetController.saveWizardState = wizard
                return false
            }
            wizard.step = .editFrontmatter
            snippetController.saveWizardState = wizard
            return true
        } catch {
            wizard.validationError = "Invalid snippet name: use letters, numbers, spaces, or hyphens without path separators."
            snippetController.saveWizardState = wizard
            return false
        }
    }

    /// Proceeds from collision warning to step-2 frontmatter editing after explicit overwrite confirmation (`REQ-004`).
    public func confirmSaveAsSnippetOverwrite() {
        guard var wizard = snippetController.saveWizardState, wizard.step == .confirmOverwrite else { return }
        wizard.step = .editFrontmatter
        wizard.validationError = nil
        snippetController.saveWizardState = wizard
    }

    /// Returns from overwrite confirmation back to step-1 name input without touching existing snippet files (`REQ-004`).
    public func cancelSaveAsSnippetOverwrite() {
        guard var wizard = snippetController.saveWizardState, wizard.step == .confirmOverwrite else { return }
        wizard.step = .enterName
        snippetController.saveWizardState = wizard
    }

    /// Writes the compiled Markdown snippet template to `~/.SwiftEdit/snippets/<kebab-name>.md` and refreshes `cachedSnippets` (`REQ-004`).
    @discardableResult
    public func commitSaveAsSnippet() -> URL? {
        guard var wizard = snippetController.saveWizardState else { return nil }
        do {
            let savedURL = try snippetController.store.saveSnippet(
                name: wizard.name,
                description: wizard.descriptionText,
                variables: wizard.variables,
                body: wizard.templateBody,
                allowOverwrite: true,
                lineEnding: wizard.lineEnding
            )
            snippetController.saveWizardState = nil
            snippetController.refreshCache()
            statusBannerMessage = "Saved snippet \(savedURL.lastPathComponent)."
            requestEditorFocus()
            return savedURL
        } catch {
            wizard.validationError = "Save snippet failed: \(error)"
            snippetController.saveWizardState = wizard
            return nil
        }
    }

    /// Cancels `Save as Snippet…` without writing files.
    public func cancelSaveAsSnippet() {
        snippetController.saveWizardState = nil
        requestEditorFocus()
    }

    /// Opens `Snippet Manager…`, refreshes `cachedSnippets`, and loads the initial Master-Detail selection preview on demand (`REQ-005`).
    public func presentSnippetManager(mode: SnippetManagerActionMode = .edit) {
        snippetController.refreshCache()
        var initialState = SnippetManagerState(
            mode: mode,
            searchQuery: "",
            results: snippetController.cachedSnippets
        )
        snippetController.reconcileSelectionAndPreview(on: &initialState)
        snippetController.managerState = initialState
    }

    /// Filters `Snippet Manager` entries across `name`, `description`, and on-demand full-text YAML frontmatter properties (`REQ-005`).
    public func updateSnippetManagerSearchQuery(_ query: String) {
        guard var state = snippetController.managerState else { return }
        state.searchQuery = query
        state.results = snippetController.search(query)
        snippetController.reconcileSelectionAndPreview(on: &state, reusingPreview: true)
        snippetController.managerState = state
    }

    /// Reads and opens the full snippet `.md` file in an editor tab for full Markdown/YAML editing (`REQ-005`).
    @discardableResult
    public func editSnippetFromManager(named name: String) -> Bool {
        do {
            _ = try snippetController.store.readDocument(named: name)
            let fileURL = try snippetController.store.resolveSnippetFileURL(named: name)
            snippetController.managerState = nil
            openFile(at: fileURL, withinScope: snippetController.store.snippetsDirectoryURL)
            return true
        } catch {
            statusBannerMessage = "Cannot open snippet \"\(name)\": \(error)"
            return false
        }
    }

    /// Stages `name` for Trash confirmation inside `Snippet Manager` (`REQ-005`).
    public func requestDeleteSnippetFromManager(named name: String) {
        guard var state = snippetController.managerState else { return }
        state.pendingDeleteSnippetName = name
        snippetController.managerState = state
    }

    /// Moves the pending snippet file to the system Trash and refreshes `cachedSnippets` (`REQ-005`).
    @discardableResult
    public func confirmPendingSnippetDelete() -> Bool {
        guard var state = snippetController.managerState,
              let targetName = state.pendingDeleteSnippetName else {
            return false
        }
        state.pendingDeleteSnippetName = nil
        snippetController.managerState = state
        do {
            try snippetController.store.deleteSnippet(named: targetName)
            snippetController.refreshCache()
            statusBannerMessage = "Moved snippet \"\(targetName)\" to Trash."
            return true
        } catch {
            statusBannerMessage = "Delete snippet failed: \(error)"
            return false
        }
    }

    /// Cancels a pending snippet deletion leaving the `.md` template and cache intact.
    public func cancelPendingSnippetDelete() {
        guard var state = snippetController.managerState else { return }
        state.pendingDeleteSnippetName = nil
        snippetController.managerState = state
    }

    /// Closes `Snippet Manager…` and restores editor focus.
    public func dismissSnippetManager() {
        snippetController.managerState = nil
        snippetController.newSnippetPromptState = nil
        requestEditorFocus()
    }

    /// Reads the selected snippet in full on demand (without refreshing `cachedSnippets`) and either inserts its body immediately or presents the typed Variable Fill dialog (`REQ-003`, `REQ-006`).
    @discardableResult
    public func insertSnippetHere(
        named name: String,
        at overrideSelection: SwiftEditCore.TextRange? = nil,
        defaultDate: Date = Date()
    ) -> Bool {
        guard canManageOrInsertSnippets else { return false }
        let targetRange = overrideSelection ?? currentSelection
        do {
            let document = try snippetController.store.readDocument(named: name)
            if document.variables.isEmpty {
                return applyRenderedSnippetBody(document.body, replacing: targetRange)
            }
            let fields = document.variables.map { definition in
                SnippetVariableInputField(
                    definition: definition,
                    isIncluded: true,
                    textValue: "",
                    dateValue: defaultDate,
                    boolValue: false
                )
            }
            snippetController.insertPromptState = InsertSnippetPromptState(
                document: document,
                targetSelection: targetRange,
                fields: fields,
                removeEmptyVariables: false,
                targetDocumentID: tabSession.activeTabID
            )
            return true
        } catch {
            statusBannerMessage = "Insert snippet failed: \(error)"
            return false
        }
    }

    /// Renders `{{<var-name>}}` placeholders in a single pass and inserts only the rendered body at the captured cursor range as one undoable edit (`REQ-002`, `REQ-006`).
    @discardableResult
    public func confirmInsertSnippetVariables(timeZone: TimeZone = .current) -> Bool {
        guard let prompt = snippetController.insertPromptState else { return false }
        let renderedBody = SnippetTemplateCodec.renderBody(
            prompt.document.body,
            definitions: prompt.document.variables,
            values: prompt.resolvedValuesMap(),
            removeEmptyVariables: prompt.removeEmptyVariables,
            timeZone: timeZone
        )
        snippetController.insertPromptState = nil
        if let targetID = prompt.targetDocumentID, targetID != tabSession.activeTabID {
            statusBannerMessage = "Snippet not inserted: the active tab changed."
            return false
        }
        let applied = applyRenderedSnippetBody(renderedBody, replacing: prompt.targetSelection)
        requestEditorFocus()
        return applied
    }

    /// Cancels the Variable Fill dialog without mutating the editor buffer or template file (`REQ-006`).
    public func cancelInsertSnippetVariables() {
        snippetController.insertPromptState = nil
        requestEditorFocus()
    }
}

extension NewSnippetPromptState {
    /// Live `<kebab-name>.md` preview derived from `name`, or `nil` when `name` is empty or invalid (`REQ-007`).
    public var derivedFilenamePreview: String? {
        try? SnippetTemplateCodec.filenameFromName(name)
    }
}

/// Master-Detail `Snippet Manager` selection/preview, name-first `New Snippet…`, and guided `Insert Variable Here…` workflows (`REQ-005`, `REQ-007`, `REQ-008`, `UI-005`).
extension SwiftEditWorkbenchModel {
    /// Selects `name` inside `Snippet Manager` and loads its confined `SnippetDocument` preview on demand (`REQ-005`, `SEC-003`).
    @discardableResult
    public func selectSnippetInManager(named name: String?) -> Bool {
        guard var state = snippetController.managerState else { return false }
        let loaded = snippetController.loadPreview(named: name, into: &state)
        if !loaded, let err = state.previewErrorMessage {
            statusBannerMessage = err
        }
        snippetController.managerState = state
        return loaded
    }

    /// Moves the active selection in `Snippet Manager` by `delta` (`-1` for Up, `+1` for Down) and refreshes the right-hand inspector (`REQ-005`, `UI-010`).
    public func moveSnippetManagerSelection(by delta: Int) {
        guard let state = snippetController.managerState, !state.results.isEmpty else { return }
        let currentIndex = state.results.firstIndex { $0.name == state.selectedSnippetName }
            ?? (delta >= 0 ? -1 : state.results.count)
        let nextIndex = min(max(currentIndex + delta, 0), state.results.count - 1)
        _ = selectSnippetInManager(named: state.results[nextIndex].name)
    }

    /// Opens the currently selected snippet from `Snippet Manager` in a writable editor tab (`REQ-005`).
    @discardableResult
    public func editSelectedSnippetFromManager() -> Bool {
        guard let selectedName = snippetController.managerState?.selectedSnippetName else { return false }
        return editSnippetFromManager(named: selectedName)
    }

    /// Closes `Snippet Manager` and invokes contextual `Insert Snippet Here` for the currently selected snippet (`REQ-005`, `REQ-006`).
    @discardableResult
    public func insertSelectedSnippetFromManager() -> Bool {
        guard canManageOrInsertSnippets,
              let selectedName = snippetController.managerState?.selectedSnippetName else {
            return false
        }
        snippetController.managerState = nil
        let inserted = insertSnippetHere(named: selectedName)
        requestEditorFocus()
        return inserted
    }

    /// `true` when `New Snippet…` was opened standalone outside `Snippet Manager` (`REQ-007`).
    public var isNewSnippetPromptPresented: Bool {
        get { snippetController.newSnippetPromptState != nil && snippetController.managerState == nil }
        set { if !newValue { cancelNewSnippetPrompt() } }
    }

    /// Presents the name-first `New Snippet…` prompt (inline inside `Snippet Manager` if open, or as a standalone sheet) (`REQ-007`).
    @discardableResult
    public func presentNewSnippetPrompt() -> Bool {
        snippetController.saveWizardState = nil
        snippetController.insertPromptState = nil
        snippetController.newSnippetPromptState = NewSnippetPromptState()
        return true
    }

    /// Validates the entered snippet `name`, blocks silent overwrite on collision, writes canonical YAML frontmatter to `~/.SwiftEdit/snippets/<kebab-name>.md`, refreshes `cachedSnippets`, and opens the file directly in an editor tab (`REQ-007`, `DATA-004`, `SEC-003`).
    @discardableResult
    public func commitNewSnippetAndEdit() -> URL? {
        guard var prompt = snippetController.newSnippetPromptState else { return nil }
        let trimmedName = prompt.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let canonicalName: String
        do {
            let filename = try SnippetTemplateCodec.filenameFromName(trimmedName)
            canonicalName = try SnippetTemplateCodec.nameFromFilename(filename)
        } catch {
            prompt.collidingSnippetName = nil
            prompt.validationError = "Invalid snippet name: use letters, numbers, spaces, or hyphens without path separators."
            snippetController.newSnippetPromptState = prompt
            return nil
        }

        do {
            if try snippetController.store.snippetExists(named: trimmedName) {
                prompt.name = trimmedName
                prompt.collidingSnippetName = canonicalName
                prompt.validationError = "A snippet named \"\(canonicalName)\" already exists in ~/.SwiftEdit/snippets."
                snippetController.newSnippetPromptState = prompt
                return nil
            }
            let savedURL = try snippetController.store.saveSnippet(
                name: trimmedName,
                description: "",
                variables: [],
                body: "",
                allowOverwrite: false,
                lineEnding: .lf
            )
            snippetController.newSnippetPromptState = nil
            snippetController.managerState = nil
            snippetController.refreshCache()
            openFile(at: savedURL, withinScope: snippetController.store.snippetsDirectoryURL)
            if let openedTextCount = activeDocumentSession?.text.utf16.count {
                currentSelection = SwiftEditCore.TextRange(location: openedTextCount, length: 0)
                programmaticSelectionToken += 1
            }
            statusBannerMessage = "Created snippet \(savedURL.lastPathComponent)."
            requestEditorFocus()
            return savedURL
        } catch {
            prompt.collidingSnippetName = nil
            prompt.validationError = "Cannot create snippet: \(error)"
            snippetController.newSnippetPromptState = prompt
            return nil
        }
    }

    /// Opens the colliding existing snippet directly in an editor tab without modifying its disk contents (`REQ-007`, `DATA-004`).
    @discardableResult
    public func openExistingSnippetFromCollision() -> Bool {
        guard let collidingName = snippetController.newSnippetPromptState?.collidingSnippetName else {
            return false
        }
        snippetController.newSnippetPromptState = nil
        return editSnippetFromManager(named: collidingName)
    }

    /// Cancels `New Snippet…` without writing files, returning to `Snippet Manager` if open or restoring editor focus.
    public func cancelNewSnippetPrompt() {
        snippetController.newSnippetPromptState = nil
        if snippetController.managerState == nil {
            requestEditorFocus()
        }
    }

    /// `true` when the guided `Insert Variable Here…` sheet is presented (`REQ-008`).
    public var isInsertVariableHerePresented: Bool {
        get { snippetController.insertVariableWizardState != nil }
        set { if !newValue { cancelInsertVariableHere() } }
    }

    /// `true` exclusively when the active writable tab is a confined non-symlink `.md` file inside `~/.SwiftEdit/snippets` (`REQ-008`, `SEC-003`).
    public var canInsertSnippetTemplateVariable: Bool {
        guard canManageOrInsertSnippets,
              let fileURL = activeDocumentSession?.fileURL else {
            return false
        }
        return snippetController.store.containsSnippetURL(fileURL)
    }

    /// Opens the guided `Insert Variable Here…` dialog for an active `~/.SwiftEdit/snippets/*.md` tab, pre-loading any already-declared frontmatter variables (`REQ-008`).
    @discardableResult
    public func presentInsertVariableHere(at overrideSelection: SwiftEditCore.TextRange? = nil) -> Bool {
        guard canInsertSnippetTemplateVariable,
              let session = activeDocumentSession else {
            return false
        }
        snippetController.saveWizardState = nil
        snippetController.newSnippetPromptState = nil
        snippetController.insertPromptState = nil
        let targetRange = overrideSelection ?? currentSelection
        let declared = SnippetVariableAuthoringCodec.extractDeclaredVariables(in: session.text)
        snippetController.insertVariableWizardState = InsertSnippetVariableWizardState(
            variableName: "",
            variableType: .text,
            targetSelection: targetRange,
            existingVariables: declared,
            targetDocumentID: session.id
        )
        return true
    }

    /// Populates the guided variable wizard with an already-declared frontmatter variable for one-click placeholder reuse (`REQ-008`).
    public func selectExistingVariableInWizard(_ definition: SnippetVariableDefinition) {
        guard var wizard = snippetController.insertVariableWizardState else { return }
        wizard.variableName = definition.name
        wizard.variableType = definition.type
        wizard.validationError = nil
        snippetController.insertVariableWizardState = wizard
    }

    /// Registers `- <VarName>: <type>` surgically in line-1 YAML frontmatter and inserts `{{<VarName>}}` at the target cursor in a single undoable `BufferRevision` (`REQ-008`, `BC-003`, `SEC-012`).
    @discardableResult
    public func commitInsertVariableHere() -> Bool {
        guard canInsertSnippetTemplateVariable,
              var wizard = snippetController.insertVariableWizardState,
              let activeID = tabSession.activeTabID,
              wizard.targetDocumentID == nil || wizard.targetDocumentID == activeID,
              var session = sessionsByID[activeID] else {
            return false
        }
        let trimmedName = wizard.variableName.trimmingCharacters(in: .whitespacesAndNewlines)
        let definition = SnippetVariableDefinition(name: trimmedName, type: wizard.variableType)
        do {
            let plan = try SnippetVariableAuthoringCodec.planVariableInsertion(
                in: session.text,
                targetSelection: wizard.targetSelection,
                variable: definition,
                lineEnding: .lf
            )
            _ = try session.applyTextEdits([plan.edit], expectedRevision: session.revision)
            session.reconcileDirtyState(against: savedBaselineByID[activeID])
            sessionsByID[activeID] = session
            try? tabSession.updateTabState(id: activeID, isDirty: session.isDirty, revision: session.revision)
            currentSelection = plan.caretAfterInsertion
            programmaticSelectionToken += 1
            snippetController.insertVariableWizardState = nil
            scheduleRecoveryPersist()
            refreshDiagnosticsForActiveDocument()
            requestEditorFocus()
            return true
        } catch {
            wizard.validationError = SnippetTemplateCodec.isValidVariableName(trimmedName)
                ? "Cannot update the frontmatter: write `variables:` as a block list (max \(SnippetTemplateCodec.maxVariables) entries)."
                : "Invalid variable name: start with a letter or underscore and use only ASCII letters, digits, '_', or '-' (max 64 chars)."
            snippetController.insertVariableWizardState = wizard
            return false
        }
    }

    /// Cancels `Insert Variable Here…` without mutating the editor buffer or `BufferRevision` (`REQ-008`).
    public func cancelInsertVariableHere() {
        snippetController.insertVariableWizardState = nil
        requestEditorFocus()
    }
}

private extension SwiftEditWorkbenchModel {
    static func prepareInitialSaveWizardState(from session: DocumentSession, activeTitle: String) -> SaveAsSnippetWizardState {
        let suggestedFilename = activeTitle.lowercased().hasSuffix(".md") ? activeTitle : "\(activeTitle).md"
        // A leading `---` block is snippet/Markdown metadata only in Markdown (or unsaved) buffers; in YAML and other
        // files it is document content and must stay in the template body.
        let sourceExtension = session.fileURL?.pathExtension.lowercased() ?? ""
        let hasFrontmatter = sourceExtension.isEmpty
            || DocumentLanguage.resolve(filename: session.fileURL?.lastPathComponent ?? "") == .markdown
        let parsedExisting = hasFrontmatter
            ? try? SnippetTemplateCodec.parseDocument(from: session.text, filename: suggestedFilename)
            : nil
        let cleanBody = parsedExisting?.body
            ?? (hasFrontmatter ? SnippetTemplateCodec.stripLeadingFrontmatter(from: session.text) : session.text)
        let existingTypes = Dictionary(uniqueKeysWithValues: (parsedExisting?.variables ?? []).map { ($0.name, $0.type) })

        var mergedVariables: [SnippetVariableDefinition] = parsedExisting?.variables ?? []
        var seenNames = Set(mergedVariables.map(\.name))
        for placeholder in SnippetTemplateCodec.detectBodyPlaceholders(in: cleanBody) where seenNames.insert(placeholder).inserted {
            mergedVariables.append(
                SnippetVariableDefinition(name: placeholder, type: existingTypes[placeholder] ?? .text)
            )
        }
        let defaultName = (try? SnippetTemplateCodec.nameFromFilename(suggestedFilename)) ?? ""
        return SaveAsSnippetWizardState(
            step: .enterName,
            name: defaultName,
            descriptionText: parsedExisting?.description ?? "",
            variables: mergedVariables,
            templateBody: cleanBody,
            lineEnding: session.lineEnding
        )
    }

    func applyRenderedSnippetBody(_ renderedBody: String, replacing targetRange: SwiftEditCore.TextRange) -> Bool {
        guard canManageOrInsertSnippets,
              let activeID = tabSession.activeTabID,
              var session = sessionsByID[activeID] else {
            return false
        }
        let utf16Count = session.text.utf16.count
        let clampedLoc = min(max(0, targetRange.location), utf16Count)
        let clampedLen = min(max(0, targetRange.length), utf16Count - clampedLoc)
        let safeRange = SwiftEditCore.TextRange(location: clampedLoc, length: clampedLen)
        let edit = TextEdit(range: safeRange, replacement: renderedBody)
        do {
            _ = try session.applyTextEdits([edit], expectedRevision: session.revision)
            session.reconcileDirtyState(against: savedBaselineByID[activeID])
            sessionsByID[activeID] = session
            try? tabSession.updateTabState(id: activeID, isDirty: session.isDirty, revision: session.revision)
            syncUntitledTabTitleIfNeeded(for: activeID, session: session)
            currentSelection = SwiftEditCore.TextRange(location: clampedLoc + renderedBody.utf16.count, length: 0)
            programmaticSelectionToken += 1
            scheduleRecoveryPersist()
            refreshDiagnosticsForActiveDocument()
            return true
        } catch {
            statusBannerMessage = "Snippet insertion failed: \(error)"
            return false
        }
    }
}
#endif
