# Design: Markdown Snippets, Typed Template Variables, Startup Cache, and Snippet Manager

## Context
- **Repository & Runtime**: `PH.SwiftEdit` targeting Swift 6.4+ (`-strict-concurrency=complete`) across `.macOS(.v26)` and `.iOS(.v26)` (`[AR-001]`).
- **Structural & Complexity Baseline (`CodeModularityFitnessScanner`)**:
  - `Acyclicity`: `0` circular file dependencies across `Sources/SwiftEditCore` and `Sources/SwiftEditUI` (`[AR-006]`).
  - `Nominal Member Count`: `SwiftEditWorkbenchModel` currently declares `17 <= 25` members and `WorkbenchDomainControllers` declares `12 <= 25` members (`[TEST-006]`). Adding `let snippet: WorkbenchSnippetController` brings `WorkbenchDomainControllers` to `13 <= 25` members while keeping `SwiftEditWorkbenchModel` untouched at `17 <= 25` members via `SwiftEditWorkbenchModel+Snippets.swift`.
  - `Cognitive Complexity`: Every new codec, store, and controller method stays `<= 15` with zero call-graph recursion (`CWE-674`).
- **Bounded Context Classification (`[BC-001]`, `[BC-002]`)**:
  - `MarkdownLintAndFormat` (`Core`): Hosts `SnippetTemplateCodec` (frontmatter parser/serializer reusing `YAMLLineTokenizer` and `MarkdownLineIndex`, filename/name converter, placeholder detector, and single-pass `{{<var-name>}}` template renderer).
  - `WorkspaceAndTabSession` (`Supporting`): Hosts `SnippetLibraryStore` and `SnippetCacheEntry` (`~/.SwiftEdit/snippets` directory lifecycle alongside `JSONPreferencesStore.defaultConfigDirectoryURL()`, startup `(name, description)` cache, atomic file save, Trash deletion, and on-demand full-text frontmatter search).
  - `DocumentCore` (`Core`): Applies rendered snippet body insertions through `DocumentSession.applyTextEdits(_:expectedRevision:)` as a single undoable `BufferRevision` (`[BC-003]`, `[BC-004]`).

## Goals / Non-Goals
- **Goals**:
  - Store Markdown snippet templates in `~/.SwiftEdit/snippets/<kebab-name>.md` compatible with external third-party editors (`[DATA-001]`).
  - Derive snippet `name` automatically from `.md` filenames (`note-della-spesa.md` -> `"note della spesa"`) and vice versa (`REQ-001`).
  - Keep an ultra-lean in-memory startup cache (`[SnippetCacheEntry]`) containing **only** `name` and `description`, refreshed on every snippet operation **except** contextual insertion (`REQ-003`).
  - Support two-step `Save as Snippet…`, `Snippet Manager…` (`Edit Snippet` in tab + `Delete Snippet` to Trash + full-text search across all YAML frontmatter properties), and contextual `Insert Snippet Here` (right-click & `Cmd+Return`) with typed variable prompts (`text`, `date`, `datetime`, `bool`) and `remove empty var` (`REQ-002`, `REQ-004`, `REQ-005`, `REQ-006`).
- **Non-Goals**:
  - Multi-file or nested snippet subdirectories inside `~/.SwiftEdit/snippets` (flat single-segment `.md` files keep `name <-> filename` bijection unambiguous and prevent path traversal).
  - Code execution, shell interpolation, or recursive nested macros inside `{{<var-name>}}` placeholders (`[SEC-004]`).
  - Mutating the `.md` snippet template file on disk when filling variables during `Insert Snippet Here`.

## Architecture Memory & Module Boundaries (AR-###)
- **AR-001**: `SnippetTemplateCodec.swift` and `SnippetLibraryStore.swift` reside in `SwiftEditCore` using pure `Foundation` (zero `AppKit`, `UIKit`, or `SwiftUI` imports); `WorkbenchSnippetController.swift`, `SwiftEditWorkbenchModel+Snippets.swift`, and `SnippetDialogsAndManagerView.swift` reside in `SwiftEditUI` isolated to `@MainActor` under `#if os(macOS)` (`[AR-006]`, `[AR-010]`, `[UI-005]`).
- **AR-018**: `WorkbenchSnippetController` acts strictly as a UI workflow coordinator exchanging immutable `Sendable` value types (`SnippetCacheEntry`, `SnippetDocument`, `SnippetVariableDefinition`, `SnippetSearchMatch`) with `SwiftEditCore` and delegating buffer mutations exclusively to `DocumentSession.applyTextEdits` tagged with `BufferRevision` (`[AR-008]`).

