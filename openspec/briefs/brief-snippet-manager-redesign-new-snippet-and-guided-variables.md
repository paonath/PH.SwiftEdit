---
slug: "snippet-manager-redesign-new-snippet-and-guided-variables"
date: "2026-12-11"
branch: "main"
mode: "feature"
modifies_specs:
  - "openspec/specs/markdown-snippets-template-variables-and-manager/spec.md"
new_capabilities: []
domain_experts:
  - "swift-macos-expert (openspec/agents/swift-macos-expert.agent.md)"
  - "cyber-security-expert"
constitution_rules:
  - "AR-001"
  - "AR-006"
  - "AR-007"
  - "AR-008"
  - "AR-009"
  - "AR-010"
  - "BC-001"
  - "BC-002"
  - "BC-003"
  - "BC-004"
  - "UI-001"
  - "UI-005"
  - "UI-006"
  - "UI-009"
  - "UI-010"
  - "UI-012"
  - "DATA-001"
  - "DATA-003"
  - "DATA-004"
  - "TEST-001"
  - "TEST-002"
  - "TEST-003"
  - "TEST-004"
  - "SEC-001"
  - "SEC-003"
  - "SEC-004"
  - "SEC-009"
  - "SEC-012"
  - "SDD-001"
  - "SDD-002"
  - "SDD-003"
---

# TDD Specification Brief: Snippet Manager Master-Detail Redesign, Name-First New Snippet & Guided Variable Insertion

## Feature Context & Architectural Baseline

- **Repository**: `PH.SwiftEdit` (Swift 6.4+, `.macOS(.v26)` / `.iOS(.v26)`, SwiftPM `SwiftEditCore` + `SwiftEditUI`, `Swift Testing`).
- **Consolidated Living Spec Modified**: `openspec/specs/markdown-snippets-template-variables-and-manager/spec.md` (`REQ-005` `MODIFIED` preserving security scenario `N5` under Rule G3; `REQ-007` and `REQ-008` `ADDED`).
- **Structural Baseline (`CodeModularityFitnessScanner`)**: `<= 800` lines/file, `<= 400` lines/nominal block, `<= 25` nominal members/block, `0` circular file dependencies, cognitive complexity `<= 15`, zero SF Symbols (`AppIcon` vector line set only).
- **Domain Expert Notes (`swift-macos-expert` & `cyber-security-expert`)**:
  - Keep `SwiftEditCore` pure `Foundation` (zero `AppKit`/`UIKit`/`SwiftUI`). Add surgical YAML frontmatter variable registration + placeholder insertion planner (`SnippetVariableAuthoringCodec`) in `Sources/SwiftEditCore/MarkdownLintAndFormat/Snippets/SnippetVariableAuthoringCodec.swift` so `SnippetTemplateCodec.swift` (`482` lines) stays well below the `800`-line file and `25`-member budgets.
  - Keep `SnippetCacheEntry` strictly `(name, description)` (`REQ-003` invariant). The redesigned Master-Detail `Snippet Manager` reads the highlighted snippet's `SnippetDocument` on demand for the right-hand inspector pane without adding `body` or `variables` to `SnippetCacheEntry`.
  - Split `SnippetDialogsAndManagerView.swift` (`570` lines) into focused view files (`SnippetDialogsAndManagerView.swift` for `SaveAsSnippetSheetView` + `InsertSnippetVariablesSheetView`, and `SnippetManagerAndVariableWizardViews.swift` for the Master-Detail `SnippetManagerSheetView`, `NewSnippetNameSheetView`, and `InsertSnippetVariableSheetView`) so every file and nominal type respects `<= 800` lines, `<= 400` block lines, and `<= 25` members.

## Four-Pillar Breakdown

### Pillar 1 — Public Behaviors & Nominal Scenarios

1. **Master-Detail `Snippet Manager` Visual & Usability Redesign (`MODIFIED REQ-005`)**:
   - Presents a `minWidth: 740, minHeight: 480` Zed-neutral modal sheet styled via `PurpleThemePalette` and `AppIconView` (zero SF Symbols).
   - **Header Bar**: Displays `AppIcon.braces`, `"Snippet Manager"` title, live count pill (`"<filtered>/<total>"` or `"<total>"`), primary **`+ New Snippet…`** button (`AppIcon.filePlus` / `AppIcon.plus`, `activeControlFill`), and `Close` (`Escape`).
   - **Search & Keyboard Ergonomics**: Auto-focused search field (`editorCanvasBackground` + `hairlineBorder`) with clear button (`AppIcon.closeCircle`), full-text search across `name`, `description`, and all YAML frontmatter properties, `↑` / `↓` arrow key selection navigation, and `Return` (or row double-click) to open the selected snippet directly in the editor.
   - **Unified Master List (No Global `Edit/Delete` Mode Switch)**: Removes the modal `Edit Snippet / Delete Snippet` segmented toggle. Every row displays `name`, derived monospaced `<kebab-name>.md` badge, `description` preview, hover/selected state (`accentSoftSurface`), and direct inline accessible `Edit` (`AppIcon.fileText`) and destructive `Delete` (`AppIcon.minusCircle`) action controls.
   - **Right Detail / Inspector Pane**: Loads the selected snippet's `SnippetDocument` on demand from `SnippetLibraryStore.readDocument(named:)`, displaying the `<kebab-name>.md` path pill, full `description`, typed variable pills (`{{VarName}} : type`), scrollable monospaced template `body` preview, and quick actions (`Edit in Editor`, `Insert into Active Tab` when a writable editor tab is active behind the sheet, and `Move to Trash` with confirmation). Empty state offers a centered `+ New Snippet…` call-to-action.

