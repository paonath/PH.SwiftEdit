# Design: Master-Detail Snippet Manager Redesign, Name-First New Snippet Workflow, and Guided Variable Insertion

## Context
- **Existing Architecture (`043`)**:
  - `SwiftEditCore` provides `SnippetTemplateCodec` (`482` lines, `<= 25` members) for `name <-> filename` derivation, frontmatter parsing/serialization, and single-pass `{{<var-name>}}` rendering, plus `SnippetLibraryStore` (`285` lines, `<= 25` members) for symlink-confined `~/.SwiftEdit/snippets` persistence, `(name, description)` startup caching (`SnippetCacheEntry`), and on-demand frontmatter search.
  - `SwiftEditUI` provides `WorkbenchSnippetController` (`191` lines, `11` members on controller), `SwiftEditWorkbenchModel+Snippets.swift` (`332` lines, `18` members on the main extension), and `SnippetDialogsAndManagerView.swift` (`570` lines).
- **Structural & Complexity Baseline (`CodeModularityFitnessScanner`)**:
  - Enforced repository fitness gates (`CodeModularityFitnessTests`, `ConstitutionFitnessTests`): `0` circular file dependencies, `<= 800` lines/file, `<= 400` lines/nominal block, `<= 25` members/nominal block, cognitive complexity `<= 15`, and zero SF Symbols (`AppIcon` line set only).
  - Pre-code split decision: adding new authoring methods directly to the existing `extension SwiftEditWorkbenchModel` in `SwiftEditWorkbenchModel+Snippets.swift` (`18` members) or adding 3 modal views to `SnippetDialogsAndManagerView.swift` (`570` lines) would breach the `<= 25`-member or `<= 800`-line budgets. Extracting `SnippetVariableAuthoringCodec.swift`, `SwiftEditWorkbenchModel+SnippetAuthoring.swift`, and `SnippetManagerAndVariableWizardViews.swift` preserves generous headroom across every file and nominal block.

## Goals / Non-Goals
- Goals:
  - Replace the single-column `Edit/Delete` mode-switched `Snippet Manager` with a Master-Detail split inspector (`minWidth: 740, minHeight: 480`) featuring `+ New Snippet…`, auto-focused bordered search with clear button and `↑`/`↓`/`Return` keyboard navigation, inline `Edit` + `Delete` row buttons, and an on-demand right-hand `SnippetDocument` preview pane (`MODIFIED REQ-005`).
  - Provide a name-first `+ New Snippet…` workflow (`"template sql"` -> `~/.SwiftEdit/snippets/template-sql.md`) with anti-overwrite collision handling, canonical YAML frontmatter scaffold creation (`description: ""`, `variables: []`), cache refresh, and immediate opening in the main Markdown document editor (`ADDED REQ-007`).
  - Provide a guided `"Insert Variable Here…"` workflow active **exclusively** on writable `~/.SwiftEdit/snippets/*.md` tabs (right-click `NSMenu`, `Cmd+Return` palette, and menu bar) that asks for variable name + type (or one-click reuse of an already declared variable), surgically updates frontmatter `variables:` while preserving custom frontmatter keys/comments, and inserts `{{<var-name>}}` at the cursor in a single undoable `BufferRevision` (`ADDED REQ-008`).
- Non-Goals:
  - Exposing `Insert Variable Here…` on untitled tabs or files outside `~/.SwiftEdit/snippets/*.md` (explicitly excluded per user domain decision).
  - Retaining template `body` or `variables` inside `SnippetCacheEntry` (startup cache remains strictly `(name, description)` per `REQ-003`).
  - Recursive template evaluation, shell execution, or network template fetching (`SEC-001`, `SEC-004`).

## Architecture Memory & Module Boundaries (AR-###)
- **AR-001**: `SnippetVariableAuthoringCodec` and additive `ElementContextualAction.Kind` cases reside in pure-`Foundation` `SwiftEditCore` (`Sources/SwiftEditCore/MarkdownLintAndFormat/`); `@MainActor @Observable` presentation states, commands, and SwiftUI/AppKit views reside in `SwiftEditUI` (`#if os(macOS)` where AppKit `NSMenu` applies) (`AR-006`, `AR-007`, `AR-008`).
- **AR-018**: `WorkbenchSnippetController` and `SwiftEditWorkbenchModel+SnippetAuthoring` coordinate modal workflow state and delegate surgical text planning to `SnippetVariableAuthoringCodec`, filesystem confinement to `SnippetLibraryStore`, and atomic buffer revisioning to `DocumentSession.applyTextEdits` without duplicating domain validation logic (`AR-009`, `AR-010`).

## Constitutional Alignment & Module Boundaries (AR-### / UI-### / DATA-### / API-###)
- **Single-Reference Lock**: Consulted `openspec/Constitution.md`, `openspec/constitution/01-architecture/index.md`, `openspec/constitution/03-ui-ux/design-system-and-tokens.md` (`UI-001..UI-004`), `openspec/constitution/07-security-privacy/index.md`, and `openspec/constitution/08-sdd-governance/index.md`.

