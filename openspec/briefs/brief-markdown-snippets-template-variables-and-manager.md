---
slug: "markdown-snippets-template-variables-and-manager"
date: "2026-12-11"
branch: "main"
mode: "feature"
modifies_specs: []
new_capabilities:
  - "markdown-snippets-template-variables-and-manager"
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
  - "SEC-002"
  - "SEC-003"
  - "SEC-004"
  - "SEC-009"
  - "SEC-012"
  - "SDD-001"
  - "SDD-002"
  - "SDD-003"
---

# TDD Specification Brief: Markdown Snippets, Typed Template Variables, Startup Cache & Snippet Manager

## Feature Context & Architectural Baseline

- **Repository**: `PH.SwiftEdit` (Swift 6.4+, `.macOS(.v26)` / `.iOS(.v26)`, SwiftPM `SwiftEditCore` + `SwiftEditUI`, `Swift Testing`).
- **Snippets Root Directory**: `~/.SwiftEdit/snippets` (`JSONPreferencesStore.defaultConfigDirectoryURL().appendingPathComponent("snippets", isDirectory: true)`), created on demand with `0700` POSIX permissions alongside `~/.SwiftEdit/settings.json`.
- **Structural Baseline (`CodeModularityFitnessScanner`)**: `<= 800` lines/file, `<= 400` lines/nominal block, `<= 25` nominal members/block, `0` circular file dependencies, cognitive complexity `<= 15`, zero SF Symbols (`AppIcon` vector line set only).
- **Domain Expert Notes (`swift-macos-expert` & `cyber-security-expert`)**:
  - Keep `SwiftEditCore` pure `Foundation` (zero `AppKit`/`UIKit`/`SwiftUI`). Put pure value models, `name <-> filename` slugging (`note-della-spesa.md` <-> `note della spesa`), bounded zero-regex YAML frontmatter codec (`description`, `variables: [{ varName: type }]`, raw frontmatter property key/value pairs for full-text search), and `{{<var-name>}}` template expander in `Sources/SwiftEditCore/MarkdownLintAndFormat/Snippets/SnippetTemplateCodec.swift`.
  - Put `SnippetCacheEntry` (**strictly `name` and `description` only**, zero `body` or `variables` retained in cache) and symlink-confined `~/.SwiftEdit/snippets` filesystem storage/search (`SnippetLibraryStore`) in `Sources/SwiftEditCore/WorkspaceAndTabSession/SnippetLibraryStore.swift`, backed by `FileSystemProviding` and `DotfileFolderNavigator`.
  - Keep `SwiftEditWorkbenchModel` member count `<= 25` by attaching `let snippet: WorkbenchSnippetController` to `WorkbenchDomainControllers` (`13 <= 25` members), authoring `WorkbenchSnippetController.swift` + `SwiftEditWorkbenchModel+Snippets.swift`, and rendering all sheets (`SaveAsSnippetSheetView`, `SnippetManagerSheetView`, `InsertSnippetVariablesSheetView`) using `PurpleThemePalette` and `AppIconView` (`AppIcon.braces`, `.saveAs`, `.search`, `.minusCircle`, `.plus`, `.fileText`).

## Four-Pillar Breakdown

### Pillar 1 — Public Behaviors & Nominal Scenarios
1. **Snippet File Format & Automatic Name Derivation**:
   - A snippet is a `.md` Markdown file in `~/.SwiftEdit/snippets/` starting with a line-1 YAML frontmatter block (`--- ... ---`) followed by the Markdown template `body`.
   - Frontmatter schema:
     - `description`: purpose/description scalar string.
     - `variables`: YAML sequence of single-key mappings `- <varName>: <type>`, where `<type>` is parsed case-insensitively (`text`, `date`, `datetime`, `bool`; e.g. `Date` -> `.date`) and serialized canonically in lowercase (`text`, `date`, `datetime`, `bool`):
       - `text`: free text string
       - `date`: formatted `YYYY-MM-DD`
       - `datetime`: formatted `YYYY-MM-DD HH:mm:ss` (24-hour clock)
       - `bool`: `true` or `false`
   - Automatic `name <-> filename` derivation:
     - Filename `note-della-spesa.md` derives `name` = `"note della spesa"` (drops `.md`, converts `-` to single spaces, trims edge whitespace).
     - `name` `"note della spesa"` derives filename `"note-della-spesa.md"` (collapses whitespace runs into `-` and appends `.md`).
