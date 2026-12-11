# Spec Delta: markdown-snippets-template-variables-and-manager

## Purpose
Upgrades the `Snippet Manager` into a Zed-neutral Master-Detail inspector with keyboard navigation and inline actions, introduces a name-first `New Snippet…` flow that creates `<kebab-name>.md` and opens it directly in the Markdown document editor, and adds a guided `Insert Variable Here…` workflow scoped exclusively to `~/.SwiftEdit/snippets/*.md` buffers that registers typed variables surgically in YAML frontmatter while inserting `{{<var-name>}}` at the cursor in one undoable edit.

## ADDED Requirements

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

## MODIFIED Requirements

### Requirement: REQ-005 Snippet Manager Edit Delete and Full-Text Frontmatter Search
WHEN the user opens the Snippet Manager, the SwiftEditUI workbench SHALL present a Master-Detail list with on-demand selected-snippet preview, full-text YAML frontmatter search, keyboard navigation, inline Edit opening the file in an editor tab, and inline confirmed Delete moving the file to the system Trash while refreshing the snippet cache [UI-001][UI-005][UI-010][DATA-004][SEC-003].
Security-Waiver: Preserves SEC-003 canonical symlink confinement, DATA-004 confirmed Trash deletion, REQ-003 lightweight `(name, description)` cache discipline, and N5 security rejection invariants unchanged while upgrading Snippet Manager from a single-column Edit/Delete mode toggle to a Master-Detail split inspector with inline row actions and `+ New Snippet…` entry point.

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

## REMOVED Requirements

## RENAMED Requirements
