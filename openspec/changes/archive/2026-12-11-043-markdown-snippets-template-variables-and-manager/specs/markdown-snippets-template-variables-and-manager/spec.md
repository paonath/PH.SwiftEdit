# Spec Delta: markdown-snippets-template-variables-and-manager

## Purpose
Provides reusable Markdown template snippets stored in `~/.SwiftEdit/snippets` with YAML frontmatter `description` and typed `variables` (`text`, `date`, `datetime`, `bool`), a lightweight `(name, description)` startup cache, a two-step `Save as Snippet` wizard, a `Snippet Manager` with full-text frontmatter search, and a contextual `Insert Snippet Here` workflow that renders `{{<var-name>}}` placeholders into the active buffer without mutating the source snippet template.

## ADDED Requirements

### Requirement: REQ-001 Automatic Snippet Name-to-Filename Derivation and YAML Frontmatter Schema
The SnippetTemplateCodec SHALL derive snippet names from .md filenames by replacing hyphens with spaces, derive single-segment kebab-case .md filenames from snippet names, and parse or serialize line-1 YAML frontmatter containing description and case-insensitive variables typed as text, date, datetime, or bool [AR-001][BC-001][SEC-012].

#### Scenario: P1 Filename-to-Name Derivation and Typed Frontmatter Round-Trip
- **Path**: P1
- **Trait**: positive
- **GIVEN** a snippet file named `note-della-spesa.md` whose frontmatter declares `description: Spese mensili` and `variables` entries `- DateOfBirth: Date`, `- Name: text`, `- CreatedAt: DATETIME`, and `- Approved: Bool` above a Markdown body
- **WHEN** `SnippetTemplateCodec` derives the display name, parses the document, and re-serializes the frontmatter from `name` `"note della spesa"`
- **THEN** the derived name equals `"note della spesa"`, the derived filename equals `"note-della-spesa.md"`, the four variables parse in order as `.date`, `.text`, `.datetime`, and `.bool`, and canonical serialization emits lowercase types `date`, `text`, `datetime`, and `bool` preserving the Markdown body

#### Scenario: N1 Path Traversal Names YAML Delimiter Injection and Invalid Variable Identifiers Rejected
- **Path**: N1
- **Trait**: security
- **GIVEN** candidate snippet names `"../passwd"`, `"sub/note"`, `".hidden"`, and `"   "`, a `description` containing `"line1\n---\ninjected: true"`, an invalid variable identifier `"bad:key"`, and an unsupported variable type `"float"`
- **WHEN** `SnippetTemplateCodec` validates filenames, serializes frontmatter, and parses variables
- **THEN** every path-traversal, dotfile, or blank name fails closed with `DomainError`, the `description` is emitted as a single escaped quoted YAML scalar keeping exactly two `---` delimiters (`CWE-74`), invalid variable identifiers are rejected, and unknown variable types fall back or reject fail-closed without trapping

### Requirement: REQ-002 Single-Pass Template Variable Substitution and Empty-Variable Removal Policy
WHEN rendering a snippet template body containing `{{<var-name>}}` placeholders, the SnippetTemplateCodec SHALL substitute valued variables formatted as free text, `YYYY-MM-DD`, `YYYY-MM-DD HH:mm:ss`, or `true`/`false` in a single pass while stripping unvalued placeholders when `removeEmptyVariables` is enabled or preserving them verbatim when disabled without mutating the source template [BC-003][BC-004][SEC-012].

#### Scenario: P2 Valued Typed Variables Format Correctly and Remove-Empty Policy Controls Unvalued Placeholders
- **Path**: P2
- **Trait**: positive
- **GIVEN** a template body `"Data di Nascita: {{DateOfBirth}};\nNome della Persona {{Name}};\nTimestamp: {{Stamp}};\nAttivo: {{Active}};"` where `DateOfBirth` is valued to `1990-05-14`, `Name` is left empty, `Stamp` is valued to `2026-12-11 14:35:09`, and `Active` is valued to `true`
- **WHEN** `SnippetTemplateCodec.renderBody` runs once with `removeEmptyVariables == true` and once with `removeEmptyVariables == false`
- **THEN** the first result removes `{{Name}}` (`"Nome della Persona ;"`), the second result preserves `"Nome della Persona {{Name}};"` for manual editing, `DateOfBirth`, `Stamp`, and `Active` render as `"1990-05-14"`, `"2026-12-11 14:35:09"`, and `"true"`, and the original `SnippetDocument` body stays unchanged