2. **Name-First `+ New Snippet…` Creation & Direct Markdown Editor Handoff (`ADDED REQ-007`)**:
   - Accessible from `+ New Snippet…` in `Snippet Manager` and from `SwiftEditCommands` (`File` / Snippets menu).
   - Prompts first for the snippet `name` (e.g. `"template sql"`) showing a live derived filename preview (`~/.SwiftEdit/snippets/template-sql.md`).
   - Validates `name` via `SnippetTemplateCodec.filenameFromName`. If a snippet with that derived filename (or case-insensitive normalized name) already exists in `~/.SwiftEdit/snippets`, blocks silent overwrite, displays an explicit collision message, and lets the user either click `"Open Existing Snippet"` (opening the existing `.md` file without modifying disk bytes) or enter a different name.
   - For a new valid name, writes `~/.SwiftEdit/snippets/<kebab-name>.md` atomically with canonical initial YAML frontmatter (`description: ""` and `variables: []`) and an empty Markdown body, refreshes `cachedSnippets`, closes the dialog/manager, and opens `<kebab-name>.md` directly in an active SwiftEdit editor tab so the user edits it as a normal Markdown file with YAML frontmatter (`Cmd+S` refreshing `cachedSnippets`).

3. **Guided `"Insert Variable Here…"` Scoped Exclusively to `~/.SwiftEdit/snippets/*.md` (`ADDED REQ-008`)**:
   - **Strict Scope Gate (`canInsertSnippetTemplateVariable`)**: Enabled and visible **exclusively** when the active tab is writable (not binary read-only, not live log-tail, `safetyBanner.canSave == true`) AND its `fileURL` is a confined non-symlink `.md` file inside `~/.SwiftEdit/snippets` (`snippetController.store.containsSnippetURL(fileURL) == true`). Omitted/disabled on untitled tabs and on any file outside `~/.SwiftEdit/snippets`.
   - **Activation Surfaces**:
     - Editor right-click `NSMenu` (`"Insert Variable Here…"` capturing the exact right-click/selection `NSRange`).
     - `Cmd+Return` contextual action palette (`ElementContextualActionCatalog` Snippets group when `canInsertSnippetTemplateVariable == true`).
     - Main menu bar (`SwiftEditCommands` Snippets section).
   - **Guided Variable Dialog**: Prompts for `Variable Name` (`[A-Za-z_][A-Za-z0-9_-]{0,63}`) and `Type` (`text`, `date`, `datetime`, `bool`), while also listing any variables already declared in the current buffer's frontmatter as quick-select chips so reusing an existing placeholder takes one click.
   - **Surgical Frontmatter Update & Single-Undo Caret Insertion**:
     - Preserves all existing YAML frontmatter properties (`description`, custom keys such as `author` or `tags`, comments, and document `LineEnding`), surgically inserting or updating `- <VarName>: <type>` inside top-level `variables:` (converting `variables: []` to a block list, appending new variables, or updating an existing variable's type in place without duplicating entries; prepending a canonical `---\ndescription: ""\nvariables:\n  - <VarName>: <type>\n---\n` block only when the buffer lacks a valid line-1 frontmatter block).
     - Inserts `{{<VarName>}}` at the captured cursor/selection offset (shifted by the frontmatter UTF-16 delta, or placed safely at the start of the Markdown body right after closing `---` if the cursor was positioned inside the YAML frontmatter header).
     - Commits both the frontmatter registration and the `{{<VarName>}}` body placeholder in **one single `DocumentSession` `BufferRevision` / single `Cmd+Z` Undo step**, moving the caret immediately after `{{<VarName>}}`.

### Pillar 2 — Edge Cases, Boundaries & Forbidden Responsibilities
- **Scope Boundary (`BC-001`, `BC-011`)**: `Insert Variable Here…` MUST NOT appear or mutate documents outside `~/.SwiftEdit/snippets/*.md`, untitled buffers, binary read-only tabs, or live log-tail tabs.
- **Custom Frontmatter Preservation (`BC-003`)**: Guided variable registration MUST NOT discard third-party or user-authored custom YAML frontmatter keys (`owner`, `tags`, `category`, comments) in the open snippet buffer.
- **Frontmatter Self-Corruption Guard**: If the user invokes `Insert Variable Here…` while the caret sits inside lines `0..<closingDelimiter` of the YAML frontmatter, `{{<VarName>}}` MUST be inserted at the start of the Markdown body immediately after closing `---` (never raw inside YAML lines).
- **Cache Invariant (`REQ-003`)**: `SnippetCacheEntry` MUST retain exclusively `name` and `description`; inspector preview in `Snippet Manager` loads `SnippetDocument` on demand for the single selected item only.

### Pillar 3 — Testability, Seams & KISS/SOLID Balance
- **Pure-`Foundation` Surgical Engine (`SwiftEditCore`)**:
  - `SnippetVariableAuthoringCodec`: pure static value transformer taking `(rawText: String, targetSelection: TextRange, variable: SnippetVariableDefinition, lineEnding: LineEnding)` and returning a deterministic `SnippetVariableInsertionPlan` (`updatedText` / `[TextEdit]`, `caretAfterInsertion: TextRange`, `parsedVariables: [SnippetVariableDefinition]`). Zero AppKit/SwiftUI coupling, 100% unit-testable in microseconds.
- **Headless `@MainActor` Workbench Verification (`SwiftEditUI`)**:
  - `WorkbenchSnippetController` + `SwiftEditWorkbenchModel+Snippets` expose deterministic value states (`managerState` with `selectedSnippetName` and `selectedPreviewDocument`, `newSnippetPromptState`, `insertVariableWizardState`) testable in parallel via ephemeral `snippetsDirectoryURL` temp directories (`TEST-003`, `TEST-004`).

### Pillar 4 — Security & Abuse Cases (STRIDE)
- **Path Traversal & Symlink Confinement (`SEC-003`, `CWE-22`, `CWE-59`)**:
  - `New Snippet…` rejects traversal/dotfile/control/BiDi names (`../sql`, `sub/sql`, `.hidden`, `""`), checks `SnippetLibraryStore` symlink confinement before creating files, and refuses silent overwrite on existing filenames.
  - `Insert Variable Here…` verifies `SnippetLibraryStore.containsSnippetURL(tab.fileURL)` (rejecting symlinks inside `~/.SwiftEdit/snippets` pointing outside the snippets root).
- **YAML Frontmatter Structure Injection (`SEC-012`, `CWE-74`)**:
  - `SnippetVariableAuthoringCodec` validates `SnippetTemplateCodec.isValidVariableName(name)` (`[A-Za-z_][A-Za-z0-9_-]{0,63}`, max `128` variables `CWE-400`) before mutating frontmatter, rejecting payloads like `"bad: key\n---\npwn"` fail-closed with zero buffer edits.

## Path Coverage Matrix

| Unit / Capability | Positive Paths | Negative / Security Paths |
|---|---|---|
| `SnippetVariableAuthoringCodec` Surgical Frontmatter & Placeholder Planner | `P1` Preserves custom frontmatter keys/comments while converting `variables: []` or appending `- TableName: text` (and deduplicating/updating existing variables in-place), shifts body selection by frontmatter UTF-16 delta, prepends frontmatter if absent, and redirects frontmatter-interior caret safely to body start | `N1` Rejects invalid/injection variable names (`bad:key`, `a\n---`, `""`, `>64` chars) and `> 128` variable cap fail-closed without mutating text (`security`) |
| `SnippetManagerSheetView` Master-Detail Inspector & Inline Actions (`MODIFIED REQ-005`) | `P5` Displays Master-Detail list + on-demand right-pane `SnippetDocument` preview (filename chip, variables, body), supports full-text frontmatter search, `↑`/`↓` selection, inline `Edit` (opens tab, `Cmd+S` refreshes cache), `Insert` into active writable tab, and confirmed `Delete` to Trash | `N5` Cancelled delete and escaping symlink targets preserve files fail-closed with `DomainError.securityScopeViolation` while keeping `SnippetCacheEntry` strictly `(name, description)` (`security`) |
| `New Snippet…` Name-First Creation & Editor Tab Handoff (`ADDED REQ-007`) | `P7` Prompts for `name` (`"template sql"` -> `"template-sql.md"`), writes canonical frontmatter scaffold (`description: ""`, `variables: []`), refreshes `cachedSnippets`, and opens `template-sql.md` directly in the active document editor tab | `N7` Rejects traversal/dotfile/blank names, refuses silent overwrite when `"template sql"` already exists (offering `Open Existing` without mutating disk bytes), and rejects symlinked snippets directories fail-closed (`security`) |
| Guided `Insert Variable Here…` Workflow (`ADDED REQ-008`) | `P8` Visible on `~/.SwiftEdit/snippets/*.md` tabs via right-click `NSMenu`, `Cmd+Return` palette, and menu bar; registers `- <VarName>: <type>` in frontmatter preserving custom keys and inserts `{{<VarName>}}` at cursor in a single undoable `BufferRevision` (`Cmd+Z` restores both frontmatter and body) | `N8` Omitted/rejected on untitled tabs, regular `.md` files outside `~/.SwiftEdit/snippets`, symlinked snippet tabs, binary tabs, and log-tail tabs; invalid variable names or Cancel perform zero `BufferRevision` mutations (`security`) |
