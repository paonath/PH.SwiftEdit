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

    /// Snapshot of right-click snippet menu callbacks and cached snippets for editable `SwiftEditNSTextView` instances (`REQ-006`).
    public var activeEditorSnippetMenuContext: TextViewSnippetMenuContext? {
        guard canManageOrInsertSnippets else { return nil }
        return TextViewSnippetMenuContext(
            cachedSnippets: cachedSnippets,
            onInsertSnippet: { [weak self] snippetName, range in
                _ = self?.insertSnippetHere(named: snippetName, at: range)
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

    /// Opens `Snippet Manager…` and refreshes `cachedSnippets` to surface any third-party changes in `~/.SwiftEdit/snippets` (`REQ-005`).
    public func presentSnippetManager(mode: SnippetManagerActionMode = .edit) {
        snippetController.refreshCache()
        snippetController.managerState = SnippetManagerState(
            mode: mode,
            searchQuery: "",
            results: snippetController.cachedSnippets
        )
    }

    /// Filters `Snippet Manager` entries across `name`, `description`, and on-demand full-text YAML frontmatter properties (`REQ-005`).
    public func updateSnippetManagerSearchQuery(_ query: String) {
        guard var state = snippetController.managerState else { return }
        state.searchQuery = query
        state.results = snippetController.store.searchFrontmatter(
            query: query,
            cachedEntries: snippetController.cachedSnippets
        )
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
                removeEmptyVariables: false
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

private extension SwiftEditWorkbenchModel {
    static func prepareInitialSaveWizardState(from session: DocumentSession, activeTitle: String) -> SaveAsSnippetWizardState {
        let suggestedFilename = activeTitle.lowercased().hasSuffix(".md") ? activeTitle : "\(activeTitle).md"
        let parsedExisting = try? SnippetTemplateCodec.parseDocument(from: session.text, filename: suggestedFilename)
        let cleanBody = parsedExisting?.body ?? SnippetTemplateCodec.stripLeadingFrontmatter(from: session.text)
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