2. **Startup Cache & Refresh Lifecycle (`name` + `description` Only)**:
   - On `SwiftEditWorkbenchModel` startup, `SnippetLibraryStore` scans `~/.SwiftEdit/snippets/*.md` and populates an in-memory cache of `[SnippetCacheEntry]`, where each `SnippetCacheEntry` stores **exclusively** `name: String` and `description: String` (sorted case-insensitively by `name`).
   - Every snippet mutation or management operation (`Save as Snippet`, saving an open snippet tab via `Cmd+S`, `Delete Snippet`, or opening `Snippet Manager` to pick up third-party edits on disk) refreshes the cache.
   - Contextual insertion (`Insert Snippet Here`) reads the selected snippet file in full on demand and **does NOT** rebuild the snippet cache.
3. **Two-Step `Save as Snippet…` Flow**:
   - Accessible from `File` / `Markdown` menus (`SwiftEditCommands`) for any writable open document (Markdown, YAML, Plain Text, saved or untitled).
   - **Step 1**: Prompts for snippet `name` (validating non-empty, single-segment slug without path traversal) and checks if `<kebab-name>.md` already exists in `~/.SwiftEdit/snippets/` (requesting explicit overwrite confirmation on collision).
   - **Step 2**: Presents frontmatter editor for `description` and `variables` (`varName` + `type` picker `text | date | datetime | bool`), pre-detecting `{{<var-name>}}` placeholders in the active document body (defaulting detected variables to `text` unless already typed in existing frontmatter) and stripping any source line-1 frontmatter so the saved file receives the compiled snippet frontmatter + clean template body, written atomically to `~/.SwiftEdit/snippets/<kebab-name>.md` followed by a cache refresh.
4. **`Snippet Manager…` (`Edit Snippet` / `Delete Snippet` + Full-Text Frontmatter Search)**:
   - Accessible from `File` / `Markdown` menus and contextual snippet submenu.
   - Lets the user choose mode/action (`Edit Snippet` or `Delete Snippet`), browse snippets by `name` and `description` from the cache, and filter via **full-text search across all YAML frontmatter properties** (matching `name`, `description`, `variables` names/types, and any third-party custom frontmatter keys/values scanned on demand from `~/.SwiftEdit/snippets/`).
   - `Edit Snippet`: reads the full snippet file from `~/.SwiftEdit/snippets/` and opens it in a normal SwiftEdit editor tab; saving that tab (`Cmd+S`) automatically refreshes the snippet cache.
   - `Delete Snippet`: prompts for confirmation, moves the snippet `.md` file to the system Trash via `FileSystemProviding.trashItem`, closes or unlinks as appropriate, and refreshes the snippet cache.