## Constitutional Alignment & Module Boundaries (AR-### / UI-### / DATA-### / API-###)
- **Single-Reference Lock**: Consulted `openspec/Constitution.md` with `01-architecture/dependency-and-layering.md` (`[AR-006]..[AR-010]`), `02-domain/bounded-context-ownership.md` (`[BC-001]..[BC-004]`), `03-ui-ux/component-state-and-forms.md` (`[UI-005]..[UI-008]`), `04-data-persistence/storage-and-migrations.md` (`[DATA-001]..[DATA-004]`), `06-testing-fitness/tdd-and-unit-testing.md` (`[TEST-001]..[TEST-004]`), `07-security-privacy/authn-authz-and-boundaries.md` (`[SEC-001]..[SEC-004]`), and `08-sdd-governance/artifact-traceability.md` (`[SDD-001]..[SDD-004]`).

## Decisions

### Decision 1 — KISS-First Value Codec & Zero-Regex YAML Frontmatter Schema (`SnippetTemplateCodec`)
- **Rationale**: Following KISS-First and Rule of Three (`[AR-009]`), we avoid external YAML libraries or deep GoF parser hierarchies and instead build a deterministic, pure-`Foundation` `SnippetTemplateCodec` on top of existing `MarkdownLineIndex` and `YAMLLineTokenizer`:
  - **Filename <-> Name Bijection**: `nameFromFilename("note-della-spesa.md")` strips `.md` (case-insensitive) and replaces `-` runs with `" "`; `filenameFromName("note della spesa")` trims edge whitespace, rejects traversal/dotfile/control characters (`..`, `/`, `\`, leading `.`), replaces whitespace runs with `-`, and appends `.md`.
  - **Frontmatter Schema**:
    - `description`: top-level scalar string (empty `""` if omitted in external files), serialized via `FrontmatterPropertyWriter.scalar(_:inFlow:false)` so colons, hashes, quotes, and newlines are safely escaped (`CWE-74`).
    - `variables`: top-level sequence of single-entry mappings (`  - DateOfBirth: Date`, `  - Name: text`), where variable names match `^[A-Za-z0-9_-]{1,64}$` and types parse case-insensitively into `SnippetVariableType` (`.text`, `.date`, `.datetime`, `.bool`) and serialize in canonical lowercase.
    - **Raw Frontmatter Index for Full-Text Search**: When `SnippetLibraryStore.searchFrontmatter(query:)` runs in the Snippet Manager, `SnippetTemplateCodec.extractFrontmatterSearchText(from:)` extracts all unquoted key names, scalar/list/mapping values, and variable definitions inside the bounded line-1 `--- ... ---` block (up to `200` lines) without retaining them in the startup cache.

### Decision 2 — Strict Two-Field Cache vs. On-Demand Full Read (`SnippetLibraryStore`)
- **Rationale**: To honor both *"La cache DEVE contenere solo `name` e `description`"* and *"Quando si deve editare o inserire uno snippet si legge interamente il file di snippet"*, `SnippetCacheEntry` is an immutable two-property struct (`public let name: String; public let description: String`).
- **Cache Lifecycle & Refresh Matrix**:
  - **Startup**: `WorkbenchSnippetController` loads `store.loadCache()` once during `SwiftEditWorkbenchModel.init`.
  - **Mutating / Management Operations (Refresh Cache)**:
    1. Completing `Save as Snippet…` -> writes `~/.SwiftEdit/snippets/<slug>.md` atomically -> calls `refreshCache()`.
    2. Saving an open editor tab (`Cmd+S`) whose canonical `fileURL` resides inside `~/.SwiftEdit/snippets/` -> calls `refreshCache()`.
    3. Confirming `Delete Snippet` in `Snippet Manager` -> moves `<slug>.md` to Trash via `FileSystemProviding.trashItem` -> calls `refreshCache()`.
    4. Opening `Snippet Manager…` -> calls `refreshCache()` once on open so files added/edited externally by third-party programs appear immediately.
  - **Contextual Insertion (Zero Cache Refresh)**:
    - `Insert Snippet Here` lists `cachedSnippets` immediately, resolves the target `.md` file in `~/.SwiftEdit/snippets` on selection, reads the full `SnippetDocument`, and **never** calls `refreshCache()`.

The end-to-end interaction across cache startup, `Save as Snippet`, `Snippet Manager`, and `Insert Snippet Here` follows this bounded flow:

```mermaid
flowchart TD
    Startup["Workbench Startup"] --> LoadCache["SnippetLibraryStore.loadCache"]
    LoadCache --> CacheMem["In-Memory Cache: name + description only"]

    SaveCmd["Save as Snippet Step 1: Name & Collision Check"] --> SaveStep2["Step 2: Description & Pre-Detected Variables"]
    SaveStep2 --> WriteDisk["Atomic Write to ~/.SwiftEdit/snippets/slug.md"]
    WriteDisk --> LoadCache

    ManagerOpen["Open Snippet Manager"] --> LoadCache
    ManagerOpen --> SearchFM["Filter Cache or On-Demand Full-Text Frontmatter Scan"]
    SearchFM --> EditTab["Edit Snippet: Full Read into Editor Tab"]
    EditTab --> CmdSSave["Cmd+S Tab Save Inside Snippets Dir"]
    CmdSSave --> LoadCache
    SearchFM --> TrashDel["Delete Snippet: Confirm & Move to Trash"]
    TrashDel --> LoadCache

    InsertCtx["Insert Snippet Here: Right-Click or Cmd+Return"] --> ReadFull["Full Read of Selected Snippet File"]
    ReadFull --> HasVars{"Has Frontmatter Variables?"}
    HasVars -- "No" --> ApplyEdit["Single-Undo Insert Body at Cursor"]
    HasVars -- "Yes" --> VarDialog["Typed Variable Fill Dialog + Remove Empty Var"]
    VarDialog --> RenderBody["Single-Pass Render Body Leaving Disk Template Intact"]
    RenderBody --> ApplyEdit
```

### Decision 3 — Typed Variable Controls & `remove empty var` Semantics (`SwiftEditUI`)
- **Rationale**: In `InsertSnippetVariablesSheetView`:
  - `text` renders a `TextField` (considered empty when `value == ""`).
  - `date` renders a graphical/compact `DatePicker` (`displayedComponents: [.date]`) formatted in POSIX `en_US_POSIX` local calendar as `yyyy-MM-dd`, paired with an `"Include"` (`"Valorizza"`) toggle enabled by default; unchecking marks the variable empty/unvalued.
  - `datetime` renders `DatePicker` (`displayedComponents: [.date, .hourAndMinute]`) plus seconds stepper/field formatted as `yyyy-MM-dd HH:mm:ss`, paired with an `"Include"` (`"Valorizza"`) toggle enabled by default.
  - `bool` renders a `true`/`false` toggle/picker paired with an `"Include"` (`"Valorizza"`) toggle enabled by default.
  - Bottom `Remove empty variables` (`remove empty var`) toggle controls whether unvalued `{{<var-name>}}` tokens are stripped (`""`) or kept verbatim (`{{<var-name>}}`) in the inserted buffer text.
- **UI & Accessibility Compliance (`[UI-001]`, `[UI-009]`, `[UI-010]`)**: All icons use `AppIconView` (`.braces`, `.saveAs`, `.search`, `.plus`, `.minusCircle`, `.fileText` — zero SF Symbols), `PurpleThemePalette` semantic tokens, full VoiceOver labels, and `Escape` dismissal.

### Decision 4 — Contextual Palette & Right-Click Editor Integration
- **Right-Click Menu (`SwiftEditNSTextView`)**: When `isEditable` and `onInsertSnippet != nil`, adds an `"Insert Snippet Here"` `NSMenuItem` with a submenu listing cached snippets (`title: entry.name`, tooltip `entry.description`, or `"No Snippets Saved"` placeholder) plus `"Snippet Manager…"`.
- **`Cmd+Return` Palette (`ElementContextualActionCatalog`)**: Adds a `Snippets` `ElementContextualActionGroup` (`requiresSelection: false`) exposing `"Insert Snippet Here…"` / cached snippet actions (`ElementContextualActionKind.insertSnippet(name: String)`) and `"Save as Snippet…"` / `"Snippet Manager…"` when the active tab is writable.
- **Menu Bar (`SwiftEditCommands`)**: Adds `"Save as Snippet…"` and `"Snippet Manager…"` under the `File` (`saveItemCommands`) / `Markdown` menu without conflicting with existing single-source keyboard shortcuts.

## Risks / Trade-offs
- **External Filename Casing Variations** (e.g. a third-party editor creates `Note-Della-Spesa.md` with uppercase letters) -> `SnippetLibraryStore` resolves `<kebab-name>.md` directly first and falls back to a case-insensitive derived-name match within confined `~/.SwiftEdit/snippets` entries so externally cased `.md` files open and insert reliably while keeping `SnippetCacheEntry` strictly limited to `(name, description)`.
- **Modularity Budget Drift on `SwiftEditWorkbenchModel`** -> All snippet state lives inside `WorkbenchSnippetController` (`<= 20` members) and thin forwarding methods live in `SwiftEditWorkbenchModel+Snippets.swift` (`<= 15` members), verified by `CodeModularityFitnessTests`.

## Migration Plan
- Additive feature requiring zero data migration: `~/.SwiftEdit/snippets` is created lazily with `0700` permissions on first `Save as Snippet` (or treated as empty `[]` if absent at startup), leaving existing `~/.SwiftEdit/settings.json` and `SessionRecovery` untouched.

## Security Review
- Reviewer: cyber-security-expert
- Date: 2026-12-11
- Verdict: approved
- Open items: none
