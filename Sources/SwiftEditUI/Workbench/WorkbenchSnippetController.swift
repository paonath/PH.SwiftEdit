import Foundation
import SwiftEditCore
import SwiftUI

/// Step state of the two-step `Save as Snippet…` wizard (`REQ-004`).
public enum SaveAsSnippetStep: Equatable, Sendable {
    case enterName
    case confirmOverwrite
    case editFrontmatter
}

/// Value-type form state backing the two-step `Save as Snippet…` sheet (`REQ-004`).
public struct SaveAsSnippetWizardState: Equatable, Sendable {
    public var step: SaveAsSnippetStep
    public var name: String
    public var descriptionText: String
    public var variables: [SnippetVariableDefinition]
    public var templateBody: String
    public var lineEnding: LineEnding
    public var validationError: String?

    public init(
        step: SaveAsSnippetStep = .enterName,
        name: String = "",
        descriptionText: String = "",
        variables: [SnippetVariableDefinition] = [],
        templateBody: String = "",
        lineEnding: LineEnding = .lf,
        validationError: String? = nil
    ) {
        self.step = step
        self.name = name
        self.descriptionText = descriptionText
        self.variables = variables
        self.templateBody = templateBody
        self.lineEnding = lineEnding
        self.validationError = validationError
    }

    /// Appends a `text` variable named `Var<n>` that does not clash with any declared name.
    public mutating func appendNewVariable() {
        let used = Set(variables.map(\.name))
        var index = variables.count + 1
        while used.contains("Var\(index)") { index += 1 }
        variables.append(SnippetVariableDefinition(name: "Var\(index)", type: .text))
    }
}

/// Selected operation mode in the `Snippet Manager` window (`REQ-005`).
public enum SnippetManagerActionMode: String, CaseIterable, Equatable, Sendable {
    case edit = "Edit Snippet"
    case delete = "Delete Snippet"
}

/// Value-type search, Master-Detail selection, on-demand preview, and delete-confirmation state for `Snippet Manager` (`REQ-005`).
public struct SnippetManagerState: Equatable, Sendable {
    public var mode: SnippetManagerActionMode
    public var searchQuery: String
    public var results: [SnippetCacheEntry]
    public var selectedSnippetName: String?
    public var selectedPreview: SnippetDocument?
    public var selectedFilename: String?
    public var previewErrorMessage: String?
    public var pendingDeleteSnippetName: String?

    public init(
        mode: SnippetManagerActionMode = .edit,
        searchQuery: String = "",
        results: [SnippetCacheEntry] = [],
        selectedSnippetName: String? = nil,
        selectedPreview: SnippetDocument? = nil,
        selectedFilename: String? = nil,
        previewErrorMessage: String? = nil,
        pendingDeleteSnippetName: String? = nil
    ) {
        self.mode = mode
        self.searchQuery = searchQuery
        self.results = results
        self.selectedSnippetName = selectedSnippetName
        self.selectedPreview = selectedPreview
        self.selectedFilename = selectedFilename
        self.previewErrorMessage = previewErrorMessage
        self.pendingDeleteSnippetName = pendingDeleteSnippetName
    }
}

/// Value-type form state for the name-first `New Snippet…` prompt (`REQ-007`).
public struct NewSnippetPromptState: Equatable, Sendable {
    public var name: String
    public var collidingSnippetName: String?
    public var validationError: String?

    public init(
        name: String = "",
        collidingSnippetName: String? = nil,
        validationError: String? = nil
    ) {
        self.name = name
        self.collidingSnippetName = collidingSnippetName
        self.validationError = validationError
    }
}

/// Per-variable typed input state inside the `Insert Snippet Here` variable prompt (`REQ-006`).
public struct SnippetVariableInputField: Equatable, Sendable, Identifiable {
    public let definition: SnippetVariableDefinition
    /// Controls whether typed controls (`date`, `datetime`, `bool`) supply a value or remain empty for `remove empty var`.
    public var isIncluded: Bool
    public var textValue: String
    public var dateValue: Date
    public var boolValue: Bool

    public var id: String { definition.name }

    public init(
        definition: SnippetVariableDefinition,
        isIncluded: Bool = true,
        textValue: String = "",
        dateValue: Date = Date(),
        boolValue: Bool = false
    ) {
        self.definition = definition
        self.isIncluded = isIncluded
        self.textValue = textValue
        self.dateValue = dateValue
        self.boolValue = boolValue
    }

