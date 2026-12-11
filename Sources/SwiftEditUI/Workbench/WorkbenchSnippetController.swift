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
}

/// Selected operation mode in the `Snippet Manager` window (`REQ-005`).
public enum SnippetManagerActionMode: String, CaseIterable, Equatable, Sendable {
    case edit = "Edit Snippet"
    case delete = "Delete Snippet"
}

/// Value-type search, selection, and delete-confirmation state for `Snippet Manager` (`REQ-005`).
public struct SnippetManagerState: Equatable, Sendable {
    public var mode: SnippetManagerActionMode
    public var searchQuery: String
    public var results: [SnippetCacheEntry]
    public var pendingDeleteSnippetName: String?

    public init(
        mode: SnippetManagerActionMode = .edit,
        searchQuery: String = "",
        results: [SnippetCacheEntry] = [],
        pendingDeleteSnippetName: String? = nil
    ) {
        self.mode = mode
        self.searchQuery = searchQuery
        self.results = results
        self.pendingDeleteSnippetName = pendingDeleteSnippetName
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
    public var fields: [SnippetVariableInputField]
    public var removeEmptyVariables: Bool

    public init(
        document: SnippetDocument,
        targetSelection: SwiftEditCore.TextRange,
        fields: [SnippetVariableInputField],
        removeEmptyVariables: Bool = false
    ) {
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

/// Contextual right-click menu configuration connecting `SwiftEditNSTextView` to snippet insertion and management (`REQ-006`, `UI-005`).
@MainActor
public struct TextViewSnippetMenuContext {
    public let cachedSnippets: [SnippetCacheEntry]
    public let onInsertSnippet: (String, SwiftEditCore.TextRange?) -> Void
    public let onSaveAsSnippet: () -> Void
    public let onOpenSnippetManager: () -> Void

    public init(
        cachedSnippets: [SnippetCacheEntry],
        onInsertSnippet: @escaping (String, SwiftEditCore.TextRange?) -> Void,
        onSaveAsSnippet: @escaping () -> Void,
        onOpenSnippetManager: @escaping () -> Void
    ) {
        self.cachedSnippets = cachedSnippets
        self.onInsertSnippet = onInsertSnippet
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
    public var managerState: SnippetManagerState?
    public var insertPromptState: InsertSnippetPromptState?
    public var lastErrorMessage: String?
    @ObservationIgnored public let store: SnippetLibraryStore

    public init(store: SnippetLibraryStore) {
        self.store = store
        refreshCache()
    }

    /// Reloads the `(name, description)` snippet cache from `~/.SwiftEdit/snippets` and refreshes active manager results if open (`REQ-003`).
    public func refreshCache() {
        cachedSnippets = store.loadCache()
        cacheRefreshCount += 1
        if var activeManager = managerState {
            activeManager.results = store.searchFrontmatter(query: activeManager.searchQuery, cachedEntries: cachedSnippets)
            managerState = activeManager
        }
    }

    /// Closes any active snippet sheet state without mutating documents or disk templates.
    public func dismissAllOverlays() {
        saveWizardState = nil
        managerState = nil
        insertPromptState = nil
    }
}