## Decisions
- **Decision 1 — Pure Surgical Frontmatter Variable Mutator (`SnippetVariableAuthoringCodec`)**:
  - *Rationale*: Re-serializing an open snippet buffer through `SnippetTemplateCodec.serialize(...)` would strip custom YAML frontmatter properties (`author`, `tags`, YAML comments) that users add when editing templates as normal Markdown files. `SnippetVariableAuthoringCodec` inspects the line-1 YAML frontmatter via `FrontmatterLocator.prefixIndex` + `YAMLLineTokenizer`:
    1. Validates `SnippetTemplateCodec.isValidVariableName(variable.name)` and `<= 128` total variables.
    2. When a valid line-1 `--- ... ---` frontmatter block exists: locates top-level `variables:`:
       - If `- <Name>: <oldType>` already exists inside `variables:`, updates `<type>` in-place (or leaves unchanged if identical) without creating duplicate sequence entries.
       - If `variables: []` (empty flow sequence) exists, replaces that line with `variables:\n  - <Name>: <type>\n`.
       - If a block `variables:` sequence exists, appends `  - <Name>: <type>\n` immediately after its last sequence item.
       - If no `variables:` key exists in frontmatter, inserts `variables:\n  - <Name>: <type>\n` immediately before the closing `---` delimiter line.
       - Preserves every other frontmatter line, comment, and the document's `LineEnding` verbatim.
    3. When no valid line-1 frontmatter block exists: prepends `---\ndescription: ""\nvariables:\n  - <Name>: <type>\n---\n` (formatted with the buffer's `LineEnding`).
    4. Computes the adjusted body target range: if the user's captured selection started inside the frontmatter (`targetSelection.location < originalBodyStartUTF16`), redirects placeholder insertion to the start of the Markdown body (`newBodyStartUTF16`, length `0`) so `{{<Name>}}` can never corrupt YAML syntax; otherwise shifts `targetSelection.location` by `frontmatterUTF16Delta` and replaces `targetSelection` with `{{<Name>}}`.
    5. Emits a single `SnippetVariableInsertionPlan` (`updatedText: String`, `caretAfterInsertion: TextRange`, `variables: [SnippetVariableDefinition]`) applied as one full-range or composite single-revision `DocumentSession.applyTextEdits` step so one `Cmd+Z` undoes both frontmatter registration and `{{<Name>}}` insertion together.
  - *Alternatives Considered*: Full `SnippetTemplateCodec.serialize` rewrite (rejected: destroys custom YAML keys and comments); two separate `applyTextEdits` calls (rejected: requires two `Cmd+Z` presses and leaves half-mutated state on single undo).

- **Decision 2 — Master-Detail `Snippet Manager` With On-Demand Inspector Loading**:
  - *Rationale*: Removing `SnippetManagerActionMode` (`.edit` / `.delete` toggle) eliminates mode-switching errors and reduces click count. `SnippetManagerState` tracks `selectedSnippetName: String?` and `selectedPreview: SnippetDocument?` (loaded on demand via `store.readDocument(named:)` whenever `selectedSnippetName` changes). Thus `SnippetCacheEntry` stays strictly `2` fields (`name`, `description`) per `REQ-003`, while the selected snippet displays rich metadata (`<kebab>.md`, description, typed variable pills, body preview, and `Edit` / `Insert` / `Move to Trash` actions).

- **Decision 3 — Name-First `New Snippet…` With Non-Destructive Collision Handling**:
  - *Rationale*: Clicking `+ New Snippet…` opens `NewSnippetNameSheetView` (either standalone or transitioning cleanly from `Snippet Manager`). Submitting `"template sql"` derives `template-sql.md`; if `store.snippetExists(named: "template sql")` is `true`, `NewSnippetPromptState.collidingSnippetName` is populated instead of overwriting disk data, presenting an `"Open Existing Snippet"` button alongside `"Cancel"` / name editing. Otherwise `store.saveSnippet(name: trimmed, description: "", variables: [], body: "", allowOverwrite: false)` creates the file, `refreshCache()` runs, modals close, and `openFile(at: savedURL, withinScope: store.snippetsDirectoryURL)` focuses the new Markdown editor tab.

- **Decision 4 — Strict `~/.SwiftEdit/snippets/*.md` Scope Gate for `Insert Variable Here…`**:
  - *Rationale*: `canInsertSnippetTemplateVariable` returns `true` iff `canManageOrInsertSnippets` is `true` AND the active tab's `fileURL` satisfies `snippetController.store.containsSnippetURL(fileURL)` (non-symlink `.md` directly under canonical `~/.SwiftEdit/snippets`). `TextViewSnippetMenuContext`, `ElementContextualActionCatalog.groups`, and `SwiftEditCommands` all consult this single boolean so right-click `NSMenu`, `Cmd+Return` palette, and menu bar stay 100% consistent.

## Risks / Trade-offs
- **Risk**: Nominal member count or file line count creeping past `25` members / `800` lines in `SwiftEditWorkbenchModel+Snippets.swift` or `SnippetDialogsAndManagerView.swift` -> **Mitigation**: Isolate new authoring logic in `SwiftEditWorkbenchModel+SnippetAuthoring.swift` and new/redesigned views in `SnippetManagerAndVariableWizardViews.swift`, verified automatically by `CodeModularityFitnessTests`.
- **Risk**: Cursor offset drift when inserting frontmatter lines above the active cursor -> **Mitigation**: `SnippetVariableAuthoringCodec` computes exact UTF-16 code-unit deltas and clamps frontmatter-interior selections to `newBodyStartUTF16`, verified across LF/CRLF/CR and multi-byte emoji/accented buffers in unit tests.

## Migration Plan
- Fully backward-compatible with all `~/.SwiftEdit/snippets/*.md` files created in `043` or by external tools:
  - Existing calls to `presentSnippetManager()` default to selecting the first matching snippet and loading its preview without requiring an `Edit/Delete` mode parameter (keeping a deprecated/defaulted compatibility overload if referenced by existing tests, or updating internal callers cleanly).
  - Existing two-step `Save as Snippet…` (`REQ-004`) and contextual `Insert Snippet Here` (`REQ-006`) remain intact.

## Security Review
- Reviewer: cyber-security-expert
- Date: 2026-12-11
- Verdict: approved
- Open items: none