    /// Replaces only the seconds of `dateValue`. `Calendar.date(bySetting:)` searches forward, so lowering the
    /// seconds with it would also advance the minute.
    public mutating func setSeconds(_ seconds: Int, calendar: Calendar = .current) {
        let delta = min(max(0, seconds), 59) - calendar.component(.second, from: dateValue)
        dateValue = dateValue.addingTimeInterval(TimeInterval(delta))
    }

    /// Converts UI control bindings into a typed `SnippetVariableValue` (`.empty` when blank text or unchecked `"Valorizza"`).
    public func resolvedValue() -> SnippetVariableValue {
        switch definition.type {
        case .text:
            return textValue.isEmpty ? .empty : .text(textValue)
        case .date:
            return isIncluded ? .date(dateValue) : .empty
        case .datetime:
            return isIncluded ? .datetime(dateValue) : .empty
        case .bool:
            return isIncluded ? .bool(boolValue) : .empty
        }
    }
}

/// Value-type dialog state presented before inserting a snippet that declares frontmatter `variables` (`REQ-006`).
public struct InsertSnippetPromptState: Equatable, Sendable {
    public let document: SnippetDocument
    public let targetSelection: SwiftEditCore.TextRange
    /// Tab the prompt was opened on; insertion is refused if another tab became active meanwhile.
    public let targetDocumentID: DocumentID?
    public var fields: [SnippetVariableInputField]
    public var removeEmptyVariables: Bool

    public init(
        document: SnippetDocument,
        targetSelection: SwiftEditCore.TextRange,
        fields: [SnippetVariableInputField],
        removeEmptyVariables: Bool = false,
        targetDocumentID: DocumentID? = nil
    ) {
        self.targetDocumentID = targetDocumentID
        self.document = document
        self.targetSelection = targetSelection
        self.fields = fields
        self.removeEmptyVariables = removeEmptyVariables
    }

    /// Collects all field bindings keyed by variable identifier for single-pass `SnippetTemplateCodec.renderBody`.
    public func resolvedValuesMap() -> [String: SnippetVariableValue] {
        var map: [String: SnippetVariableValue] = [:]
        map.reserveCapacity(fields.count)
        for field in fields {
            map[field.definition.name] = field.resolvedValue()
        }
        return map
    }
}

/// Value-type form state for guided `Insert Variable Here…` on open `~/.SwiftEdit/snippets/*.md` tabs (`REQ-008`).
public struct InsertSnippetVariableWizardState: Equatable, Sendable {
    public var variableName: String
    public var variableType: SnippetVariableType
    public let targetSelection: SwiftEditCore.TextRange
    public let existingVariables: [SnippetVariableDefinition]
    /// Tab the wizard was opened on; insertion is refused if another tab became active meanwhile.
    public let targetDocumentID: DocumentID?
    public var validationError: String?

    public init(
        variableName: String = "",
        variableType: SnippetVariableType = .text,
        targetSelection: SwiftEditCore.TextRange = SwiftEditCore.TextRange(location: 0, length: 0),
        existingVariables: [SnippetVariableDefinition] = [],
        validationError: String? = nil,
        targetDocumentID: DocumentID? = nil
    ) {
        self.targetDocumentID = targetDocumentID
        self.variableName = variableName
        self.variableType = variableType
        self.targetSelection = targetSelection
        self.existingVariables = existingVariables
        self.validationError = validationError
    }
}

/// Contextual right-click menu configuration connecting `SwiftEditNSTextView` to snippet insertion and management (`REQ-006`, `REQ-008`, `UI-005`).
@MainActor
public struct TextViewSnippetMenuContext {
    public let cachedSnippets: [SnippetCacheEntry]
    public let canInsertVariable: Bool
    public let onInsertSnippet: (String, SwiftEditCore.TextRange?) -> Void
    public let onInsertVariable: ((SwiftEditCore.TextRange?) -> Void)?
    public let onSaveAsSnippet: () -> Void
    public let onOpenSnippetManager: () -> Void

