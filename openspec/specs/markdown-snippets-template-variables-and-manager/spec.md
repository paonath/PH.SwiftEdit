# Capability: markdown-snippets-template-variables-and-manager

## Purpose
Upgrades the `Snippet Manager` into a Zed-neutral Master-Detail inspector with keyboard navigation and inline actions, introduces a name-first `New Snippet…` flow that creates `<kebab-name>.md` and opens it directly in the Markdown document editor, and adds a guided `Insert Variable Here…` workflow scoped exclusively to `~/.SwiftEdit/snippets/*.md` buffers that registers typed variables surgically in YAML frontmatter while inserting `{{<var-name>}}` at the cursor in one undoable edit.

## Requirements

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
WHEN the user opens the Snippet Manager, the SwiftEditUI workbench SHALL present a Master-Detail list with on-demand selected-snippet preview, full-text YAML frontmatter search, keyboard navigation, inline Edit opening the file in an editor tab, and inline confirmed Delete moving the file to the system Trash while refreshing the snippet cache [UI-001][UI-005][UI-010][DATA-004][SEC-003].

#### Scenario: P5 Full-Text Frontmatter Search Matches Custom Properties Edit Opens Tab and Delete Moves to Trash
- **Path**: P5
- **Trait**: positive
- **GIVEN** `~/.SwiftEdit/snippets/scheda-cliente.md` containing custom frontmatter `author: ErgonTeam`, variable `DateOfBirth: date`, and body `"Cliente: {{DateOfBirth}}"`, plus `bozza-vecchia.md`
- **WHEN** the user opens `Snippet Manager…`, navigates or filters with `"ErgonTeam"` or `"DateOfBirth"`, inspects the right-hand preview pane (`scheda-cliente.md` badge, `{{DateOfBirth}} : date` pill, and body preview), triggers inline `Edit` on `"scheda cliente"` (edits its description and presses `Cmd+S`), and triggers inline `Delete` with confirmation on `"bozza vecchia"`
- **THEN** full-text frontmatter search returns `"scheda cliente"` while `SnippetCacheEntry` retains exclusively `name` and `description`, the right-hand preview displays `scheda-cliente.md` metadata and body on demand, `Edit` opens `~/.SwiftEdit/snippets/scheda-cliente.md` in an editor tab whose `Cmd+S` refreshes `cachedSnippets`, and `Delete` moves `bozza-vecchia.md` to the system Trash and removes `"bozza vecchia"` from `cachedSnippets`

#### Scenario: N5 Cancelled Delete and Escaping Symlink Targets Preserve Files Fail-Closed
- **Path**: N5
- **Trait**: security
- **GIVEN** a valid snippet `scheda-cliente.md` and an untrusted symlink `evil.md` escaping `~/.SwiftEdit/snippets`
- **WHEN** the user cancels the delete confirmation on `"scheda cliente"` or attempts to preview, edit, or delete `evil.md`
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

### Requirement: REQ-007 Name-First New Snippet Creation and Direct Document Editor Handoff
WHEN the user invokes New Snippet and submits a validated non-colliding snippet name, the SwiftEditUI workbench SHALL write a canonical YAML-frontmatter Markdown template to `~/.SwiftEdit/snippets/<kebab-name>.md`, refresh the snippet cache, and open the created file in an active document editor tab [BC-001][UI-005][DATA-004][SEC-003].

#### Scenario: P7 Name Prompt Writes Canonical Frontmatter Scaffold Refreshes Cache and Opens Editor Tab
- **Path**: P7
- **Trait**: positive
- **GIVEN** an initialized workbench whose `~/.SwiftEdit/snippets` folder does not yet contain `template-sql.md`
- **WHEN** the user clicks `New Snippet…` inside `Snippet Manager` (or the menu bar), enters name `"template sql"`, previews `~/.SwiftEdit/snippets/template-sql.md`, confirms creation, types SQL Markdown body text in the opened editor tab, and presses `Cmd+S`
- **THEN** `~/.SwiftEdit/snippets/template-sql.md` is created atomically with line-1 YAML frontmatter (`description: ""` and `variables: []`), `cachedSnippets` refreshes immediately with `SnippetCacheEntry(name: "template sql", description: "")`, all snippet modal sheets close, `template-sql.md` opens as the active writable Markdown editor tab, and pressing `Cmd+S` saves edits and refreshes `cachedSnippets`