5. **Contextual `Insert Snippet Here` & Typed Variable Fill Dialog**:
   - Exposed when the caret/selection is in a writable editor tab via both editor right-click menu (`Insert Snippet Here` submenu listing cached snippets + `Snippet Manager…`) and `Cmd+Return` contextual palette (`Snippets` group).
   - Selecting a snippet reads the full `.md` file from `~/.SwiftEdit/snippets/`, strips its YAML frontmatter, and inspects its `variables`:
     - If `variables` is empty, inserts the snippet `body` immediately at the active caret/selection as a single undoable `DocumentSession.applyTextEdits` transaction without touching the snippet cache or the template file on disk.
     - If `variables` is non-empty, opens the Variable Fill window before insertion:
       - `text` variable -> free-text field (empty when `""`).
       - `date` variable -> `DatePicker` (`YYYY-MM-DD`) paired with a `"Valorizza"` ("Include value") toggle enabled by default (when unchecked, the variable is treated as empty/unvalued).
       - `datetime` variable -> date-and-time `DatePicker` (`YYYY-MM-DD HH:mm:ss`) paired with a `"Valorizza"` toggle enabled by default.
       - `bool` variable -> boolean toggle (`true` / `false`) paired with a `"Valorizza"` toggle enabled by default.
       - Includes checkbox `Remove empty variables` (`remove empty var`):
         - When **checked**: every unvalued `{{<var-name>}}` placeholder is removed (`""`) from the inserted body text.
         - When **unchecked**: every unvalued `{{<var-name>}}` placeholder remains verbatim (`{{<var-name>}}`) in the inserted body text for manual editing.
       - Confirming inserts only the rendered `body` into the active editor buffer as a single undoable edit; the `.md` template file in `~/.SwiftEdit/snippets/` remains **100% unmodified**.

### Pillar 2 — Edge Cases, Boundaries & Forbidden Responsibilities
- **Template Immutability (`BC-003`)**: `Insert Snippet Here` and variable substitution MUST NEVER write to or mutate `~/.SwiftEdit/snippets/<file>.md`, and MUST NEVER insert the snippet's YAML frontmatter into the target document.
- **Cache Discipline**: `SnippetCacheEntry` MUST strictly contain `public let name: String` and `public let description: String` (zero `body`, zero `variables` array). `Insert Snippet Here` MUST NOT call `refreshCache()`.
- **External / Third-Party Snippet Files**:
  - `.md` files dropped manually into `~/.SwiftEdit/snippets/` without frontmatter or with partial frontmatter (`description` omitted or `variables` omitted) load gracefully (`description == ""`, `variables == []`, entire file treated as `body`).
  - Non-`.md` files, subdirectories, binary NUL-bearing `.md` files (`DATA-003`), or files `> 1 MiB` (`CWE-400` snippet cap) in `~/.SwiftEdit/snippets/` are skipped fail-closed without crashing startup or search.
  - Recursive placeholder values (e.g. user enters `{{Name}}` or `{{Other}}` as the value of `{{Title}}`) MUST perform single-pass replacement so user-supplied values are never re-expanded (`CWE-1336` / infinite expansion guard).
- **Binary & Log-Tail Guard**: `Insert Snippet Here` and `Save as Snippet…` are disabled/hidden on binary read-only tabs and live log-tail tabs.

### Pillar 3 — Testability, Seams & KISS/SOLID Balance
- **KISS-First Pure Value Engines (`SwiftEditCore`)**:
  - `SnippetVariableType` (`text`, `date`, `datetime`, `bool`), `SnippetVariableDefinition`, `SnippetCacheEntry(name:description:)`, `SnippetDocument`, `SnippetVariableValue`.
  - `SnippetTemplateCodec`: pure static codec for `nameFromFilename(_:)`, `filenameFromName(_:)`, `parseHeader(from:filename:)` (fast header-only scan stopping at closing `---`), `parseDocument(from:filename:)`, `serialize(description:variables:body:lineEnding:)`, `detectBodyPlaceholders(in:)`, and single-pass `renderBody(_:definitions:values:removeEmptyVariables:)`.
  - `SnippetLibraryStore`: value/service collaborator accepting `snippetsDirectoryURL: URL`, `fileSystem: any FileSystemProviding`, and `navigator: DotfileFolderNavigator` — zero singletons, 100% parallel-testable in ephemeral temp directories (`TEST-003`, `TEST-004`).
- **Modular UI Integration (`SwiftEditUI`, `<= 25` members per nominal block)**:
  - `WorkbenchSnippetController` (`@MainActor @Observable`) owns `cachedSnippets: [SnippetCacheEntry]`, `saveWizardState`, `managerState`, `variablePromptState`, and `pendingOverwriteConfirmation` / `pendingDeleteTarget`.