#### Scenario: N2 Recursive Placeholder Values Unknown Tokens and Unclosed Braces Stay Safe
- **Path**: N2
- **Trait**: security
- **GIVEN** a template `"A={{First}}; B={{Second}}; Unknown={{Undeclared}}; Broken={{Half"` where `First` is given the user input `"{{Second}}"` and `Second` is given `"SECRET"`
- **WHEN** `SnippetTemplateCodec.renderBody` executes single-pass substitution
- **THEN** `{{First}}` becomes literal `"{{Second}}"` without recursively expanding to `"SECRET"` (`CWE-1336`), `{{Second}}` becomes `"SECRET"`, `{{Undeclared}}` and `"{{Half"` remain untouched, and execution completes linearly

### Requirement: REQ-003 Lightweight Startup Cache and Non-Insert Cache Refresh Invariant
WHEN the workbench initializes or executes a snippet save, edit-save, delete, or manager-open operation, the SnippetLibraryStore SHALL scan `~/.SwiftEdit/snippets` and refresh an in-memory cache retaining exclusively each snippet `name` and `description` while skipping cache refresh during contextual snippet insertion [AR-007][DATA-001][DATA-003][SEC-003].

#### Scenario: P3 Startup Populates Name-and-Description-Only Cache and Non-Insert Operations Refresh It
- **Path**: P3
- **Trait**: positive
- **GIVEN** `~/.SwiftEdit/snippets` containing `note-della-spesa.md` (`description: Budget casa`) and a third-party file `verbale-riunione.md` (`description: Template meeting`)
- **WHEN** the workbench starts, then saves a new snippet `todo-giornaliero.md`, and then deletes `verbale-riunione.md`
- **THEN** startup populates `cachedSnippets` with two `SnippetCacheEntry` values storing exclusively `name` and `description` (zero `body` or `variables` fields), saving updates the cache to include `"todo giornaliero"`, and deleting updates the cache to remove `"verbale riunione"`

#### Scenario: N3 Contextual Insertion Preserves Cache Generation and Quarantines Symlinks or Binaries
- **Path**: N3
- **Trait**: security
- **GIVEN** an initialized snippet cache at generation `G`, an external symlink `escape.md` inside `~/.SwiftEdit/snippets` pointing outside the snippets root, a NUL-bearing binary `corrupt.md`, and an oversized `2 MiB` file `huge.md`
- **WHEN** `Insert Snippet Here` inserts a valid cached snippet, and subsequently `SnippetLibraryStore.loadCache()` scans the directory
- **THEN** contextual insertion reads only the selected `.md` file without incrementing cache generation `G`, and `loadCache()` skips `escape.md`, `corrupt.md`, and `huge.md` fail-closed without loading binary or out-of-scope bytes (`SEC-003`, `DATA-003`, `CWE-400`)

### Requirement: REQ-004 Two-Step Save as Snippet Workflow With Placeholder Auto-Detection
WHEN the user invokes Save as Snippet on a writable document, the SwiftEditUI workbench SHALL collect the snippet name with collision confirmation in step one, collect frontmatter description and pre-detected variable types in step two, write the compiled Markdown template atomically to `~/.SwiftEdit/snippets/<kebab-name>.md`, and refresh the snippet cache [UI-005][DATA-004][SEC-003][SEC-012].

#### Scenario: P4 Two-Step Save Writes Frontmatter and Template Body to Snippets Folder and Updates Cache
- **Path**: P4
- **Trait**: positive
- **GIVEN** an open writable document containing `"Cliente: {{ClientName}}\nScadenza: {{DueDate}}"`
- **WHEN** the user triggers `Save as Snippet…`, enters name `"scheda cliente"` in step one, sets `description` to `"Anagrafica cliente"` and changes `DueDate` type from pre-detected `text` to `date` in step two, and confirms save
- **THEN** `~/.SwiftEdit/snippets/scheda-cliente.md` is written atomically with YAML frontmatter (`description: Anagrafica cliente` and `variables` `- ClientName: text`, `- DueDate: date`) above the body, and `cachedSnippets` refreshes immediately with `SnippetCacheEntry(name: "scheda cliente", description: "Anagrafica cliente")`

#### Scenario: N4 Binary Tabs Log-Tail Tabs Invalid Slugs and Declined Overwrites Write Zero Files
- **Path**: N4
- **Trait**: security
- **GIVEN** a binary read-only tab, a live log-tail tab, and an existing `~/.SwiftEdit/snippets/scheda-cliente.md` where the user enters `"../escape"` or declines overwrite confirmation for `"scheda cliente"`
- **WHEN** `Save as Snippet…` availability or step-one submission is evaluated
- **THEN** `Save as Snippet…` is disabled on binary and log-tail tabs, `"../escape"` is rejected with a validation message, declining overwrite leaves the existing `scheda-cliente.md` byte-identical on disk, and no unintended file is written

