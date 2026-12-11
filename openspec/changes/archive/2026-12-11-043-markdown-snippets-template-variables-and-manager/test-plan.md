# Test Plan: Markdown Snippets, Typed Template Variables, Startup Cache, and Snippet Manager

## 1. Path Coverage Matrix

Every unit under test MUST list at least 1 positive path (P#) and at least 1 negative path (N#) (`[TEST-001]`, `[TEST-002]`).

| Unit (method/class) | Positive paths (good path) | Negative paths (fail path) |
| :--- | :--- | :--- |
| `SnippetTemplateCodec` (Name/Filename & YAML Frontmatter) | P1: Derives `"note della spesa"` from `"note-della-spesa.md"` and `"note-della-spesa.md"` from `"note della spesa"`; parses case-insensitive variable types (`text`, `Date`, `DATETIME`, `Bool`); round-trips `description`, `variables`, and `body` across `LF`/`CRLF`/`CR` | N1: Rejects traversal/dotfile/empty names (`"../x"`, `"a/b"`, `".env"`, `" "`), escapes `\n---\n` YAML delimiter injection in `description`, rejects invalid `varName` identifiers, and handles frontmatter-less or unterminated third-party files fail-closed (`trait: security`) |
| `SnippetTemplateCodec` (Placeholder Detection & Body Rendering) | P2: Auto-detects unique `{{<var-name>}}` tokens in source order; formats `text`, `date` (`YYYY-MM-DD`), `datetime` (`YYYY-MM-DD HH:mm:ss`), and `bool` (`true`/`false`); removes unvalued placeholders when `removeEmptyVariables == true` and keeps `{{<var-name>}}` intact when `false` | N2: Single-pass expansion never recursively expands `{{Other}}` inside user-supplied values (`CWE-1336`); leaves undeclared `{{Unknown}}` and unclosed `{{Broken` tokens intact without mutating `SnippetDocument` (`trait: security`) |
| `SnippetLibraryStore` (Startup Cache, CRUD & Frontmatter Search) | P3: Loads `[SnippetCacheEntry(name:description:)]` (strictly two fields) at startup; atomically saves `.md` templates in `~/.SwiftEdit/snippets`; moves deleted snippets to Trash; searches full-text across `name`, `description`, `variables`, and custom third-party YAML frontmatter properties | N3: Rejects symlinks escaping snippets root with `DomainError.securityScopeViolation` (`SEC-003`); skips NUL-bearing binary `.md` files (`DATA-003`), non-`.md` files, and `> 1 MiB` files fail-closed (`trait: security`) |
| `WorkbenchSnippetController` & `SwiftEditWorkbenchModel+Snippets` | P4: Executes 2-step `Save as Snippet` (with `{{Var}}` auto-detection & collision overwrite confirmation); `Snippet Manager` `Edit Snippet` opens tab and `Cmd+S` refreshes cache; `Delete Snippet` confirms, trashes file, and refreshes cache; `Insert Snippet Here` (right-click & `Cmd+Return`) fills typed variables, inserts rendered body at cursor in 1 Undo step, leaves template file untouched on disk, and skips cache rebuild | N4: Disables/omits `Save as Snippet` and `Insert Snippet Here` on binary read-only and live log-tail tabs; cancelling overwrite, delete, or variable-fill dialog performs zero buffer edits and zero disk writes; `CodeModularityFitnessTests` & zero-SF-Symbol fitness stay green (`trait: security`) |

## 2. Test Automation Strategy & Commands
- Full unit and architectural fitness suite (`[TEST-001]`, `[TEST-006]`): `swift test`
- Targeted snippet TDD suites:
  - `swift test --filter SnippetTemplateCodecTests`
  - `swift test --filter SnippetLibraryStoreTests`
  - `swift test --filter WorkbenchSnippetsTests`
  - `swift test --filter CodeModularityFitnessTests`
- Every `@Test` method enforces linear Arrange-Act-Assert (`GIVEN-WHEN-THEN`) without `if`, `switch`, `for`, `while`, or `do/catch` branching inside test bodies, using `@Test(arguments:)` for parameterized cases (`[TEST-002]`).

## 3. Testability Seams & Test Doubles
- **Real collaborators**: `DocumentSession`, `WorkspaceTabSession`, `YAMLLineTokenizer`, `MarkdownLineIndex`, `SnippetTemplateCodec`, `SnippetLibraryStore`, `WorkbenchSnippetController`, `ElementContextualActionCatalog`, `SwiftEditNSTextView`.
- **Isolation seams (`[AR-007]`, `[TEST-003]`, `[TEST-004]`)**:
  - Ephemeral per-test temporary snippets directory (`FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)`) passed via `snippetsDirectoryURL` to `SnippetLibraryStore` and `SwiftEditWorkbenchModel` so parallel `Swift Testing` runs never touch the host user's real `~/.SwiftEdit/snippets`.
  - `InMemoryFileSystemFake` and custom `ItemTrashing` fake (`FileSystemProviding`) verifying atomic writes, virtual `> 1 MiB` DoS caps, `0x00` binary probes, and system Trash invocations deterministically without wall-clock sleeps.

## 4. AI-Readiness Verification

| Check | Status | Verification Detail |
| :--- | :--- | :--- |
| Unambiguous behavior contracts | Verified | 6 EARS requirements (`REQ-001..REQ-006`) validated via `ears_validate.py` with Given/When/Then scenarios |
| Path coverage completeness | Verified | All 4 TDD units and 6 requirements define paired `P1..P6` positive and `N1..N6` negative/security paths |
| Security traits tagged | Verified | Abuse scenarios (`N1..N6`) explicitly tagged `- **Trait**: security` covering `CWE-22`, `CWE-59`, `CWE-74`, `CWE-400`, `CWE-1336` |
| Constitutional & modularity compliance | Verified | Cites `[AR-001..SDD-003]`, preserves `<= 25` nominal member cap and zero SF Symbols (`AppIcon` only) |
