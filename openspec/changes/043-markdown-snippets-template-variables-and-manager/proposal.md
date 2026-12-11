# Proposal: Markdown Snippets, Typed Template Variables, Startup Cache, and Snippet Manager

## Why
SwiftEdit supports fast Markdown, YAML, and plain-text authoring with `Cmd+Return` contextual actions and frontmatter editing, yet lacks reusable Markdown template snippets stored on disk. Authors frequently insert recurring document blocks containing structured placeholders (dates, timestamps, flags, free text) and need to share or edit snippet `.md` files directly inside `~/.SwiftEdit/snippets` with third-party tools while keeping instant in-memory lookup at startup and strict template immutability on insertion.

## What Changes
- Introduce pure-`Foundation` snippet domain models and zero-regex YAML frontmatter codec (`SnippetTemplateCodec`) in `SwiftEditCore` (`MarkdownLintAndFormat`):
  - Bi-directional automatic `name <-> filename` derivation (`note-della-spesa.md` <-> `note della spesa`).
  - Line-1 YAML frontmatter schema supporting `description` (scalar string), `variables` (array of single-key mappings `- <varName>: <type>` with case-insensitive `text`, `date` `YYYY-MM-DD`, `datetime` `YYYY-MM-DD HH:mm:ss`, `bool` `true`/`false`), and arbitrary custom frontmatter properties.
  - Single-pass `{{<var-name>}}` template body substitution supporting `removeEmptyVariables` (`true` strips unvalued placeholders; `false` leaves `{{<var-name>}}` intact for manual editing) without ever mutating the snippet `.md` template file on disk.
- Introduce `SnippetLibraryStore` and `SnippetCacheEntry` in `SwiftEditCore` (`WorkspaceAndTabSession`):
  - Persist all snippet `.md` files inside `~/.SwiftEdit/snippets/` (`0700` directory permissions, symlink-confined via `resolvingSymlinksInPath()`, `8 KiB` `0x00` binary quarantine, `1 MiB` size cap).
  - Load all existing snippets at application startup into an in-memory cache (`[SnippetCacheEntry]`) storing **exclusively** `name` and `description`.
  - Refresh the cache on every snippet mutation/management operation (`Save as Snippet`, `Cmd+S` on an open snippet tab, `Delete Snippet`, opening `Snippet Manager`) while explicitly leaving the cache untouched during contextual insertion (`Insert Snippet Here`), reading the full snippet file on demand when editing or inserting.
  - Provide on-demand full-text search across all YAML frontmatter properties (`description`, `variables`, and custom keys/values) for the Snippet Manager.
- Integrate UI flows in `SwiftEditUI` (`WorkbenchSnippetController`, `SwiftEditWorkbenchModel+Snippets`, `SnippetDialogsAndManagerView`, `SwiftEditCommands`, `ElementContextualActionCatalog`, `SwiftEditNSTextView`):
  - **2-step `Save as Snippet…`**: prompts for `name` (with collision overwrite confirmation), then opens frontmatter editor (`description` + `variables`, pre-populating detected `{{<var-name>}}` tokens from the active buffer), and writes `~/.SwiftEdit/snippets/<kebab-name>.md`.
  - **`Snippet Manager…`**: lets the user select `Edit Snippet` (opens full file in an editor tab, refreshing cache on `Cmd+S`) or `Delete Snippet` (confirms and moves file to system Trash via `FileSystemProviding.trashItem`, refreshing cache), with instant `name`/`description` filtering plus full-text search across all frontmatter properties.
  - **Contextual `Insert Snippet Here`**: available at the editor caret/selection via right-click menu and `Cmd+Return` contextual palette; reads full snippet on selection, opens the typed Variable Fill dialog (`DatePicker` for `date` and `datetime`, boolean toggle for `bool`, text field for `text`, per-variable `"Valorizza"` include toggle for typed controls, and `Remove empty variables` checkbox) when `variables` are present, and inserts only the rendered `body` at the cursor as a single undoable edit (`DocumentSession.applyTextEdits`).

## Capabilities
- New Capabilities: `markdown-snippets-template-variables-and-manager`
- Modified Capabilities: None

