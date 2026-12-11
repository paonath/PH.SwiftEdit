# Proposal: Master-Detail Snippet Manager Redesign, Name-First New Snippet Workflow, and Guided Variable Insertion

## Why
Change `043` introduced `~/.SwiftEdit/snippets`, YAML frontmatter typed variables (`text`, `date`, `datetime`, `bool`), `Save as Snippet…`, `Snippet Manager…`, and contextual `Insert Snippet Here`. However, authoring and managing snippets directly still exhibits three UX friction points:
1. `Snippet Manager…` uses a cramped `540×400` single-column list with a modal `Edit Snippet / Delete Snippet` segmented mode switch, lacks an on-demand template preview pane (filename, typed variables, raw Markdown body), and lacks keyboard `↑`/`↓` + `Return` navigation and a search clear control.
2. There is no `+ New Snippet…` button to create a brand-new snippet from scratch by prompting for its `name` first (e.g. `"template sql"` -> `~/.SwiftEdit/snippets/template-sql.md`) and opening it directly in the document editor as a standard Markdown file with YAML frontmatter.
3. Authors editing a snippet file inside `~/.SwiftEdit/snippets/*.md` must hand-type YAML `variables:` lists and `{{<var-name>}}` tokens separately instead of using a guided `"Insert Variable Here…"` command that asks for variable name and type, registers it surgically in the frontmatter, and inserts `{{<var-name>}}` at the cursor in one undoable step.

## What Changes
- **Redesign `Snippet Manager…` into a Master-Detail Split Sheet (`MODIFIED REQ-005`)**:
  - Upgrade `SnippetManagerSheetView` to a `minWidth: 740, minHeight: 480` Zed-neutral Master-Detail layout (`PurpleThemePalette`, `AppIcon` line set, zero SF Symbols).
  - Header bar with snippet count badge, primary **`+ New Snippet…`** CTA button (`activeControlFill`), and `Close` (`Escape`).
  - Auto-focused bordered search bar (`editorCanvasBackground` + `hairlineBorder`) with `closeCircle` clear button, `↑`/`↓` arrow key selection movement, `Return` (or row double-click) to open/edit in the editor, and on-demand full-text YAML frontmatter property filtering.
  - Eliminate the global `Edit Snippet / Delete Snippet` segmented mode switch: every master row displays `name`, monospaced `<kebab-name>.md` badge, `description` preview, hover/selected highlight, and inline accessible `Edit` + destructive `Delete` controls.
  - Right-hand inspector pane loads the selected snippet's `SnippetDocument` on demand (keeping `SnippetCacheEntry` strictly `(name, description)` per `REQ-003`) to preview `<kebab-name>.md`, full `description`, typed variable pills (`{{Var}} : type`), scrollable monospaced template `body`, and quick actions (`Edit in Editor`, `Insert into Active Tab` when `canManageOrInsertSnippets`, and `Move to Trash` with confirmation).
- **Add Name-First `+ New Snippet…` Creation & Direct Document Editor Handoff (`ADDED REQ-007`)**:
  - Triggerable from `+ New Snippet…` inside `Snippet Manager` (including its empty-state CTA) and from `SwiftEditCommands` (`New Snippet…`).
  - Prompts first for the snippet `name` (e.g. `"template sql"`) with a live derived filename preview (`~/.SwiftEdit/snippets/template-sql.md`).
  - Validates `name` via `SnippetTemplateCodec.filenameFromName` and protects existing snippets from accidental overwrite on collision (offering `"Open Existing Snippet"` without modifying disk bytes or letting the user pick another name).
  - Writes `~/.SwiftEdit/snippets/<kebab-name>.md` atomically with canonical initial YAML frontmatter (`description: ""` and `variables: []`) and empty Markdown body, refreshes `cachedSnippets`, dismisses snippet modals, and opens `<kebab-name>.md` directly in an active SwiftEdit editor tab for normal Markdown + YAML frontmatter editing (`Cmd+S` auto-refreshing `cachedSnippets`).