### Pillar 4 — Security & Abuse Cases (STRIDE)
- **Path Traversal & Symlink Escape (`SEC-003`, `CWE-22`, `CWE-59`)**:
  - Reject snippet names containing `/`, `\`, `..`, leading `.`, NUL/control characters, or empty/whitespace-only slugs.
  - Resolve `~/.SwiftEdit/snippets` and every snippet file via `resolvingSymlinksInPath().standardizedFileURL` before read, write, or trash; reject any symlink escaping the canonical snippets root with `DomainError.securityScopeViolation`.
- **YAML Frontmatter Injection (`SEC-012`, `CWE-74`)**:
  - Quote/escape `description` and validate `varName` identifiers (`[A-Za-z0-9_-]+`, max 64 chars) when serializing frontmatter so user input containing `\n---\n` or `: ` cannot forge YAML keys or break out into the Markdown body.
- **Template Expansion & DoS Bounds (`SEC-012`, `CWE-400`, `CWE-1336`)**:
  - Single-pass linear UTF-16/scalar scan for `{{<var-name>}}` (zero backtracking regex, zero recursive re-evaluation, max `200` frontmatter lines, max `128` variables, max `1 MiB` snippet file size, `8 KiB` `0x00` binary probe `DATA-003`).

## Path Coverage Matrix

| Unit / Capability | Positive Paths | Negative / Security Paths |
|---|---|---|
| `SnippetTemplateCodec` Slug & Frontmatter Codec | `P1` Derives `"note della spesa"` <-> `"note-della-spesa.md"`, parses case-insensitive types (`text`, `Date`, `datetime`, `BOOL`), round-trips `description` + `variables` + `body`, and extracts raw frontmatter fields | `N1` Rejects traversal/dotfile/empty snippet names (`../x`, `.env`, `""`), escapes `\n---\n` YAML injection in `description`, rejects invalid `varName` tokens, and fails closed on unterminated/overlong frontmatter (`security`) |
| `SnippetTemplateCodec` Placeholder Detection & Single-Pass Rendering | `P2` Detects `{{DateOfBirth}}` and `{{Name}}` in body; formats `date` (`YYYY-MM-DD`), `datetime` (`YYYY-MM-DD HH:mm:ss`), `bool` (`true`/`false`), `text`; deletes unvalued placeholders when `removeEmptyVariables == true` and keeps `{{Var}}` verbatim when `false` | `N2` Single-pass substitution prevents recursive expansion when a variable value contains `{{Other}}`; unknown placeholders not declared in frontmatter or malformed `{{` tokens remain untouched without trapping (`security`) |
| `SnippetLibraryStore` Cache (`name`+`description`) & Full-Text Frontmatter Search | `P3` Startup `loadCache()` returns `[SnippetCacheEntry(name:description:)]` only; CRUD (`save`, `delete` to Trash) refreshes cache; `searchFrontmatter(query:)` matches `name`, `description`, `variables` keys/types, and custom third-party YAML frontmatter properties on demand | `N3` Symlinks escaping `~/.SwiftEdit/snippets`, NUL-bearing binary `.md` files (`DATA-003`), non-`.md` files, and oversized `> 1 MiB` files are rejected/skipped fail-closed (`DomainError.securityScopeViolation` / zero crash) (`security`) |
| `WorkbenchSnippetController` & `SwiftEditWorkbenchModel+Snippets` Flows | `P4` 2-step `Save as Snippet` (with `{{Var}}` auto-detect & collision overwrite confirmation), `Snippet Manager` (`Edit` opens tab & `Cmd+S` refreshes cache; `Delete` moves to Trash & refreshes cache), and `Insert Snippet Here` (right-click & `Cmd+Return`, variable dialog, single-Undo body insertion leaving template file untouched and cache unrefreshed) | `N4` Binary read-only and live log-tail tabs refuse/hide `Save as Snippet` and `Insert Snippet Here`; cancelling variable fill or overwrite/delete confirmation performs zero buffer edits and zero disk mutations (`security`) |