#### Scenario: N7 Colliding Invalid or Symlinked New Snippet Requests Block Overwrite Fail-Closed
- **Path**: N7
- **Trait**: security
- **GIVEN** an existing `~/.SwiftEdit/snippets/template-sql.md` containing `"SELECT 1;"`, invalid candidate names `"../escape"`, `".hidden"`, and `"   "`, and a symlinked target file inside `~/.SwiftEdit/snippets`
- **WHEN** the user submits each invalid name or submits `"template sql"` in the `New Snippet…` prompt
- **THEN** invalid traversal, dotfile, and blank names are rejected with a validation message writing zero files, submitting `"template sql"` blocks silent overwrite leaving `"SELECT 1;"` byte-identical while offering to open the existing snippet tab, and any symlink target aborts fail-closed with `DomainError.securityScopeViolation` (`SEC-003`, `DATA-004`)

### Requirement: REQ-008 Guided Insert Variable Here Frontmatter Registration and Caret Placeholder Insertion
WHILE the active writable editor tab resolves to a confined Markdown snippet inside `~/.SwiftEdit/snippets`, WHEN the user invokes Insert Variable Here and submits a valid variable identifier and type, the SwiftEditUI workbench SHALL register the variable in line-1 YAML frontmatter preserving custom keys and insert the double-brace placeholder at the target cursor position in one undoable buffer revision [AR-008][BC-001][BC-003][UI-005][SEC-003][SEC-012].

#### Scenario: P8 Guided Variable Insertion Preserves Custom Frontmatter Registers Type and Inserts Placeholder in One Undo Step
- **Path**: P8
- **Trait**: positive
- **GIVEN** `~/.SwiftEdit/snippets/template-sql.md` open in the active editor tab at revision `R` containing `"---\ndescription: Query SQL\nauthor: Ergon\nvariables: []\n---\nSELECT * FROM "` with the cursor at the end of `"SELECT * FROM "`
- **WHEN** the user invokes `Insert Variable Here…` from the editor right-click menu or `Cmd+Return` contextual palette, enters variable name `"TableName"` with type `text`, confirms insertion, invokes `Insert Variable Here…` again at a second cursor offset reusing `"TableName"` with type `text`, and then presses `Cmd+Z` once
- **THEN** the first confirmation updates frontmatter to `variables:\n  - TableName: text` while preserving `description: Query SQL` and `author: Ergon` byte-for-byte and inserts `"{{TableName}}"` at the cursor in a single `BufferRevision` (`R + 1`), the second confirmation inserts `"{{TableName}}"` without duplicating `- TableName:` in `variables:`, and a single `Cmd+Z` undoes the second combined edit cleanly

#### Scenario: N8 Non-Snippet Tabs Symlink Escapes and Invalid Variable Identifiers Refuse Guided Insertion Fail-Closed
- **Path**: N8
- **Trait**: security
- **GIVEN** an untitled Markdown tab, a saved Markdown file `/tmp/notes.md` outside `~/.SwiftEdit/snippets`, a binary read-only tab, a symlinked `.md` file inside `~/.SwiftEdit/snippets` pointing outside the snippets root, and a valid `~/.SwiftEdit/snippets/template-sql.md` tab where the user enters invalid variable name `"bad: key\n---\npwn"` or cancels the dialog
- **WHEN** `Insert Variable Here…` availability and submission are evaluated across those tabs
- **THEN** `Insert Variable Here…` is omitted and disabled on untitled tabs, files outside `~/.SwiftEdit/snippets`, binary tabs, log-tail tabs, and symlinked targets, `"bad: key\n---\npwn"` is rejected fail-closed (`CWE-74`), and cancelling leaves the buffer text and `BufferRevision` completely unchanged
