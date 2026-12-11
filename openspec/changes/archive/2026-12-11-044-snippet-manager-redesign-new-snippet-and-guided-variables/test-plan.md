# Test Plan: Master-Detail Snippet Manager Redesign, Name-First New Snippet Workflow, and Guided Variable Insertion

## 1. Path Coverage Matrix

Every unit under test MUST list at least 1 positive path (P#) and at least 1 negative path (N#).

| Unit (method/class) | Positive paths (good path) | Negative paths (fail path) |
| :--- | :--- | :--- |
| `SnippetVariableAuthoringCodec` (`planVariableInsertion`, `extractDeclaredVariables`) | P1: Preserves custom YAML frontmatter keys/comments and document `LineEnding` (`LF`/`CRLF`/`CR`) while converting `variables: []`, appending `- TableName: text`, or updating an existing variable's type in-place without duplicates; shifts body cursor by UTF-16 frontmatter delta; prepends canonical frontmatter if missing; redirects frontmatter-interior cursor safely to Markdown body start (`REQ-008`) | N1: Rejects empty, overlong (`> 64`), or YAML-injection variable identifiers (`bad:key`, `a\n---\npwn`, `123abc`) and rejects adding a `129th` variable past `maxVariables == 128` fail-closed without mutating text (`REQ-008`, `trait: security`) |
| `WorkbenchSnippetController` & `SnippetManagerSheetView` Master-Detail Inspector (`presentSnippetManager`, `selectSnippetInManager`, `moveSnippetManagerSelection`, `insertSelectedSnippetFromManager`) | P5: Opens Master-Detail manager with `(name, description)` cache intact (`REQ-003`), loads selected `SnippetDocument` preview on demand (`<kebab>.md`, variables, body), supports full-text frontmatter search, `↑`/`↓` keyboard selection, inline `Edit` (opens tab; `Cmd+S` refreshes cache), `Insert` into active writable tab, and confirmed `Delete` moving file to Trash (`REQ-005`) | N5: Cancelling Trash confirmation preserves disk file and cache entry; attempting preview, edit, or delete on a symlink `evil.md` escaping `~/.SwiftEdit/snippets` fails closed with `DomainError.securityScopeViolation` (`REQ-005`, `trait: security`) |
| `SwiftEditWorkbenchModel+SnippetAuthoring` Name-First `New Snippet…` (`presentNewSnippetPrompt`, `commitNewSnippetAndEdit`, `openExistingSnippetFromCollision`) | P7: Prompts for snippet `name` (`"template sql"` -> live preview `"template-sql.md"`), writes canonical frontmatter scaffold (`description: ""`, `variables: []`), refreshes `cachedSnippets`, closes snippet sheets, and opens `template-sql.md` as the active writable Markdown editor tab (`REQ-007`) | N7: Rejects traversal/dotfile/blank names (`../escape`, `.hidden`, `" "`), blocks silent overwrite when `"template sql"` already exists (preserving disk bytes and allowing `Open Existing Snippet`), and fails closed on symlinked snippets target (`REQ-007`, `trait: security`) |
| `SwiftEditWorkbenchModel+SnippetAuthoring` & Menus Guided `Insert Variable Here…` (`canInsertSnippetTemplateVariable`, `presentInsertVariableHere`, `commitInsertVariableHere`) | P8: Exposed in right-click `NSMenu`, `Cmd+Return` contextual palette, and `SwiftEditCommands` on `~/.SwiftEdit/snippets/*.md` tabs; registers `- <VarName>: <type>` in frontmatter preserving custom keys, supports one-click reuse of existing declared variables without duplication, inserts `{{<VarName>}}` at captured cursor in 1 `BufferRevision`, and restores both frontmatter and body on single `Cmd+Z` (`REQ-008`) | N8: Hidden and rejected on untitled tabs, regular `.md` files outside `~/.SwiftEdit/snippets`, symlinked snippet files, binary read-only tabs, and live log-tail tabs; invalid variable names or Cancel perform zero buffer edits and zero revision increments (`REQ-008`, `trait: security`) |

## 2. Test Automation Strategy & Commands
- Unit & workbench integration test runner command: `swift test --filter "Snippet"`
- Modularity, acyclicity & UI token fitness runner command: `swift test --filter "CodeModularityFitnessTests|ConstitutionFitnessTests"`
- Full regression test suite command: `swift test`

## 3. Testability Seams & Test Doubles
- Real collaborators: `SnippetTemplateCodec`, `SnippetVariableAuthoringCodec`, `SnippetLibraryStore`, `DocumentSession`, `ElementContextualActionCatalog`, `SwiftEditWorkbenchModel`, `SwiftEditNSTextView`, and offscreen `NSHostingView` rendering for `SnippetManagerSheetView`, `NewSnippetNameSheetView`, and `InsertSnippetVariableSheetView`.
- Isolation seams: Ephemeral per-test temporary directories (`snippetsDirectoryURL`, `recoveryDirectoryURL`), isolated `UserDefaults` suite names, and `LocalFileSystemAdapter(trasher: WorkbenchTrasherFake)` (`FileSystemProviding` / `ItemTrashing`) — zero mocks of domain value objects (`TEST-003`, `TEST-004`).

## 4. AI-Readiness Verification

| Check | Status | Verification Detail |
| :--- | :--- | :--- |
| Unambiguous behavior contracts | Verified | Canonical EARS requirements (`REQ-005`, `REQ-007`, `REQ-008`) validated via `ears_validate.py` with Given/When/Then scenarios |
| Path coverage completeness | Verified | All 4 units define paired `P#` (`P1`, `P5`, `P7`, `P8`) and `N#` (`N1`, `N5`, `N7`, `N8`) paths |
| Security traits tagged | Verified | Abuse scenarios `N5`, `N7`, and `N8` carry `- **Trait**: security` and Rule G3 `Security-Waiver` is declared on `MODIFIED REQ-005` |
| Structural & modularity fitness | Verified | Planned split files respect `<= 800` lines/file, `<= 400` lines/block, `<= 25` members/block, `0` cycles, and `AppIcon` line set |