- **Add Guided `"Insert Variable Here…"` Scoped Exclusively to `~/.SwiftEdit/snippets/*.md` (`ADDED REQ-008`)**:
  - Introduce pure-`Foundation` `SnippetVariableAuthoringCodec` in `SwiftEditCore` (`Sources/SwiftEditCore/MarkdownLintAndFormat/Snippets/SnippetVariableAuthoringCodec.swift`) performing surgical YAML frontmatter variable registration (preserving `description`, custom frontmatter keys, comments, and `LineEnding`; converting `variables: []`, appending new `- <Name>: <type>` entries, or updating an existing variable's type in place without duplicates; prepending canonical frontmatter only if absent; redirecting any frontmatter-interior caret safely to the start of the Markdown body) combined with `{{<Name>}}` placeholder insertion.
  - Expose `"Insert Variable Here…"` via editor right-click `NSMenu`, `Cmd+Return` contextual action palette (`ElementContextualActionCatalog`), and `SwiftEditCommands` **exclusively** when the active writable tab is a confined non-symlink `.md` file inside `~/.SwiftEdit/snippets` (`canInsertSnippetTemplateVariable`).
  - Present `InsertSnippetVariableSheetView` prompting for variable `name` and `type` (`text`, `date`, `datetime`, `bool`) with one-click reuse chips for variables already declared in the current snippet's frontmatter, applying both the frontmatter registration and `{{<Name>}}` insertion at the cursor in a single undoable `DocumentSession` `BufferRevision`.

## Capabilities
- New Capabilities: None
- Modified Capabilities: `markdown-snippets-template-variables-and-manager`

## Domain Carrier & Decision Ownership (BC-###)
- **BC-001**: `MarkdownLintAndFormat` (`Core`) owns `SnippetVariableAuthoringCodec` alongside `SnippetTemplateCodec` (surgical YAML frontmatter variable registration and `{{<var-name>}}` authoring planner); `WorkspaceAndTabSession` (`Supporting`) owns `SnippetLibraryStore` (`~/.SwiftEdit/snippets` confinement, scaffold creation, cache refresh, on-demand `readDocument`); `DocumentCore` (`Core`) owns single-Undo `BufferRevision` application (`BC-002`, `BC-003`, `BC-004`).
- **Owned Decisions**: Master-Detail snippet selection/preview loading, name-first `<kebab-name>.md` scaffold creation with anti-overwrite collision guard, `~/.SwiftEdit/snippets/*.md` eligibility gate (`canInsertSnippetTemplateVariable`), surgical preservation of custom YAML frontmatter properties during variable registration, and single-Undo combined frontmatter + body `{{<var-name>}}` insertion.
- **Forbidden Responsibilities**: `Insert Variable Here…` MUST NEVER appear or mutate buffers outside `~/.SwiftEdit/snippets/*.md`, untitled tabs, binary tabs, or live log-tail tabs (`BC-011`); guided variable registration MUST NEVER wipe custom YAML frontmatter keys or insert raw `{{<var-name>}}` tokens inside YAML frontmatter lines; `SnippetCacheEntry` MUST NEVER retain `body` or `variables` (`REQ-003`).
- **External Decision References**: `DocumentID` and `BufferRevision` (`AR-008`) identify active editor sessions receiving guided variable edits and open snippet file tabs.

## Impact
- **`SwiftEditCore`**:
  - New `Sources/SwiftEditCore/MarkdownLintAndFormat/Snippets/SnippetVariableAuthoringCodec.swift`
  - Additive `.insertSnippetVariable` / `.newSnippet` support in `Sources/SwiftEditCore/MarkdownLintAndFormat/ElementContextualActions.swift`
- **`SwiftEditUI`**:
  - Update `Sources/SwiftEditUI/Workbench/WorkbenchSnippetController.swift` (`SnippetManagerState` selection + on-demand preview document, `NewSnippetPromptState`, `InsertSnippetVariableWizardState`)
  - Update `Sources/SwiftEditUI/Workbench/SwiftEditWorkbenchModel+Snippets.swift` (or split helper extension file if needed to stay `<= 25` members and `<= 400` block lines)
  - Split/update `Sources/SwiftEditUI/Views/SnippetDialogsAndManagerView.swift` and new `Sources/SwiftEditUI/Views/SnippetManagerAndVariableWizardViews.swift` (keeping every file `<= 800` lines and every nominal block `<= 25` members with zero SF Symbols per `UI-001`, `TEST-006`)
  - Additive menu/sheet wiring in `SwiftEditCommands.swift`, `SwiftEditNSTextViewAndUndoRegistry.swift`, `SwiftEditWorkbenchModel+ContextualMenuAndShortcuts.swift`, `SwiftEditWorkbenchModel+CheatSheetAndHeaderCommands.swift`, and `SwiftEditRootView+LifecycleSheetsAlertsAndKeyMonitor.swift`
- **Brief Reference**: `openspec/briefs/brief-snippet-manager-redesign-new-snippet-and-guided-variables.md`

## Security Impact
- Preserves canonical symlink confinement (`resolvingSymlinksInPath()`) and single-segment filename validation (`SnippetTemplateCodec.filenameFromName`) across `New Snippet…`, Master-Detail preview loading, and `Insert Variable Here…` scope gating (`SEC-003`, `CWE-22`, `CWE-59`).
- Blocks silent file clobbering in `New Snippet…` when `<kebab-name>.md` already exists (`DATA-004`).
- Validates variable identifiers against `^[A-Za-z_][A-Za-z0-9_-]{0,63}$`, enforces the `<= 128` variables ceiling (`CWE-400`), prevents YAML delimiter/key injection (`CWE-74`, `SEC-012`), redirects frontmatter-interior cursor positions to the Markdown body start so `{...}` cannot corrupt YAML headers, and runs 100% offline with zero sockets or subprocesses (`SEC-001`, `SEC-004`).

## Metadata
- Owner: Paolo Innocenti
- Domain: Swift 6.4+ / macOS 26+ & iOS 26+ (`SwiftEditCore` + `SwiftEditUI`)
- Reviewer: `swift-macos-expert`, `cyber-security-expert`
- Branch: main
- Manual-Steps: none
- Modifies-Specs: 043-markdown-snippets-template-variables-and-manager (REQ-005)
- Constitutional-Rules: [AR-001, AR-006, AR-007, AR-008, AR-009, AR-010, BC-001, BC-002, BC-003, BC-004, UI-001, UI-005, UI-006, UI-009, UI-010, UI-012, DATA-001, DATA-003, DATA-004, TEST-001, TEST-002, TEST-003, TEST-004, SEC-001, SEC-003, SEC-004, SEC-009, SEC-012, SDD-001, SDD-002, SDD-003]
- Amends-Constitution: none

## Prerequisites
- `043-markdown-snippets-template-variables-and-manager` (`SnippetTemplateCodec`, `SnippetLibraryStore`, `WorkbenchSnippetController`)
- `016-yaml-native-support-frontmatter-properties-and-perf` (`FrontmatterLocator`, `YAMLLineTokenizer`, `FrontmatterPropertyWriter`)
- `020-integrations-autocomplete-contextual-menu-and-redesign-plan` (`ElementContextualActionCatalog`, `AppIcon` line set)