## Domain Carrier & Decision Ownership (BC-###)
- **BC-001**: `MarkdownLintAndFormat` (`Core`) owns `SnippetTemplateCodec` (frontmatter parsing/serialization and `{{<var-name>}}` single-pass expansion); `WorkspaceAndTabSession` (`Supporting`) owns `SnippetLibraryStore` and `SnippetCacheEntry` (`~/.SwiftEdit/snippets` I/O, startup cache, frontmatter search); `DocumentCore` (`Core`) owns single-Undo insertion into `DocumentSession` (`BC-002`, `BC-003`, `BC-004`).
- **Owned Decisions**: `name <-> filename` derivation, snippet YAML frontmatter validation/serialization, lightweight `(name, description)` cache lifecycle, on-demand full-text frontmatter matching, and single-pass placeholder expansion with `removeEmptyVariables`.
- **Forbidden Responsibilities**: `SnippetCacheEntry` MUST NEVER retain snippet `body` text or `variables` definitions; `Insert Snippet Here` MUST NEVER mutate the `.md` template file on disk, insert the snippet's YAML frontmatter into the target buffer, or trigger a cache rebuild; snippet rendering MUST NEVER evaluate recursive placeholders, shell commands, or network URLs (`BC-011`, `SEC-004`).
- **External Decision References**: `DocumentID` and `BufferRevision` (`AR-008`) identify active editor buffers receiving snippet insertions or tracking open snippet tabs on `Cmd+S`.

## Impact
- **`SwiftEditCore`**:
  - New `Sources/SwiftEditCore/MarkdownLintAndFormat/Snippets/SnippetTemplateCodec.swift`
  - New `Sources/SwiftEditCore/WorkspaceAndTabSession/SnippetLibraryStore.swift`
  - Minor additive `.insertSnippet(name: String)` / `.openSnippetManager` contextual action descriptor support in `ElementContextualActions.swift`
- **`SwiftEditUI`**:
  - New `Sources/SwiftEditUI/Workbench/WorkbenchSnippetController.swift`
  - New `Sources/SwiftEditUI/Workbench/SwiftEditWorkbenchModel+Snippets.swift`
  - New `Sources/SwiftEditUI/Views/SnippetDialogsAndManagerView.swift`
  - Additive wiring in `SwiftEditWorkbenchModel.swift` (`WorkbenchDomainControllers`), `SwiftEditCommands.swift`, `SwiftEditNSTextViewAndUndoRegistry.swift`, `TextKit2EditorView.swift`, and `SwiftEditRootView+LifecycleSheetsAlertsAndKeyMonitor.swift` (all nominal blocks kept `<= 25` members and zero SF Symbols per `UI-001` and `TEST-006`).
- **Brief Reference**: `openspec/briefs/brief-markdown-snippets-template-variables-and-manager.md`.

## Security Impact
- Enforces canonical symlink confinement (`resolvingSymlinksInPath()`) and single-segment filename validation on `~/.SwiftEdit/snippets` (`SEC-003`, `CWE-22`, `CWE-59`), `0700` directory creation, `8 KiB` `0x00` binary quarantine (`DATA-003`), `1 MiB` snippet file cap (`CWE-400`), YAML scalar escaping/identifier validation against frontmatter injection (`CWE-74`, `SEC-012`), single-pass non-recursive `{{<var-name>}}` substitution (`CWE-1336`), 100% offline zero-socket/zero-subprocess execution (`SEC-001`, `SEC-004`), and system Trash deletion instead of unrecoverable `unlink` (`DATA-004`).

## Metadata
- Owner: Paolo Innocenti
- Domain: Swift 6.4+ / macOS 26+ & iOS 26+ (`SwiftEditCore` + `SwiftEditUI`)
- Reviewer: `swift-macos-expert`, `cyber-security-expert`
- Branch: main
- Manual-Steps: none
- Modifies-Specs: none
- Constitutional-Rules: [AR-001, AR-006, AR-007, AR-008, AR-009, AR-010, BC-001, BC-002, BC-003, BC-004, UI-001, UI-005, UI-006, UI-009, UI-010, UI-012, DATA-001, DATA-003, DATA-004, TEST-001, TEST-002, TEST-003, TEST-004, SEC-001, SEC-003, SEC-004, SEC-009, SEC-012, SDD-001, SDD-002, SDD-003]
- Amends-Constitution: none

## Prerequisites
- `016-yaml-native-support-frontmatter-properties-and-perf` (`YAMLLineTokenizer`, `MarkdownLineIndex`)
- `020-integrations-autocomplete-contextual-menu-and-redesign-plan` (`ElementContextualActionCatalog`, `AppIcon` line set)
- `023-embedded-terminal-json-settings-log-highlights-and-onboard-docs` (`JSONPreferencesStore.defaultConfigDirectoryURL()` `~/.SwiftEdit`)