### Requirement: REQ-005 Snippet Manager Edit Delete and Full-Text Frontmatter Search
WHEN the user opens the Snippet Manager, the SwiftEditUI workbench SHALL filter snippets across `name`, `description`, and on-demand full-text scans of all YAML frontmatter properties, open the full file in an editor tab on Edit Snippet, or move the file to the system Trash after confirmation on Delete Snippet while refreshing the snippet cache [UI-005][UI-010][DATA-004][SEC-003].

#### Scenario: P5 Full-Text Frontmatter Search Matches Custom Properties Edit Opens Tab and Delete Moves to Trash
- **Path**: P5
- **Trait**: positive
- **GIVEN** `~/.SwiftEdit/snippets/scheda-cliente.md` containing custom frontmatter `author: ErgonTeam` and variable `DateOfBirth: date`, plus `bozza-vecchia.md`
- **WHEN** the user opens `Snippet Manager…`, searches `"ErgonTeam"` or `"DateOfBirth"`, triggers `Edit Snippet` on `"scheda cliente"` (edits its description and presses `Cmd+S`), and triggers `Delete Snippet` with confirmation on `"bozza vecchia"`
- **THEN** full-text frontmatter search returns `"scheda cliente"`, `Edit Snippet` opens `~/.SwiftEdit/snippets/scheda-cliente.md` in an editor tab whose `Cmd+S` save refreshes `cachedSnippets`, and `Delete Snippet` moves `bozza-vecchia.md` to the system Trash and removes `"bozza vecchia"` from `cachedSnippets`

#### Scenario: N5 Cancelled Delete and Escaping Symlink Targets Preserve Files Fail-Closed
- **Path**: N5
- **Trait**: security
- **GIVEN** a valid snippet `scheda-cliente.md` and an untrusted symlink `evil.md` escaping `~/.SwiftEdit/snippets`
- **WHEN** the user cancels the delete confirmation on `"scheda cliente"` or attempts to edit or delete `evil.md`
- **THEN** `scheda-cliente.md` remains intact on disk and in `cachedSnippets`, and the symlink operation aborts fail-closed with `DomainError.securityScopeViolation`

### Requirement: REQ-006 Contextual Insert Snippet Here Action and Typed Variable Fill Dialog
WHEN the user selects Insert Snippet Here from the editor right-click menu or Cmd+Return contextual palette in a writable tab, the SwiftEditUI workbench SHALL read the full snippet file on demand, prompt for variable values with typed controls and a remove-empty-var toggle whenever variables exist, and insert only the rendered body at the cursor as a single undoable edit [BC-003][UI-001][UI-006][UI-009][UI-010].

#### Scenario: P6 Contextual Selection Prompts Typed Controls Inserts Rendered Body at Caret and Preserves Template
- **Path**: P6
- **Trait**: positive
- **GIVEN** a writable editor tab containing `"Intro\n\nFine"` with caret at line 2, and `~/.SwiftEdit/snippets/anagrafica.md` with frontmatter `variables: [- DateOfBirth: Date, - Name: text]` and body `"Data di Nascita: {{DateOfBirth}};\nNome della Persona {{Name}};"`
- **WHEN** the user invokes `Insert Snippet Here` -> `"anagrafica"`, picks `1985-10-20` in the date selector, leaves `Name` empty, checks `remove empty var`, confirms insertion, and then presses `Cmd+Z`
- **THEN** `"Data di Nascita: 1985-10-20;\nNome della Persona ;"` (without YAML frontmatter) is inserted at line 2 in one `BufferRevision`, `~/.SwiftEdit/snippets/anagrafica.md` on disk retains `{{DateOfBirth}}` and `{{Name}}` byte-for-byte, the snippet cache is not rebuilt, and a single `Cmd+Z` restores `"Intro\n\nFine"`

#### Scenario: N6 Cancelled Variable Prompt and Non-Writable Tabs Leave Document and Template Untouched
- **Path**: N6
- **Trait**: security
- **GIVEN** a binary read-only tab, a live log-tail tab, and a writable tab at revision `4` where the user opens the Variable Fill dialog for `"anagrafica"` and clicks Cancel (or presses `Escape`)
- **WHEN** contextual action availability is checked on the non-writable tabs and cancellation occurs on the writable tab
- **THEN** `Insert Snippet Here` is omitted on binary and log-tail tabs, cancelling closes the dialog leaving the writable tab text and revision `4` unchanged, and `~/.SwiftEdit/snippets/anagrafica.md` stays untouched

## MODIFIED Requirements

## REMOVED Requirements

## RENAMED Requirements