    public init(
        cachedSnippets: [SnippetCacheEntry],
        canInsertVariable: Bool = false,
        onInsertSnippet: @escaping (String, SwiftEditCore.TextRange?) -> Void,
        onInsertVariable: ((SwiftEditCore.TextRange?) -> Void)? = nil,
        onSaveAsSnippet: @escaping () -> Void,
        onOpenSnippetManager: @escaping () -> Void
    ) {
        self.cachedSnippets = cachedSnippets
        self.canInsertVariable = canInsertVariable
        self.onInsertSnippet = onInsertSnippet
        self.onInsertVariable = onInsertVariable
        self.onSaveAsSnippet = onSaveAsSnippet
        self.onOpenSnippetManager = onOpenSnippetManager
    }
}

/// `@MainActor @Observable` sub-controller owning the startup `(name, description)` snippet cache and snippet dialog workflows (`REQ-003..REQ-006`, `UI-005`).
@MainActor
@Observable
public final class WorkbenchSnippetController {
    public internal(set) var cachedSnippets: [SnippetCacheEntry] = []
    public internal(set) var cacheRefreshCount: Int = 0
    public var saveWizardState: SaveAsSnippetWizardState?
    public var managerState: SnippetManagerState? {
        didSet { if managerState == nil { searchHeaders = nil } }
    }
    /// Frontmatter headers kept only while `Snippet Manager` is searching, so typing does not rescan the folder.
    @ObservationIgnored private var searchHeaders: [SnippetHeaderMetadata]?
    public var newSnippetPromptState: NewSnippetPromptState?
    public var insertPromptState: InsertSnippetPromptState?
    public var insertVariableWizardState: InsertSnippetVariableWizardState?
    public var lastErrorMessage: String?
    @ObservationIgnored public let store: SnippetLibraryStore

    public init(store: SnippetLibraryStore) {
        self.store = store
        refreshCache()
    }

    /// Reloads the `(name, description)` snippet cache from `~/.SwiftEdit/snippets` and refreshes active manager results and preview if open (`REQ-003`, `REQ-005`).
    public func refreshCache() {
        cachedSnippets = store.loadCache()
        cacheRefreshCount += 1
        searchHeaders = nil
        if var activeManager = managerState {
            activeManager.results = search(activeManager.searchQuery)
            reconcileSelectionAndPreview(on: &activeManager)
            managerState = activeManager
        }
    }

    /// Filters the snippet list by `query`; a blank query returns the `(name, description)` cache.
    public func search(_ query: String) -> [SnippetCacheEntry] {
        guard !SnippetLibraryStore.isBlankQuery(query) else { return cachedSnippets }
        let headers = searchHeaders ?? store.loadHeaders()
        searchHeaders = headers
        return store.filterHeaders(headers, query: query)
    }

    /// Reconciles `selectedSnippetName` against `state.results` and loads its `SnippetDocument` preview on demand (`REQ-005`).
    public func reconcileSelectionAndPreview(on state: inout SnippetManagerState, reusingPreview: Bool = false) {
        let validNames = Set(state.results.map(\.name))
        let resolvedName: String?
        if let current = state.selectedSnippetName, validNames.contains(current) {
            resolvedName = current
        } else {
            resolvedName = state.results.first?.name
        }
        if reusingPreview, state.selectedPreview != nil, state.selectedPreview?.name == resolvedName { return }
        _ = loadPreview(named: resolvedName, into: &state)
    }

    /// Loads `name`'s confined `SnippetDocument` on demand into `state` without refreshing `cachedSnippets` (`REQ-003`, `REQ-005`, `SEC-003`).
    @discardableResult
    public func loadPreview(named name: String?, into state: inout SnippetManagerState) -> Bool {
        guard let name, !name.isEmpty else {
            state.selectedSnippetName = nil
            state.selectedPreview = nil
            state.selectedFilename = nil
            state.previewErrorMessage = nil
            return false
        }
        do {
            let document = try store.readDocument(named: name)
            let fileURL = try store.resolveSnippetFileURL(named: name)
            state.selectedSnippetName = document.name
            state.selectedPreview = document
            state.selectedFilename = fileURL.lastPathComponent
            state.previewErrorMessage = nil
            return true
        } catch {
            state.selectedSnippetName = name
            state.selectedPreview = nil
            state.selectedFilename = nil
            state.previewErrorMessage = "Cannot preview snippet \"\(name)\": \(error)"
            return false
        }
    }

    /// Closes any active snippet sheet state without mutating documents or disk templates.
    public func dismissAllOverlays() {
        saveWizardState = nil
        managerState = nil
        newSnippetPromptState = nil
        insertPromptState = nil
        insertVariableWizardState = nil
    }
}
