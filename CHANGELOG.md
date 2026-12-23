# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [Unreleased] - 2026-12-23 UTC
Branch: feature/app-release-ed25519-signature | Commit: be43092 | Spec: 051-app-release-ed25519-signature

### Added
- App releases now ship a detached Ed25519 signature (`PH.SwiftEdit-<version>-macOS-arm64.zip.sig`) made with the plugin catalog key; verify it with `plugin-catalog verify-file` and `Plugins/catalog-public-key.txt` (`be43092`).
- `plugin-catalog sign-file` and `verify-file` commands that sign and verify any regular file up to 512 MiB (`be43092`).

### Changed
- `release.yml` builds `plugin-catalog`, signs the release zip and checks the signature against the committed public key before upload. Without the `PLUGIN_CATALOG_SIGNING_KEY` secret, or with a secret that does not match, the release is published unsigned with a warning. Apple `codesign` and notarization are unchanged (`be43092`).

### Security
- The signing key reaches only the signing step as an environment value. `sign-file` refuses symbolic links, directories and oversized files, and prints no key material. A fitness test reports a key in a `run` line, a missing verification or a `pull_request` trigger in `release.yml` (`be43092`).

## [Unreleased] - 2026-12-22 UTC
Branch: main | Commit: afee5bb | Spec: 048-fitness-test-support-and-size-report

### Added
- `Scripts/size-report.sh`: a local Release size report (link map, per-module `__TEXT`, resources, delta against the previous `build/<version>/SwiftEdit.app`) written to `.tmp/output/` (`afee5bb`).
- `Scripts/size-baseline.json` and a local-only size budget test that fails when the executable grows more than 2% over the baseline (`afee5bb`).

### Changed
- Architecture and packaging fitness scanners moved out of the shipped libraries into the test-only `SwiftEditFitness` target; fitness tests now also check that shipped targets contain no fitness types. Constitution 1.10.0: `AR-001` lists `SwiftEditFitness` as test-only (`afee5bb`).
- The executable is 174,864 bytes smaller (8,456,688 → 8,281,824, −2.1%; `__TEXT` −147,456 bytes). The 0.1.11 reference build predates some later commits on `main`, so part of the delta may come from them (`afee5bb`).

## [Unreleased] - 2026-12-14 UTC
Branch: feature/plugin-runtime | Commit: 27cfa5d | Spec: 047-plugin-runtime-protocol-and-isolation

### Added
- A macOS plugin runtime: each plugin runs in its own `SwiftEditPluginHost` helper and speaks a versioned, framed JSON protocol, with on-demand start, idle stop, timeouts, restart back-off and auto-disable after repeated crashes; installing plugins is not available yet (`20cf3ee`).
- The `PH.SwiftEdit.Plugin.Core` library product for writing plugins, and storage access limited to each plugin's data folder (`20cf3ee`).
- `plugin.*` events in the app log and a separate rotating log per plugin under `~/Library/Logs/PH.SwiftEdit/plugins/` (`20cf3ee`).
- A `Debug` menu with a test plugin, present only in Debug builds (`20cf3ee`).

### Changed
- Constitution 1.9.0: local plugin IPC is the only activated API contract, and only the plugin helper may relax library validation (`20cf3ee`).

### Security
- The plugin helper runs in the App Sandbox without network access and reads only `~/.SwiftEdit/plugins/` from the home folder; the app entitlements are unchanged (`20cf3ee`).
- Plugin traffic is bounded: 4 MiB and 64 nesting levels per message, limited pipe queues, at most eight concurrent host requests and a rate-limited plugin log (`20cf3ee`, `028883d`, `75b3946`).

## [Unreleased] - 2026-12-14 UTC
Branch: feature/app-logging | Commit: ec784d5 | Spec: 045-durable-release-pipeline-timing-fitness-and-parity

### Changed
- GitHub test and release workflows run one serial lean pass (`SWIFTEDIT_RELEASE_PIPELINE=1`) with a 10-minute step limit; UI windows, timing budgets and heavy documents now run only in a local `swift test --no-parallel`. `test.yml` builds the app bundle only on push to `main`.

### Added
- A test-tree fitness check that rejects ungated timing or heavy tests and gated `[Security]` tests, and a local-only suite that opens real 3 MiB, 12 MiB, 100,000-line and over-limit files.

## [Unreleased] - 2026-12-14 UTC
Branch: feature/app-logging | Commit: 16316fb | Spec: 046-application-diagnostics-logging

### Added
- Local, rotating diagnostic log files in `~/Library/Logs/PH.SwiftEdit` (`swift-log` 1.18.0 with `CocoaLumberjack` 3.10.0): launch, open, save, session recovery, log tail, and update check events, without file names, paths, or contents.
- **Help → Show Log Files** command.

### Changed
- Constitution 1.8.0: `AR-005` allows the two exact-pinned logging packages in `SwiftEditUI`.

## [Unreleased] - 2026-12-11 UTC
Branch: bugfix/snippet-review-findings | Commit: c8a90e3

### Added
- Documented Markdown Snippets, typed template variables, `New Snippet…`, `Save as Snippet…`, Master-Detail `Snippet Manager…`, `Insert Snippet Here`, and guided `Insert Variable Here…` in `README.md`, `docs/guide/`, synchronized offline `Sources/SwiftEditUI/Resources/Help/`, and `KeyboardShortcutsCheatSheetCatalog` (`HelpDocumentationTests`).

### Changed
- Cached parsed snippet frontmatter headers (`SnippetLibraryStore.loadHeaders`, `filterHeaders`) so `Snippet Manager` search filters in memory instead of rescanning `~/.SwiftEdit/snippets` on every keystroke, and capped `SnippetInspectorPaneView` template body previews at `8,000` characters (`SnippetManagerAndVariableWizardViews.swift`, `c8a90e3`).

### Fixed
- Recognised column-`0` YAML `variables:` sequences in `SnippetTemplateCodec` and `SnippetVariableAuthoringCodec`, preserving existing item indentation and inline `variables:` comments/values instead of overwriting them (`SnippetAdversarialRegressionTests`, `c8a90e3`).
- Trimmed `SnippetLibraryStore` `64 KiB` header scan prefixes at line boundaries (`trimmedToLineBoundary`) so snippets larger than `64 KiB` stay visible when a multibyte scalar straddles the scan window (`c8a90e3`).
- Bound `Insert Snippet Here` and `Insert Variable Here…` dialog submissions to their originating `targetTabID` (`WorkbenchSnippetController` / `SwiftEditWorkbenchModel+Snippets.swift`) so switching tabs while a sheet is open cannot insert into another tab (`c8a90e3`).
- Preserved leading `---` YAML frontmatter blocks in `Save as Snippet…` for non-Markdown files, prevented the `datetime` seconds stepper from advancing the minute (`SnippetDialogsAndManagerView.swift`), proposed unused variable names in `Add Variable`, closed any nested `New Snippet…` prompt when dismissing `Snippet Manager`, and expired `GitHeadBranchReader` cache entries on external checkouts (`WorkbenchDependenciesAndCaches.swift`, `c8a90e3`).

## [Unreleased] - 2026-12-11 UTC
Branch: main | Spec: 044-snippet-manager-redesign-new-snippet-and-guided-variables

### Added
- Added `SnippetVariableAuthoringCodec` and `SnippetVariableInsertionPlan` (`Sources/SwiftEditCore/MarkdownLintAndFormat/Snippets/SnippetVariableAuthoringCodec.swift`) to surgically register or update `- <VarName>: <type>` in line-1 YAML frontmatter while preserving custom YAML keys, comments, and `LF`/`CRLF`/`CR` line endings and inserting `{{<VarName>}}` at the adjusted body cursor (`SnippetVariableAuthoringCodecTests`, `openspec/specs/markdown-snippets-template-variables-and-manager/spec.md`).
- Added name-first `New Snippet…` workflow (`NewSnippetPromptState`, `NewSnippetNameSheetView`, `ElementContextualActionKind.newSnippet`, and `SwiftEditCommands` menu entry) creating `~/.SwiftEdit/snippets/<kebab-name>.md` with canonical `description: ""` / `variables: []` frontmatter, refreshing `cachedSnippets`, and opening the new template directly in an editor tab (`WorkbenchSnippetsTests`).
- Added guided `Insert Variable Here…` workflow (`InsertSnippetVariableWizardState`, `InsertSnippetVariableSheetView`, `ElementContextualActionKind.insertSnippetVariable`, and `TextViewSnippetMenuContext.canInsertVariable`) exposed exclusively on confined `~/.SwiftEdit/snippets/*.md` tabs via right-click `NSMenu`, `Cmd+Return` contextual palette, and menu bar with existing-variable reuse chips and single-`Cmd+Z` undo (`WorkbenchSnippetsTests`).

### Changed
- Redesigned `SnippetManagerSheetView` (`Sources/SwiftEditUI/Views/SnippetManagerAndVariableWizardViews.swift`) and `SnippetManagerState` (`Sources/SwiftEditUI/Workbench/WorkbenchSnippetController.swift`) into a Zed-neutral Master-Detail split inspector (`minWidth: 740, minHeight: 480`) with `+ New Snippet…` CTA, auto-focused bordered search with clear button, `↑`/`↓`/`Return` keyboard navigation, inline `Edit` and `Delete` row actions, and on-demand `SnippetDocument` preview loading while keeping `SnippetCacheEntry` strictly `(name, description)`.

### Security
- Enforced fail-closed `SnippetTemplateCodec.isValidVariableName` validation (`^[A-Za-z_][A-Za-z0-9_-]{0,63}$`, `CWE-74`), `<= 128` variables cap (`CWE-400`), frontmatter-interior caret redirection to the Markdown body start, non-destructive `New Snippet…` collision handling blocking silent overwrites (`DATA-004`), canonical symlink confinement (`resolvingSymlinksInPath()`, `CWE-59`, `SEC-003`) across Master-Detail preview/edit/delete and `Insert Variable Here…` scope gating, and strict omission of `Insert Variable Here…` on untitled, external, symlinked, binary, or log-tail tabs.

## [Unreleased] - 2026-12-11 UTC
Branch: main | Spec: 043-markdown-snippets-template-variables-and-manager

### Added
- Added `SnippetTemplateCodec`, `SnippetVariableType` (`text`, `date`, `datetime`, `bool`), `SnippetVariableDefinition`, and `SnippetDocument` (`Sources/SwiftEditCore/MarkdownLintAndFormat/Snippets/SnippetTemplateCodec.swift`) with bidirectional `name <-> filename` derivation, line-1 YAML frontmatter round-trip, placeholder discovery (`detectBodyPlaceholders(in:)`), and linear single-pass `{{<var-name>}}` rendering with `removeEmptyVariables` policy (`SnippetTemplateCodecTests`, `openspec/specs/markdown-snippets-template-variables-and-manager/spec.md`).
- Added `SnippetLibraryStore` and two-field `SnippetCacheEntry` (`name`, `description`) in `Sources/SwiftEditCore/WorkspaceAndTabSession/SnippetLibraryStore.swift` managing `~/.SwiftEdit/snippets/*.md` startup cache, atomic saves, Trash-backed deletes, and on-demand full-text YAML frontmatter search (`SnippetLibraryStoreTests`).
- Added `WorkbenchSnippetController`, `SwiftEditWorkbenchModel+Snippets`, and `SnippetDialogsAndManagerView` (`Sources/SwiftEditUI/`) integrating two-step `Save as Snippet…` with variable auto-detection and overwrite confirmation, `Snippet Manager…` (`Edit Snippet` in tab with `Cmd+S` cache refresh, `Delete Snippet` to Trash, full-text frontmatter search), and contextual `Insert Snippet Here` (right-click & `Cmd+Return`) with typed controls, `"Valorizza"` toggles, `remove empty var`, and single-Undo insertion without mutating disk templates or rebuilding the cache (`WorkbenchSnippetsTests`).

### Security
- Enforced single-segment filename validation, canonical symlink confinement (`resolvingSymlinksInPath()`), `0700` snippet directory permissions, `8 KiB` `0x00` binary quarantine, `1 MiB` file cap, escaped YAML scalar serialization (`CWE-74`), linear non-recursive `{{<var-name>}}` substitution (`CWE-1336`), system Trash deletion, and fail-closed lockout on binary read-only or live log-tail tabs.

## [0.1.9] - 2026-11-26 UTC
Branch: main | Spec: 042-lean-release-pipeline-functional-tests

### Added
- Added `ReleasePipelineTestGate` and `ReleasePipelineTestGateTests` (`Tests/SwiftEditTests/ReleasePipelineTestGate.swift`) to gate E2E UI window tests and timing stress benchmarks when `SWIFTEDIT_RELEASE_PIPELINE=1` is set, while enforcing that all functional, golden, architecture fitness, and `[Security]` suites remain ungated.

### Changed
- Updated `.github/workflows/release.yml` to run `SWIFTEDIT_RELEASE_PIPELINE=1 swift test --no-parallel`, preserve Release bundle optimizations (`wholemodule`, `-Osize`, `GCC_OPTIMIZATION_LEVEL=s`, `DEAD_CODE_STRIPPING=YES`, `LLVM_LTO=YES_THIN`), and clean `.tmp` artifacts (`if: always()`), while keeping `.github/workflows/test.yml` running the full parallel suite (`openspec/specs/release-pipeline-and-test-gating/spec.md`).
- Bumped application version to `0.1.9` in `version.json` and synchronized `XcodeApp/Info.plist`.

## [Unreleased] - 2026-11-25 UTC
Branch: main | Commit: beb2963

### Added
- Rewrote `README.md`, the six-chapter `docs/guide/` User Guide, and the byte-identical offline `Sources/SwiftEditUI/Resources/Help/` documentation with 11 refreshed application screenshots covering semantic syntax color schemes, HTML & JSON/JSONL support, Quick Open, Find in Folder, Markmap/Mermaid diagrams, contextual Reveal/Dictation, atomic line commands, and log severity filters (`beb2963`).

### Changed
- Decomposed 37 complexity hotspots across 10 `/myspec-quick` passes (`032`–`041` in `openspec/specs/workbench-editor-and-linter-modular-decomposition/spec.md`, `b6ee821`, `beb2963`), lowering `Sources/` symbol complexity Gini from `0.3851` to `0.3613` and max symbol complexity from `28` to `17` while keeping `0` file dependency cycles (`acyclicity = 1.0`).

### Security
- Added fail-closed malformed UTF-16 surrogate and odd-byte-length test coverage (`DocumentCodecAndLoaderTests.n2MalformedUTF16SurrogatesAndOddLengthsFailClosed`, `b6ee821`) and preserved all BiDi, confinement, symlink, bounds, and HTTPS validation controls across all refactored modules.

## [Unreleased] - 2026-11-25 UTC
Branch: main | Spec: 031-contextual-reveal-dictation-and-empty-session-filter

### Added
- Added conditional `Reveal in Folder Navigator` contextual action (`ElementContextualActionKind.revealInFolderNavigator`) to both the `Cmd+Return` contextual palette and `SwiftEditNSTextView` right-click `NSMenu`, expanding the left sidebar, navigating `selectedFolderURL` to the active disk-backed document's canonical containing directory (preserving an ancestor `grantedScopeRootURL`), refreshing entries, and highlighting `selectedSidebarEntryURL`.
- Added writable-document `Start Dictation Here` contextual action (`ElementContextualActionKind.startDictationHere`) with an in-code 24×24 `AppIcon.microphone` vector glyph in `Cmd+Return` and right-click `NSMenu`, focusing the active `SwiftEditNSTextView` and dispatching native macOS `startDictation:` via `MacOSDictationDispatcher` and an injectable `dictationTrigger` seam (`ContextualRevealDictationAndSessionFilterTests`).

### Changed
- Added `SessionRecoveryEligibility` (`SwiftEditCore`) and dual-side recovery filtering in `persistRecoveryState()` and `restoreSessionRecoveryIfPresent()` so empty or whitespace-only untitled tabs (`fileURL == nil`) are excluded from persistence and startup restoration while preserving non-empty untitled and disk-backed/pinned tabs.

### Security
- Enforced canonical symlink resolution (`resolvingSymlinksInPath().standardizedFileURL`) and fail-closed missing/unreadable parent directory guards on `Reveal in Folder Navigator` (`SEC-002`, `SEC-003`), strict writable/non-binary/non-log-tail gating with zero new entitlements on `Start Dictation Here` (`SEC-001`, `SEC-004`, `SEC-012`), and immediate `.recovery` snapshot unlinking plus startup orphan purging for cleared or legacy empty untitled tabs (`DATA-006`, `SEC-011`).

## [Unreleased] - 2026-11-25 UTC
Branch: main | Spec: 030-semantic-syntax-color-schemes-and-html

### Added
- Added four zero-dependency, WCAG-AA-verified (`>= 4.5:1`) Base16/Tinted-Theming-inspired semantic syntax color schemes (`SwiftEdit Default`, `Catppuccin`, `GitHub`, `Tokyo Night`) across Light (`#FFFFFF`) and Black (`#000000`) modes, persisted in `EditorPreferencesStore` (`swiftedit.appearance.syntaxColorScheme`) and selectable live via **Settings → Fonts (Editor) → Syntax Scheme** (`SyntaxColorSchemePalette`, `EditorRenderingAttributes`, `SettingsView`, `SemanticSyntaxColorSchemesAndHTMLTests`).
- Added native `.html`/`.htm` language support (`DocumentLanguage.html`, `"HTML"` status label) and a zero-regex viewport-only `HTMLSyntaxHighlighter` emitting semantic spans for doctypes, comments, tags, attributes, quoted strings, and entities across all five highlighted languages (`HTML`, `Markdown`, `YAML`, `JSON`, `Log`).

### Security
- Enforced fail-closed `SyntaxColorScheme` preference decoding, final-extension-only `.html`/`.htm` classification blocking double-extension smuggling (`page.html.bak` → `.plainText`), binary/degraded `.plainText` lockout (`DATA-003`), and `4096` UTF-16 line caps with zero-regex linear scanning (`SEC-004`, `SEC-012`, `CWE-400`, `CWE-1333`).

## [Unreleased] - 2026-11-25 UTC
Branch: main | Spec: 029-yaml-outline-empty-line-bounds-fix

### Fixed
- Fixed `EXC_BREAKPOINT (SIGTRAP)` (`Index out of bounds`) in `YAMLOutlineEngine.outline(index:)` when opening Document Navigator (`Option+\`) on `.yml`/`.yaml` files containing blank lines across `LF`, `CRLF`, or `CR` endings (`YAMLOutlineNavigatorTests`).

### Security
- Added fail-closed UTF-16 slice-bounds guards in `YAMLLineTokenizer` (`keyEnd(_:from:end:)`, `quotedEnd(_:from:end:)`, and `inspectStructure(line:indent:)`) to prevent out-of-bounds traps (`CWE-125`, `CWE-129`, `YAMLLineTokenizerTests`).

## [Unreleased] - 2026-11-25 UTC
Branch: main | Spec: 028-tab-close-bulk-actions-zoom-preview-diff-and-gap-analysis

### Added
- Added right-click bulk tab context menu actions (*Close Tabs to the Right*, *Close Other Tabs*, *Close All Unpinned Tabs*, *Close All Tabs*), middle-click tab close, `Shift+Cmd+T` *Reopen Closed Tab* (`<= 20` MRU), and tab cycling shortcuts (`Shift+Cmd+]`/`[`, `Ctrl+Tab`/`Ctrl+Shift+Tab`, `Cmd+1..9`) via `WorkbenchBulkCloseAndHistoryController` and `WorkspaceTabSession` (`TabBulkCloseAndHistoryTests`).
- Added mandatory top-right **Copy to Clipboard** buttons (`>= 24 pt` target) on all fenced code blocks, structured line-1 YAML frontmatter cards, and native Zero-WebKit SwiftUI `Canvas` diagram rendering (`DiagramSupport/` + `MarkdownDiagramPreviewView`) for `markmap`/`mindmap` and core `mermaid` (`flowchart`/`graph`, `sequenceDiagram`, `stateDiagram`/`stateDiagram-v2`) with `Diagram / Code` toggle (`PreviewZoomCopyAndNativeDiagramsTests`).
- Added Side-by-Side Diff View `lhsLineNumber`/`rhsLineNumber` gutters, `F7`/`Shift+F7` hunk navigation, and *Only Differences* (`±2` context) filtering (`DiffPaneCoordinator`, `DiffZoomLineNumbersAndHunkNavTests`).
- Added confined external disk file monitoring (`ExternalFileChangeMonitor`, `O_EVTONLY | O_CLOEXEC`) with automatic clean-tab reload, non-destructive *Reload from Disk / Keep Mine / Compare* conflict banner on dirty tabs, and manual `File → Revert to Saved` (`ExternalFileChangeMonitorTests`).
- Added `Cmd+T` Quick Open (`<= 10,000` files) and `Ctrl+Shift+F` literal multi-file Find in Folder (`<= 5,000` matches, `WorkspaceFolderSearchEngine`, `QuickOpenAndFolderSearchView`), plus Whole-Word (`Ww`), `1 of N` active match counter, *In Selection* (`In Sel`), and `Opt+Cmd+E` *Use Selection for Find* (`WorkspaceQuickOpenAndEnhancedSearchTests`).
- Added atomic single-revision line commands (`LineEditCommands`: Move Line Up/Down, Delete Line, Join Lines, Sort Lines Asc/Desc, Trim Trailing Whitespace + `trimTrailingWhitespaceOnSave` setting) and native `.json`/`.jsonl` support (`DocumentLanguage.json`, `JSONSyntaxHighlighter`, `JSONStructureLinter`, `JSONFormatter`, `LineCommandsAndNativeJSONTests`).
- Added non-destructive Log Tail severity pills (`All`, `Info+`, `Warn+`, `Error`) and `<= 256`-char substring filtering (`LogTail`, `LogTailPanelView`), status-bar selection/Markdown word counters, interactive `UTF-8`/`UTF-16` Encoding menu, confined `.git/HEAD` branch badge (`GitHeadBranchReader`), and `docs/analysis/app-gap-analysis.md` with synchronized `docs/guide/` chapters (`LogFiltersStatusBarGitAndGapAnalysisTests`, `HelpDocumentationTests`).

### Changed
- Changed `newUntitledTab()` to start clean (`isDirty: false`) and added `DocumentSession.reconcileDirtyState(against:)` so untouched or baseline-reverted tabs (matching `text` and `LineEnding`) close immediately without confirmation.
- Scaled `MarkdownNativePreviewView` (including diagrams and frontmatter cards), `compareHeader`, and `diffPanel` (`.editor` role, `>= 24 pt` targets) linearly across `50%..300%` editor zoom (`ZoomedChromeMetrics`).

### Security
- Enforced Zero-WebKit / Zero-Subprocess isolation (`SEC-004`) across native `Canvas` diagram rendering (`<= 256` nodes, `<= 512` edges, `maxDepth <= 12`, `<= 64 KiB`, iterative cycle-breaking `CWE-674`) and `.git/HEAD` reading (`<= 256` bytes, scalar allowlisting).
- Enforced canonical symlink confinement (`resolvingSymlinksInPath`, `SEC-003`), zero-regex literal search (`CWE-1333`), iterative JSON depth capping (`maxDepth = 128`, `CWE-674`), immediate `.recovery` snapshot unlinking on bulk close (`SEC-007`, `SEC-011`), and dirty-buffer preservation across external disk conflicts and `Reopen with Encoding` (`DATA-006`).

## [Unreleased] - 2026-11-24 UTC
Branch: main | Spec: 027-tokensave-zero-cycles-complexity-and-coverage-convergence

### Added
- Added `CodeModularityFitnessScanner` method-complexity, dead-private-symbol, and dependency-depth verifiers (`CodeModularityFitnessScanner+GraphAndComplexity.swift`, `CodeModularityFitnessScanner+ComplexityAndDepth.swift`, `CodeModularityFitnessTests`) enforcing `cyclomatic <= 15`, `cognitive <= 25`, `0` unreferenced private functions, `0` call-graph recursion cycles, and max file dependency depth `<= 10`.
- Added `CodeCoverageThresholdEvaluator` in `SwiftEditCore` and `FullCodebaseCoverageAndConvergenceTests` enforcing `>= 85.0%` line coverage across `SwiftEditCore` (`92.24%`), `SwiftEditUI` (`86.77%`), and aggregate `Sources/` (`89.18%`).
- Extracted `DocumentSyntaxHighlighter.swift`, `GFMTableEditEngine.swift`, `MarkdownListGrammar.swift`, `DiffPaneCoordinator.swift`, `InspectionSafetyBannerState.swift`, and `SwiftEditWorkbenchModel+{CheatSheetAndHeaderCommands,WordCompletion}.swift` to eliminate cross-extension chaining and isolate leaf components.

### Changed
- Tightened `CodeModularityBudgets.default.maxNominalMembers` from `45` to `25` and `maxNominalBlockLines` from `600` to `400`, flattening all remaining high-member types (`SwiftEditRootView`, `WorkbenchRenderCaches`, `EmbeddedTerminalRegistry`, `SettingsViewModel`, `JSONPreferencesStore`, `RecentFilesStore`, `EditorPreferences`, `SessionRecoveryStore`, `WorkspaceTabSession`, `DocumentSession`, `LogTailController`) to `<= 24` declared members.
- Eliminated all 8 remaining call-graph recursion cycles (`tokensave_recursion = 0`) across `AppTypography`, `OpenDyslexicBundle`, `LogTailController`, `WorkspaceTabSession`, `MarkdownAllConstructsLinter`, `SwiftEditNSTextView`, `SwiftEditRootView`, and `EmbeddedTerminalRegistry`, and eliminated all unreferenced private symbols (`tokensave_dead_code = 0`) while capping file dependency depth at `10` hops (`tokensave_circular = 0`).
- Decomposed 39 high-complexity functions/methods across `SwiftEditCore` and `SwiftEditUI` below `cyclomatic <= 15` / `cognitive <= 25`, converting `SwiftEditShortcutDispatcher` (`dispatchCommandOnly`, `dispatchCommandShift`), `SwiftEditWorkbenchModel.performCheatSheetCommand`, and `SwiftEditRootView.attachKeyDownMonitor` to table-driven command maps.

### Security
- Added `LogTailDescriptorMetrics` non-recursive descriptor tracking (`CWE-400`, `CWE-674`), enforced strict chord/BiDi scalar validation in `SwiftEditShortcutDispatcher` and `MarkdownLinterInlineSecurityPass` (`CWE-79`, `CWE-22`), and verified zero exposed secrets across uncommitted diffs.

## [Unreleased] - 2026-11-24 UTC
Branch: main | Spec: 026-god-class-flattening-and-acyclicity

### Added
- Added `CodeModularityFitnessScanner.verifyAcyclicFileGraph` in `SwiftEditCore` (`CodeModularityFitnessScanner+Acyclicity.swift`, `CodeModularityFitnessTests`) enforcing zero circular file dependencies via iterative Tarjan SCC detection and zero upward `SwiftEditCore -> SwiftEditUI` references.
- Extracted `MarkdownLineIndex`, `MarkdownSyntaxKind`, and `MarkdownSyntaxSpan` into the acyclic leaf module `Sources/SwiftEditCore/MarkdownLintAndFormat/MarkdownLineIndex.swift`.

### Changed
- Tightened `CodeModularityBudgets.default.maxNominalMembers` from `75` to `45` with attribute-aware member detection (`@ObservationIgnored`, `@available`, `private(set)`, `init`, `deinit`) and flattened `SwiftEditWorkbenchModel` (`<= 40` members), `TextKit2EditorView.Coordinator` (`<= 35` members), and `PurpleThemePalette` (`<= 45` members) via cohesive value/state groups (`WorkbenchAppearanceState`, `WorkbenchWorkspaceFolderState`, `WorkbenchChromeOverlayState`, `WorkbenchRuntimeHooks`, `EditorCoordinator*State`, `Purple*Palette`).
- Eliminated all 4 file-level dependency cycles (`tokensave_circular`: `0` cycles, `acyclicity = 1.0`) by stratifying `SwiftEditWorkbenchModel+*.swift`, moving presentation/catalog/registry models out of leaf views (`WorkbenchPresentationModels.swift`, `KeyboardShortcutsCatalog.swift`, `EmbeddedTerminalRegistry.swift`), relocating `applyWordOccurrences` to `TextKit2ViewportHighlightApplier.swift`, and disambiguating cross-layer method collisions (`clearAllUndoManagers`, `clockNow`, `tableRows`, `enumerateMatches`).
- Eliminated the `checkForUpdates` ↔ `performUpdateCheck` mutual recursion cycle by renaming `GitHubReleaseUpdateChecker.evaluateReleaseUpdate(currentVersion:)`, and removed wrapper self-loop name collisions in `PreferencesProviding.swift`, `DesktopWorkspaceIntegrating.swift`, `SettingsView.swift`, and `SwiftEditWorkbenchModel+ContextualMenuAndShortcuts.swift`.

### Security
- Replaced recursive `NSView`/`CALayer` display invalidation (`markSubviewsAndLayersNeedsDisplay`, `markLayerTreeNeedsDisplay`) and `editableEditorTextView` subtree searches with bounded iterative LIFO worklists guarded by `Set<ObjectIdentifier>` and `maxTraversalVisitedNodes = 4_096` (`CWE-674`, `CWE-400`).
- Unified fail-closed `../` traversal, file/directory symlink confinement (`resolvingSymlinksInPath`), and `4 MiB` byte-cap preflight checks across both `CodeModularityFitnessScanner.scanDirectory` and `verifyAcyclicFileGraph` (`CWE-22`, `CWE-400`).

## [Unreleased] - 2026-11-24 UTC
Branch: main | Spec: 025-workbench-editor-and-linter-modular-decomposition

### Added
- Added `CodeModularityFitnessScanner` in `SwiftEditCore` (`CodeModularityFitnessTests`) enforcing production modularity budgets across `Sources/SwiftEditCore` and `Sources/SwiftEditUI` (`<= 800` lines per `.swift` file, `<= 600` lines per nominal block, `<= 75` declared members per block) with fail-closed canonical symlink confinement (`CWE-22`, `CWE-400`).
- Added five isolated `@MainActor` workbench sub-controllers (`WorkbenchWordCompletionController`, `WorkbenchFindAndNavigationController`, `WorkbenchTerminalSessionController`, `WorkbenchSidebarFileController`, `WorkbenchUpdateController`) under `Sources/SwiftEditUI/Workbench/` with dedicated unit tests (`WorkbenchSubControllersDecompositionTests`).

### Changed
- Decomposed `SwiftEditWorkbenchModel` into `Sources/SwiftEditUI/Workbench/SwiftEditWorkbenchModel.swift` and seven domain-scoped extensions (`+AppearanceAndPreferences`, `+ContextualMenuAndShortcuts`, `+DocumentLifecycleAndSave`, `+FindReplaceAndNavigation`, `+MarkdownLintPreviewAndFrontmatter`, `+TerminalLogAndUpdates`, `+WorkspaceAndSidebar`), preserving 100% public API compatibility.
- Decomposed `SwiftEditRootView` into focused view extensions (`+SidebarAndContextMenus`, `+PanelsCompareAndStatusBar`, `+LifecycleSheetsAlertsAndKeyMonitor`) while preserving `toolbarBar` and `tabBar` static anchors (`SwiftEditRootViewDecompositionTests`).
- Decomposed `TextKit2EditorView.swift` into six single-responsibility files (`TextKit2EditorView`, `SwiftEditNSTextViewAndUndoRegistry`, `EditorRenderingAttributes`, `TextKit2ViewportHighlightApplier`, `TextKit2EditorCoordinator`, `TextKit2EditorCoordinator+GhostCompletionAndCommands`) with isolated viewport highlight passes (`TextKit2EditorDecompositionTests`).
- Refactored `MarkdownAllConstructsLinter.diagnostics` into pure rule-family evaluator passes (`MarkdownLinterRuleFamilyPasses`) and inline link/image security passes (`MarkdownLinterInlineSecurityPass`), reducing per-method cyclomatic complexity to `<= 15` (`MarkdownLinterRuleFamilyPassesTests`).

## [Unreleased] - 2026-11-23 UTC
Branch: hotfix/missing-docs | Commit: 8bd3d65

### Added
- Added a six-chapter English User Guide in `docs/guide/` (`00-index.md` through `05-settings-shortcuts-and-security.md`) with 11 application screenshots, linked from `README.md` and bundled offline inside **Help → SwiftEdit Help** with chapter sidebar navigation (`HelpDocumentationView`, `HelpDocumentationTests`).
- Added the selection-scoped **Send to Terminal** contextual action in both the `Cmd+Return` contextual palette and the editor/log-viewer right-click menu: automatically opens the embedded terminal (`Cmd+J`) if closed, queues input until PTY readiness, writes the sanitized selection without pressing Return, and moves keyboard focus to the terminal (`ElementContextualActions`, `EmbeddedTerminalRegistry`, `SwiftEditRootView`, `TextKit2EditorView`, `SendToTerminalContextualActionTests`).

### Changed
- Removed the placeholder `Welcome.md` page on first launch: SwiftEdit now opens onto a clean minimal empty workspace canvas (`New Document`, `Open File…`, `Open Folder…`) and automatically reopens only pinned documents (plus any unsaved crash-recovery snapshots) on restart (`SwiftEditRootView`, `WindowConfigWordWrapAndDragDropTests`).
- Removed third-party editor comparisons from all documentation outside `openspec/` and converged `openspec/` living specifications and `openspec/index.yml` with the current application state (`014` archived, `023`, `024`).

### Fixed
- Fixed CI flakiness in `PerfExtreme3CyclesTests` by scaling `DEBUG` budgets under `CI`/`GITHUB_ACTIONS` runners while preserving strict local and `Release` budgets (`ad093d2`).
- Fixed `SwiftEditNSTextView.menu(for:)` preserving the active selection prior to `super.menu(for:)` so right-clicking never mutates user selections or exposes selection-only actions on an empty caret.

### Security
- Added `TerminalSelectionPayload` sanitization (stripping trailing line breaks, `ESC`/`0x1B` and unsafe C0/DEL control bytes, `64 KiB` cap, binary and UTF-16 surrogate-pair guards) and an explicit multiline confirmation alert with ANSI Bracketed Paste framing (`ESC[200~ … ESC[201~`) to prevent unintended shell command execution (`CWE-78`, `CWE-150`, `CWE-400`).

## [Unreleased] - 2026-11-23 UTC
Branch: feature/contaxtual_actions | Commit: 4f026b4

### Added
- Added secondary word and token occurrence highlighting to the integrated log viewer across Plain, Live Direct (`Cmd+L`), Live Inverse (`Shift+Cmd+L`), and tail-only modes while preserving active user selections across live polls and order switches without locking the `.log` file (`TextKit2EditorView`, `SwiftEditRootView`, `LogTailPanelView`).
- Added live window end-to-end pixel and non-locking (`flock`) tests covering mouse double-click, `Shift+Arrow` selection, backtick-enclosed tokens, and Plain/Direct/Inverse log tail modes (`LiveUIMouseAndShortcutsResponsivenessTests`).

### Fixed
- Fixed secondary word-occurrence highlights failing to appear in TextKit 2 viewports by scanning occurrences synchronously inside `SwiftEditNSTextView`, painting occurrence pills and underlines directly in `drawBackground(in:)`, and invalidating nested `_NSTextViewportElementView` CoreAnimation sublayers (`TextKit2EditorView`, `a10373f`, `e27b44a`).
- Fixed read-only log viewer primary selection contrast and focus restoration when interacting with `Log · live` panel controls (`TextKit2EditorView`, `LogTailPanelView`).

## [Unreleased] - 2026-11-23 UTC
Branch: feature/contaxtual_actions | Commit: 32cd96d

### Added
- Added live window end-to-end verification covering mouse interactions, TextKit 2 editing, ghost-text completion, double-click cycles, contextual action palette, and all keyboard shortcuts (`LiveUIMouseAndShortcutsResponsivenessTests`, `32cd96d`).

### Changed
- Restored Swift reflection metadata (`__swift5_fieldmd` and `__swift5_reflstr`) and `LLVM_LTO = YES_THIN` in `XcodeApp/PH.SwiftEdit.xcodeproj/project.pbxproj` and `Scripts/build-app.sh` so SwiftUI `AttributeGraph` property discovery (`@State`, `@FocusState`, `@Environment`, `@FocusedValue`) remains intact (`32cd96d`).

### Fixed
- Fixed UI unresponsiveness caused by stripping SwiftUI reflection metadata in `c9d9c33`, and fixed `TextKit2EditorView.updateNSView` skipping programmatic text updates (e.g., `Cmd+Return` Surround With, `Cmd+D`, Replace) when `hasPendingLocalEdit` was set (`32cd96d`).
- Fixed `WordCompletionIndex` background rebuilds discarding valid caches when `BufferRevision` advanced mid-flight, and isolated `SessionRecovery` directories in `ShortcutsFindGutterAndAccessibilityTests` and `UIRenderingCoverageTests` (`32cd96d`).

## [Unreleased] - 2026-11-23 UTC
Branch: feature/contaxtual_actions | Commit: c9d9c33

### Changed
- Reduced `Release` macOS `SwiftEdit.app` bundle size by a further 17.1% (`7.6 MB → 6.3 MB`; main executable `6.6 MB → 5.4 MB`, `__LINKEDIT` `983 KB → 295 KB`) by enabling Full LTO (`LLVM_LTO = YES`), `LD_EXPORT_SYMBOLS = NO`, `SWIFT_REFLECTION_METADATA_LEVEL = none`, and `GCC_SYMBOLS_PRIVATE_EXTERN = YES` in `XcodeApp/PH.SwiftEdit.xcodeproj/project.pbxproj` and `Scripts/build-app.sh` (`c9d9c33`).
- Optimized editor, search, completion, and log-tail hot paths across `WordOccurrenceScanner` (linear UTF-16 cursor for Unicode whole-word matching), `WordCompletionIndex` (ASCII fast path and deferred buffer capture), `TextKit2EditorView` (zero-copy `mutableString` access), `SwiftEditRootView` (`O(log L)` `previewSourceLine` and shared `MarkdownLineIndex`/`BracketTopology`/`BacktickHighlightResult` caches), `LogTailBuffer` (`memchr` newline scanning), `ElementContextualActions`, and `DoubleClickSelectionCycle` (`c9d9c33`).

### Fixed
- Fixed fenced code block closing detection with trailing spaces in `MarkdownPreviewProjector`, stale `previewTaskTarget` locking across tab switches, `DispatchSourceFileSystemObject` retain cycle and missing `deinit` teardown in `LogTailController`, and `workdir` cleanup when `ditto` launch fails in `AppUpdateInstaller` (`c9d9c33`).
- Fixed concurrent preference-write race conditions in `JSONPreferencesStore`, uninitialized buffer mutation in `DocumentSession.applyTextEdits`, and `ElementContextualMenuState` Up-Arrow wrapping from an empty highlight and whitespace-only query handling (`c9d9c33`).

### Security
- Added missing symbolic-link validation on `session-manifest.json` in `SessionRecoveryStore.saveManifest` and rejected UTF-16 surrogate-pair splits in `ElementContextualActionCatalog` (`c9d9c33`).

## [Unreleased] - 2026-11-23 UTC
Branch: feature/contaxtual_actions | Base commit: 7fad5f1

### Added
- Added inline ghost-text word completion from words already in the document (in-memory per-document cache of words longer than 3 characters, rebuilt off the main thread); `Tab` accepts, `Esc` dismisses, and `Tab` keeps its list/table behaviour when no suggestion is shown (`openspec/specs/integrations-autocomplete-contextual-menu-and-redesign-plan/spec.md`).
- Added the `Cmd+Return` contextual action palette (`ElementContextualMenu`): extensible groups, filter, keyboard navigation and VoiceOver labels; "Surround With…" (backticks, code fence, parentheses) on a selection and "Duplicate Document" with or without a selection; it closes like `Esc` on any outside click.
- Added Duplicate Document: file-backed tabs are copied, including unsaved edits, to `name copy.ext` (then `name copy 2.ext` …, never overwriting) in the same folder and opened right after the source tab; untitled tabs are duplicated in memory only.
- Added two-tab File Compare: the tab it is opened from is the source, a "Compare with" picker selects another open tab, and its X returns to comparing the saved version with the current buffer.
- Added a searchable, clickable keyboard shortcuts list (title, description or shortcut in symbol or word form) to the floating `Cmd+/` sheet and as a right side panel (`Option+Cmd+/`); clicking a row runs the command on the editor caret or the workbench.
- Added Light, Dark and Auto to the SwiftEdit menu, and a repeated double-click cycle: word, then the whole whitespace-free token (e.g. `contextual-menu`), then no selection.
- Added `SwiftEdit Line`, an in-code set of 50 minimal line icons (`AppIcon`) replacing every SF Symbol in the interface, and the opt-in offscreen visual audit (`SWIFTEDIT_VISUAL_AUDIT_DIR`, 34 Light/Dark snapshots in `docs/design/redesign-020/`).

### Changed
- Redesigned the interface in a minimal neutral style (Constitution `v1.7.0`, `UI-001`): neutral header, tab strip, sidebar and status bar with purple reserved for caret, focus, active tab and toggles; flat tabs; header with the SwiftEdit menu followed by the command icons and the `folder / file` breadcrumb on the right; zoom and theme moved to the status bar; header and SwiftEdit menu scale with the editor zoom; the Concept E2 logo is unchanged.
- Restyled the Properties panel (collapsed by default, compact disclosure aligned with the text), Preview, Find bar, Document Navigator, sidebar empty state and header menu; the editor gutter now has a grey surface with numbers at 85% of the text size.
- Moved File Compare out of the header menu to `Shift+Cmd+D`.
- Reduced the Debug app bundle from 25 MB to 7.5 MB: Debug now dead-strips and keeps symbols in a dSYM beside the app, and `Scripts/build-app.sh -c Debug` builds a compact `-Osize` Debug in `.build/xcode-compact` (`--debuggable` keeps `-Onone`); the staging script also copies the dSYM.

### Fixed
- Fixed selection occurrence highlighting for partial words and symbol groups (e.g. `->`), which previously highlighted only whole words.
- Fixed the duplicated warning glyph in the status-bar lint label and lint markers overlapping two-digit line numbers in the gutter.
- Fixed purple separators under Reduce Transparency (now neutral, at least 3:1) and the CheatSheet listing `Cmd+W` for Close Document (now `Shift+Cmd+W`; Word Wrap `Cmd+W` added).

### Security
- Duplicate Document writes only through the confined atomic save, never overwrites existing files and is refused for binary, binary-inspection and live-tail tabs; no new entitlements, processes or network access.

## [Unreleased] - 2026-11-22 UTC
Branch: feature/logging | Commit: 2d5f011

### Added
- Replaced external terminal launching in the `Cmd+J` panel with a true embedded VT100/xterm-256color terminal emulator powered by `SwiftTerm` with GPU Metal rendering (`SwiftEditTerminalView`, `EmbeddedTerminalRegistry`), a draggable resize handle (`TerminalPanelView`), and clean `SIGHUP`/`SIGKILL` session teardown (`2d5f011`).
- Added antique parchment-yellow backtick code highlighting (WCAG AAA in Light and Black modes), higher-contrast purple selection, and multi-level secondary highlighting with non-color-only underlines for all other whole-word occurrences of a selected word (`WordOccurrenceScanner`, `TextKit2EditorView`) (`2d5f011`).
- Added JSON user settings persistence in `~/.SwiftEdit/settings.json` (`JSONPreferencesStore`), default full-screen window launch, `Cmd+W` Word Wrap toggle (moving Close Tab to `Shift+Cmd+W`), and Drag & Drop support for opening dropped files in tabs and dropped folders in the left Folder Navigator (`2d5f011`).
- Added verified in-app macOS auto-update installation (`AppUpdateInstaller`, `UpdateCheckSheetView`) and enhanced `Scripts/install-from-github.sh` to close any running instance, preserve quarantine-free state via `xattr -dr com.apple.quarantine` when previously unquarantined, and automatically relaunch `SwiftEdit.app` (`2d5f011`).

### Changed
- Reduced `Release` macOS `SwiftEdit.app` bundle size by 58% (`15 MB → 6.3 MB`; main executable `14.61 MB → 5.61 MB`, −94% symbols) by enabling `-Osize`, `wholemodule`, ThinLTO, dead-code stripping, symbol stripping, and space-optimized asset catalog compilation in `XcodeApp/PH.SwiftEdit.xcodeproj/project.pbxproj` and `Scripts/build-app.sh` (`2d5f011`).
- Optimized hot paths across `WordOccurrenceScanner`, `DocumentSearchEngine`, `MarkdownSyntaxHighlighter`, `MarkdownNativePreviewView` (`InlineMarkdownRenderCache`), `LineNumberGutterView` (contiguous UTF-8 scan), `DocumentSession`, `LogTail`, `LogSyntaxHighlighter`, and `AppUpdateInstaller` (zero-bridge hex SHA-256 and non-blocking `ditto`) (`2d5f011`).
- Raised automated test coverage from 60.31% to 85.75% lines (`SwiftEditCore` 91.11%, `SwiftEditUI` 81.17%) across 352 tests in 105 suites (`2d5f011`).

### Fixed
- Fixed Markdown Document Navigator `Enter` and click navigation so selecting an outline item reliably jumps and scrolls to the target heading without resetting `selectedIndex` on unchanged queries (`DocumentNavigatorOverlayView`, `SwiftEditRootView`, `TextKit2EditorView.revealSelection`) (`2d5f011`).
- Fixed stale rendering attributes lingering in the ±256-character viewport overscan margin, stale thumbnail states in `PreviewThumbnailTileView`, `O(L²)` worst-case inline link scanning on repeated `[` characters, non-finite `GutterLineMetric` guards, and late `updateNSView` session resurrection after closing embedded terminal tabs (`2d5f011`).

### Security
- Amended Constitution (`v1.6.0`, `SEC-004`) to permit the embedded `SwiftTerm` PTY terminal on macOS with `ENABLE_APP_SANDBOX = NO` while keeping `SwiftEditCore` dependency-free, enforcing SHA-256 verification and allowlisted GitHub HTTPS URLs on auto-update, and using strictly positional `/bin/sh` arguments (`CWE-78`) in the post-exit swap helper (`2d5f011`).

## [Unreleased] - 2026-11-22 UTC
Branch: feature/logging | Commit: ca51161

### Added
- Added level-aware `.log` highlighting (trace to critical, timestamps, GUIDs, strings, exceptions, stack frames; NLog, Serilog, log4net, syslog and JSON layouts) and a live log tail: `Cmd+L` direct, `Shift+Cmd+L` inverse (newest first), with an in-editor panel for Stop/Resume, order and line count (default 80). The tail runs in the background, never locks the file, handles truncation and rotation, and opens logs above 64 MiB as read-only tail-only tabs (`openspec/specs/log-tail-terminal-panel-lint-hover-and-help/spec.md`).
- Added the `Cmd+J` Terminal panel: multiple sessions that open the preferred allowlisted terminal in the current folder (or the user home), reporting launch failures and terminal quits without crashing; no shell runs inside SwiftEdit (`SEC-004`).
- Added English explanations for every lint rule, shown in a popover when hovering the gutter lint dot.
- Added Help → SwiftEdit Help (`Shift+Cmd+?`), rendering the bundled README offline, and `Scripts/dev/log-writer.py` for generating large NLog/Serilog/log4net/syslog/JSON test logs with live writing, rotation and truncation.

### Changed
- Rewrote `README.md` in English for GitHub with the logo and the `SwiftEdit` app name (install and quarantine commands target `SwiftEdit.app`).
- Moved Toggle Task Checkbox to `Option+Cmd+L` (`Shift+Cmd+L` is now Log inverse).
- Programmatic editor updates replace only the changed range (10k-line tail update 3.31 ms → 0.81 ms) and lint render projections are cached by generation (10 renders with 1000 diagnostics 2.31 ms → 0.005 ms).

### Fixed
- Fixed navigator rows that ignored clicks outside the title text, and made jumps scroll reliably to far, not-yet-laid-out lines.
- Fixed out-of-order live-tail snapshots overwriting newer ones, and file-event watching not resuming after a log is recreated.

## [Unreleased] - 2026-11-22 UTC
Branch: hotfix/github-tests_still-on-error | Commit: 0026d27

### Changed
- Parallelized CPU-bound `SwiftEditCore` performance benchmarks off `@MainActor` and deduplicated `PerfGolden016`/`PerfGolden017` fingerprint evaluation, cutting `swift test --parallel` runtime (`cc61433`).
- Switched `PerfExtreme3CyclesTests` and `PerformanceCachingAndSecurityLintTests` benchmark budgets to per-thread CPU time (`CLOCK_THREAD_CPUTIME_ID`) to avoid false failures from OS scheduler preemption on shared macOS CI runners.
- Upgraded `.github/workflows/test.yml` and `.github/workflows/release.yml` to Node.js 24 native actions (`actions/checkout@v7`, `actions/cache@v6`, `actions/upload-artifact@v7`) with SwiftPM `.build` dependency caching.

### Fixed
- Resolved Swift compiler type-checker timeout in `SwiftEditRootView.body` on `macos-26` CI runners (`90316b7`) and extracted complex modifier/binding expressions in `SwiftEditCommands`, `MarkdownDiagnosticsPopoverView`, `DocumentNavigatorOverlayView`, `PropertiesPanelView`, and `UpdateCheckSheetView` (`cc61433`).

## [Unreleased] - 2026-11-21 UTC
Branch: feature/FirstStub | Commit: 448182f

### Added
- Added dynamic untitled tab titles (`TabTitleDeriver`, `WorkspaceTabSession.updateUntitledDisplayTitle`) deriving up to 4 space-separated words in `O(1)` time while stripping leading Markdown markers, preserving `DocumentLanguage`, and locking to filename on save (`openspec/specs/swiftedit-branding-settings-lint-updates-build/spec.md`).
- Redesigned `Settings` (`Cmd+,`, `SwiftEditSettingsView`) with sidebar sections (`Fonts`, `Terminal`, `Updates`), dynamic discovery across 8 allowlisted macOS terminals (`TerminalCatalog` with `Auto` preferring `iTerm2` when installed), and persisted `preferredTerminalBundleID` driving `sidebarOpenInTerminal`.
- Added manual `Check for Updates…` (`GitHubReleaseUpdateChecker`, `UpdateCheckSheetView`) in the main menu and Settings to compare against GitHub Releases (`paonath/PH.SwiftEdit`) and propose verified downloads when a newer version exists.
- Added unified `SwiftEditShortcutDispatcher` with local `NSEvent` `.keyDown` monitor (including `Option+\` Document Navigator across ANSI/ISO layouts), Finder-style sidebar double-click folder opening, `Copy Path to Clipboard` for all files (including binary) and folders, GitHub CI/Release workflows (`.github/workflows/test.yml`, `.github/workflows/release.yml`), and `Scripts/install-from-github.sh`.

### Changed
- Set application display, bundle, and executable name to `SwiftEdit` (`SwiftEdit.app`) across `XcodeApp/Info.plist`, `PH.SwiftEdit.xcodeproj`, menus, and release packaging while retaining repository and bundle identifier (`PH.SwiftEdit` / `it.ph.SwiftEdit`).
- Upgraded Markdown/YAML lint visibility with thick underlines and tinted range backgrounds in `TextKit2EditorView`, 3 pt leading accent bars and 8 pt severity dots in `LineNumberGutterView`, and a bordered severity pill in the status bar.
- Configured `Scripts/build-app.sh` to stage `Release` builds into gitignored `build/<FULL_VERSION>/SwiftEdit.app`, and completed 3 consecutive optimization passes across `MarkdownAllConstructsLinter`, `YAMLLineTokenizer`/`YAMLStructureLinter`, and `MarkdownLineIndex`/`DocumentTextIndex` (`PerfExtreme3CyclesTests`).

### Security
- Amended Constitution (`v1.5.0`, `SEC-001`, `SEC-004`) to allow macOS `com.apple.security.network.client` strictly for user-initiated `Check for Updates…` ephemeral HTTPS `GET` requests to `api.github.com`, enforcing `https://` GitHub host allowlisting (`verifiedGitHubHTTPSURL`) while keeping editing, preview, and iOS strictly offline.

## [Unreleased] - 2026-11-21 UTC
Branch: feature/FirstStub | Commit: d353ded

### Added
- Added user-selectable interface and editor typography: `FontChoice` / `TypographyRole` persisted in `EditorPreferencesStore` (`swiftedit.font.interface`, `swiftedit.font.editor`), cached `AppTypography` resolver with trait synthesis and fallback, `SystemFontCatalog` with `SystemFontFamilyCache` prewarming, `OpenDyslexicBundle` (`Sources/SwiftEditUI/Resources/Fonts/` + `OFL.txt`, SHA-256 pinned), and SwiftUI `Settings` window (`Cmd+,`, `SettingsView` + `SettingsViewModel`) with searchable "Interface font" and "Editor font" pickers (`openspec/specs/deep-debug-zoom-fonts-opendyslexic-and-perf/spec.md`, archived at `openspec/changes/archive/2026-11-21-017-deep-debug-zoom-fonts-opendyslexic-and-perf/`).
- Added `ZoomedChromeMetrics` scaling tab strip text/badges/height/min-max width, left-navigator row height/header/icons/indent, and gutter width linearly across `50%..300%` while enforcing `>= 24 pt` minimum hit targets (`openspec/specs/swifteditui-purple-zed-layout-textkit2-and-appicons/spec.md` REQ-001, `openspec/specs/editor-ux-highlighting-sidebar-pin-tabs-and-about/spec.md` REQ-005).
- Added 3x baseline and final verification audit reports (`docs/qa/debug-audit-report-017-baseline.md`, `docs/qa/debug-verification-report-017.md`) and `docs/qa/perf-analysis-017.md` with `PerfGolden017` behavioral fingerprints.

### Changed
- Amended Constitution `UI-002` (`v1.4.0`) so monospaced typography is the default rather than a mandate, updated `ConstitutionGovernanceValidator` to `1.4.0`, and routed all `SwiftEditUI` `.font(...)` sites and `EditorRenderingFonts` through `AppTypography` (`openspec/specs/constitution-v1-3-governance-and-fitness/spec.md` REQ-001).
- Offloaded >64 KiB Markdown preview projection off `@MainActor` (`PERF-017-B1`, `7.261 ms → 0.034 ms`, −99.5%), moved first `SystemFontCatalog` CoreText enumeration off the main actor (`PERF-017-B2`, p95 `29.784 ms → 0.024 ms`, −99.9%), and shared one per-revision `MarkdownLineIndex` across the TextKit 2 validator, heading navigator, and YAML outline (`PERF-017-B3`, `2.795 ms → 0.439 ms`, −84.3%).

### Fixed
- Bounded `LineNumberGutterView` viewport line-metric sampling (`maxGutterLineMetrics = 512`), cutting 20k-line document relaunch memory from `1.1–1.3 GB` to `104 MB` (`−90.7%`) and cold-start-to-first-window from `5.1 s` to `564 ms` (`−88.9%`) (`F-017-01`).
- Raised Black-mode `editorLinkForeground` contrast on `#000000` from `3.69:1` to `7.72:1` (`F-017-02`), enlarged tab strip pin/move/close hit targets to `>= 24 × 24 pt` (`F-017-03`), and added `accessibilityLabel` to all 11 icon-only buttons (`F-017-04`).

### Security
- Verified bundled OpenDyslexic `.otf` and `OFL.txt` SHA-256 digests fail-closed before `CTFontManagerScope.process` registration (`CWE-494`), resolved faces strictly by registered PostScript name to block shadow system families, and enforced printable `<= 128`-scalar family-name validation on `FontChoice` decoding (`CWE-22`, `CWE-20`).

## [Unreleased] - 2026-11-21 UTC
Branch: feature/FirstStub | Commit: 25538fd

### Added
- Added native `.yml`/`.yaml` editing: `DocumentLanguage` (`Markdown`/`YAML`/`Plain Text`) resolved once per tab and shown in the status bar, zero-regex `YAMLLineTokenizer`, viewport-only `YAMLSyntaxHighlighter` with grey lighter-weight keys (`yamlKeyForeground` `#6B7280`/`#9CA3AF`, `>= 4.5:1`) and full-color values, `YAMLStructureLinter` (`YML001`..`YML005`), top-level key outline in the Document Navigator (`KEY` badge), and two-space YAML Smart Enter/Tab (`openspec/specs/yaml-native-support-frontmatter-properties-and-perf/spec.md`, archived at `openspec/changes/archive/2026-11-21-016-yaml-native-support-frontmatter-properties-and-perf/`).
- Added integrated Markdown YAML frontmatter support: inline key/value styling and a collapsible `Properties` panel (`PropertiesPanelView`) that edits, renames, adds and removes top-level scalars and simple lists through `FrontmatterPropertyParser`/`FrontmatterPropertyWriter` as one minimal `TextEdit` and a single undo step.
- Added `docs/qa/perf-analysis-016.md` ranking measured bottlenecks, plus `PerfBench016` benchmarks and `PerfGolden016` golden behavioral fingerprints.

### Changed
- Frontmatter lines in Markdown now receive YAML spans instead of GFM spans, and YAML tabs report an Active lint status from the structural linter instead of `Lint: Off` (`openspec/specs/textkit2-gfm-editor-and-native-preview/spec.md` REQ-001, `openspec/specs/comprehensive-markdown-linter-and-diagnostics-ui/spec.md` REQ-003).
- Normalized TextKit's `NSString`-bridged buffer to native UTF-8 at the editor boundary (`NativeTextNormalizer`), cutting the 1 MB keystroke path from 48.3 ms to 4.6 ms (`PERF-B1`).
- Answered gutter and status-bar caret queries from a per-revision `DocumentTextIndex` (`DocumentTextIndexCache`, keyed by `(DocumentID, BufferRevision)`) and bounded frontmatter linting to a prefix index (11.9 ms → 0.0003 ms per 5 caret moves, 2.47 ms → 0.05 ms) (`PERF-B2`).
- Built the TextKit 2 validator line index and model-sync checks from a native text mirror instead of re-bridging `textView.string` (8.8 ms → 2.5 ms) (`PERF-B3`).

### Security
- YAML engines never expand anchors/aliases or resolve tags (`CWE-776`), cap lines (`4096` UTF-16), frontmatter (`200` lines), depth (`32`), diagnostics (`1000`), outline (`5000`) and properties (`500`), and never include YAML values in diagnostic messages.
- `FrontmatterPropertyWriter` rejects keys with control characters, newlines, structural indicators or duplicates, escapes risky values as double-quoted scalars (`CWE-74`), and refuses writes against a stale `BufferRevision`; binary and degraded buffers get no YAML work and no Properties panel.

## [Unreleased] - 2026-11-20 UTC
Branch: feature/FirstStub | Commit: a3bfc35

### Added
- Added `SwiftEditAppDelegate` (`@NSApplicationDelegateAdaptor`) and `SwiftEditAppLifecycleBridge` for cold/warm Finder `application(_:open:)` document handoff and sequential multi-tab dirty `Cmd+Q` save/cancel negotiation (`BUG-002`, `BUG-003`, `BUG-010`, `openspec/specs/debug-hardening-usability-and-automated-qa/spec.md`, archived at `openspec/changes/archive/2026-11-20-015-debug-hardening-usability-and-automated-qa/`).
- Added `PreferencesProviding` (`UserDefaultsPreferencesStore` and `InMemoryKeyValueStore`) across `EditorPreferencesStore`, `RecentFilesStore`, and `SwiftEditWorkbenchModel` (`PERF-003`, `TEST-001`), plus `EscapingSymlinkPolicy` (`.failClosed` default, `.skipAndReport` for sidebar browsing) and `PreferredTerminalApp` (`.auto`, `.terminal`, `.iTerm2`) (`BUG-017`, `openspec/specs/notepadpp-tabs-session-recovery-and-dotfiles/spec.md`, `openspec/specs/ui-minimal-layout-gutter-menus-cheatsheet-and-sidebar-actions/spec.md`).
- Added generation-guarded off-`@MainActor` large-file loading (`openFileAsync` for `>= 2 MiB`), bounded `NSCache` `PreviewThumbnailCache` downsampling, `(DocumentID, BufferRevision)` `BracketTopology` binary-search caching, and reproducible 3x macOS Debug QA audit verification (`PERF-002`, `PERF-005`, `PERF-007`, `docs/qa/debug-verification-report-2026-11-20.md`).

### Changed
- Converted `HeaderSubmenuStateMachine` and `HeaderBrandSubmenuView` from hover-dwell auto-open/auto-close timers to click-and-keyboard-only sticky activation (`>= 1000 ms` persistence, arrow/`Home`/`End`/`Return`/`Escape` navigation, VoiceOver `Expanded`/`Collapsed` state, and zero `20 ms` `.task` polling) (`BUG-006`, `PERF-004`, `openspec/specs/translucent-header-brand-submenu/spec.md`, `openspec/specs/editor-ux-highlighting-sidebar-pin-tabs-and-about/spec.md`).
- Rebound `Find and Replace…` from `Cmd+H` to `Opt+Cmd+F` so `Cmd+H` preserves standard macOS Hide, removed duplicate `Redo` menu bindings, expanded `KeyboardShortcutsCheatSheetCatalog`, and aligned `AboutSheetDescriptor` fallback version to `0.0.1-alpha5` (`BUG-004`, `BUG-011`, `BUG-018`).
- Offloaded large-document `26`-rule Markdown AST linting off `@MainActor` with `(DocumentID, BufferRevision)` cancellation, single-pass TextKit 2 viewport rendering attributes, and allocation-free `CursorMetricsCalculator` / `LineNumberGutterProjection` line counting to sustain `<= 16 ms` P99 typing and caret latency up to `20,000` lines (`PERF-001`, `PERF-006`, `PERF-007`, `MEM-001`, `MEM-003`, `MEM-004`).

### Fixed
- Fixed Undo/selection preservation on `Cmd+D` and programmatic TextKit 2 edits (`BUG-005`), Find/Replace auto-focus, single-occurrence `executeReplaceSingle()`, `programmaticSelectionToken` scroll-jump, and editor focus restoration on overlay dismissal (`BUG-008`, `BUG-009`).
- Fixed `LineNumberGutterView` vertical scroll and soft-wrap fragment alignment, full wrapped-paragraph active-line highlighting, ordered list preview numerals (`1., 2.`), HTML-before-GFM-table boundary termination, `(DocumentID, BufferRevision)` `MarkdownLineIndex` invalidation on same-length edits, single-line Classic Mac `CR` separator normalization in `Cmd+D` and `applyEdit`, paired `.removed`/`.inserted` side-by-side modified diff highlights, and Xcode `ALWAYS_SEARCH_USER_PATHS` / `Stamp Info.plist` build warnings (`BUG-012..016`, `BUG-018..020`, `openspec/specs/textkit2-gfm-editor-and-native-preview/spec.md`, `openspec/specs/markdown-lint-format-bracket-and-diff/spec.md`, `openspec/specs/document-core-and-spm-scaffold/spec.md`).

### Security
- Eliminated cross-tab `_NSUndoStack` use-after-free crashes (`CWE-416`, `BUG-001`, `BUG-021`) via per-`DocumentID` `PerTabUndoManagerRegistry` isolation and deterministic `TextKit2EditorView.dismantleNSView` delegate/validator teardown.
- Isolated binary NUL-quarantined files into transient read-only `BinaryInspectionPresentation` state released immediately on tab switch or dismissal without retaining buffers in `sessionsByID`, `savedBaselineByID`, or `SessionRecovery` (`BUG-007`, `MEM-002`, `DATA-003`).
- Enforced pre-probe `resolvingSymlinksInPath()` containment before any `8 KiB` read under `.skipAndReport` (`CWE-59`, `SEC-003`), cumulative `64`-image document-wide preview admission (`CWE-400`, `BUG-014`), `64 MiB` pre-allocation checks on Finder `open-doc` and `openFileAsync`, and a bounded UTF-8 security URI/image fast-path (`lintSecurityFastPath`) so `.unsafeLinkScheme` and `.unsafeImagePath` errors never drop to `0` on `5kL`–`20kL` documents (`PERF-006`, `openspec/specs/comprehensive-markdown-linter-and-diagnostics-ui/spec.md`).

## [Unreleased] - 2026-11-20 UTC
Branch: feature/FirstStub | Commit: 6f13c46

### Added
- Added `MarkdownHeadingOutlineEngine` in `SwiftEditCore` and quick-jump `DocumentNavigatorOverlayView` (`Option+\`) plus chrome-hidden full-screen distraction-free editing mode (`Option+1`) in `SwiftEditUI`, wired into `SwiftEditCommands` and `KeyboardShortcutsCheatSheetView`.
- Added `Scripts/build-app.sh` for repeatable macOS `.app` builds with `Info.plist` version stamping (`0.0.1-alpha5`).

## [Unreleased] - 2026-11-20 UTC
Branch: feature/FirstStub | Commit: c102cbc

### Added
- Added `MarkdownLintProfile` (`.legacyBaseline` default, `.allConstructs` 26-rule catalog), `MarkdownLintSeverity`, `MarkdownAllConstructsLinter`, `MarkdownSourceLineTable`, and `YAMLFrontmatterScanner` (Line-1 mask up to `200` lines) in `SwiftEditCore` (`openspec/specs/comprehensive-markdown-linter-and-diagnostics-ui/spec.md`, `openspec/specs/markdown-lint-format-bracket-and-diff/spec.md`, archived at `openspec/changes/archive/2026-11-20-013-comprehensive-markdown-linter-and-diagnostics-ui/`).
- Added `MarkdownQuickFixResolver` (idempotent, revision-pinned `fixAll` in one `BufferRevision`), `ActiveLintStatus` (`Lint: Off`, `Lint: Paused`, `✓ Lint: 0` / `⚠ Lint: N`), and `ActiveLineLintSuppressionPolicy` in `SwiftEditCore`.
- Added `MarkdownDiagnosticsPopoverView` (`⇧⌘M` and status-bar `Lint:` trigger with Jump-to-Range, per-item Quick-Fix, and single-Undo Fix All), TextKit 2 dotted underlines, `LineNumberGutterView` severity badges, and `KeyboardShortcutsCheatSheetView` / `SwiftEditCommands` entries in `SwiftEditUI`.

### Security
- Hardened `.unsafeLinkScheme` and `.unsafeImagePath` (`SEC-LINT-01`) with percent/HTML-entity decoding, control/C1/zero-width/BiDi scalar stripping, protocol-relative link rejection, traversal/`../` and `.svg`/`.svgz` blocking, `quickFix == nil` on security rules, `expectedRevision` race guard, `1000`-diagnostic cap retaining `.error` ahead of `.warning`, and active-line suppression immunity for security errors.

## [Unreleased] - 2026-11-20 UTC
Branch: feature/FirstStub | Commit: eeac4fc

### Added
- Added `MarkdownSyntaxHighlighter` (`MarkdownLineIndex`, `MarkdownSyntaxSpan`, `MarkdownSyntaxKind`) in `SwiftEditCore` for zero-regex viewport-only GFM tokenization across 12 constructs with an `O(log F)` fenced-code index while preserving `#000000`/`#FFFFFF` (`21:1`) prose (`openspec/specs/textkit2-gfm-editor-and-native-preview/spec.md`, archived at `openspec/changes/archive/2026-11-20-012-textkit2-gfm-editor-and-native-preview/`).
- Added `MarkdownAuthoringCommands` and `GFMTableEditEngine` in `SwiftEditCore` for single-batch Markdown formatting commands (`CommandMenu("Markdown")`: Bold, Italic, Strikethrough, Inline Code, Code Fence, Link, Image, Task Toggle, Blockquote, Headings 1–6, Insert Table) and GFM pipe-table `Tab` / `Shift+Tab` column-padded cell navigation with automatic row append.
- Added `MarkdownPreviewProjector` (`GFMPreviewDocument`, `GFMPreviewBlock`) and `PreviewResourceAndLinkGate` in `SwiftEditCore`, plus extracted `TextKit2EditorView` (with `renderingAttributesValidator` and `Ctrl+Tab` > Fence > Table > List > default dispatch), `MarkdownNativePreviewView` (`Cmd+P` default-OFF Zero-WebKit native preview with `sourceLine` scroll sync), `LazyVStack` `LineNumberGutterView`, and `500 ms` debounced `SessionRecovery` persistence in `SwiftEditUI`.

### Security
- Enforced zero-socket offline preview (`AsyncImage`, `URLSession`, `WebKit` banned), 5-gate `FileSystemProviding`-confined local raster image admission (`png`/`jpg`/`jpeg`/`gif`/`webp`/`heic`, `<= 16 MiB`, `<= 8192 px`, `<= 16 MP`, downsampled `<= 2048 px`, max `64` images, SVG/PDF and symlink escapes blocked), `OpenURLAction` user confirmation (`https`/`http`/`mailto` only), inert monospaced rendering of raw HTML, `4096` UTF-16 line cap, `64x2000` table cap, and binary read-only lockouts.

## [Unreleased] - 2026-11-20 UTC
Branch: feature/FirstStub | Commit: e036b5b

### Added
- Added `MarkdownSmartListEngine` (`SmartListEdit`, `SmartListOutcome`, `MarkdownListLine`, `MarkdownListGrammar`) in `SwiftEditCore` for CommonMark-valid `4`-space `Tab` nesting and `Shift+Tab` outdenting across unordered (`-`, `*`, `+`), ordered (`N.`, `N)`), and task-list (`- [ ]`) items, with Parent-Ceiling validation, valid marker inheritance, sibling number resumption, and `coalescedEdit` single-replacement support (`openspec/specs/adaptive-markdown-lists-tab-indentation/spec.md`, archived at `openspec/changes/archive/2026-11-20-011-adaptive-markdown-lists-tab-indentation/`).
- Extended `MarkdownSmartNewlineEngine` with `a.` → `b.` and `1.1` → `1.2` pseudo-outline continuation plus two-stage empty nested ordered list exit, and added `MarkdownLintRuleID.nonStandardOutlineMarker` in `MarkdownLintAndFormatEngine` to flag pseudo-outline markers inside list context outside fenced code blocks (`openspec/specs/markdown-lint-format-bracket-and-diff/spec.md`).
- Wired `SwiftEditWorkbenchModel.listIndentationOutcome(outdent:)`, `applyListIndentation(outdent:)`, and `TextKit2EditorView.Coordinator.handleListIndent` (`insertTab:` / `insertBacktab:`) in `SwiftEditRootView` so single-line and multi-line list indentation updates in one `BufferRevision` with single-step `Cmd+Z` undo (`openspec/specs/editor-ux-highlighting-sidebar-pin-tabs-and-about/spec.md`).

### Security
- Enforced bounded fail-closed guards in `MarkdownSmartListEngine` (`4096` UTF-16 line cap, `32` nesting level cap, `999_999_999` ordered number cap, `128` sibling lookback cap, and clamped UTF-16 range validation) alongside binary read-only quarantine and non-Markdown file lockouts in `SwiftEditWorkbenchModel.applyListIndentation`.

## [Unreleased] - 2026-11-20 UTC
Branch: feature/FirstStub | Commit: 084cbdf

### Added
- Added `HeaderSubmenuStateMachine` (`120 ms` hover dwell, `0 ms` click toggle, `180 ms` travel grace, active-drag lockout, `Escape` suppression latch) and translucent `HeaderBrandSubmenuView` (`312 pt` overlay at `.zIndex(100)` over `.zIndex(99)` outside-click shield with `0.0 pt` vertical layout shift) (`openspec/specs/translucent-header-brand-submenu/spec.md`, archived at `openspec/changes/archive/2026-11-20-010-translucent-header-brand-submenu/`).
- Added descriptive verb-noun `HeaderCommandCatalog` rows with monospaced shortcut badges (`Duplicate Line or Selection` `⌘D`, `Format Markdown Document` `⇧⌘F`, `Format Markdown Section` `⌥⇧⌘F`, `Show/Hide Markdown Preview` `⌘P` defaulting to `false`, `Show/Hide File Compare Diff`, `Keyboard Shortcuts CheatSheet` `⌘/`) and `SwiftEditWorkbenchModel.formatActiveSection()` / `toggleMarkdownPreview()`.
- Extracted single-source `SwiftEditCommands` (`Sources/SwiftEditUI/Views/SwiftEditCommands.swift`) and added `Cmd+P` (`Toggle Markdown Preview`) and `Cmd+Option+Shift+F` (`Format Markdown Section`) to `KeyboardShortcutsCheatSheetCatalog`.

### Changed
- Replaced the nine inline horizontal top-bar buttons in `SwiftEditRootView.toolbarBar` with the `PH.SwiftEdit` brand submenu trigger while keeping Zoom (`-`, `100%`, `+`) and `Light | Dark | Auto` controls isolated and always visible on the right (`[UI-001]`, `[UI-012]`), and removed duplicate `.keyboardShortcut` modifiers from `toolbarBar`.

### Security
- Replaced the system `.printItem` (`Cmd+P`) with in-memory Zero-WebKit Markdown Preview toggling (`SEC-004`, zero print-spooler IPC) and enforced synchronized binary read-only quarantine lockouts (`DATA-003`, `SEC-012`, `UI-008`) across `HeaderCommandCatalog`, `SwiftEditCommands`, and `SwiftEditWorkbenchModel` (`performCommandD`, `saveActiveDocument`, `saveActiveDocumentAsViaPanel`, `formatActiveDocument`, `formatActiveSection`) before any `NSSavePanel` construction.

## [Unreleased] - 2026-11-19 UTC
Branch: feature/FirstStub | Commit: c4340b5

### Added
- Added exhaustive semantic Light/Black/Auto role tokens (`topBarSurface`, `sheetSurface`, `sidebarSurface`, `tabBarSurface`, `tabActiveSurface`, `pinnedTabBadge`, `findBarSurface`, `submenuTranslucentSurface` with `1.0` alpha clamping under `reduceTransparency`/`increasedContrast`, `gutterSurface`, `gutterForeground`, `gutterActiveForeground`, `statusBarSurface`, `statusBarForeground`, `secondaryForeground`, `chromeAccent`, `activeControlFill`, `activeControlForeground`, `badgeSurface`, `hairlineBorder`, `selectionBackground`, `diffInsertedBackground`, `diffRemovedBackground`) and centralized `RGBAColorToken.swiftUIColor` / `nsColor` bridges in `PurpleThemeAndZoom.swift` (`openspec/specs/full-app-semantic-theming-and-window-sync/spec.md`, archived at `openspec/changes/archive/2026-11-19-009-full-app-semantic-theming-and-window-sync/`).
- Added `#if os(macOS)` `@MainActor` `MacOSAppearanceSynchronizer` (`NSApp.appearance` `.aqua`/`.darkAqua`/`nil` synchronization), injectable `systemDarkDetector` reading unmasked `AppleInterfaceStyle` + `DistributedNotificationCenter` `"AppleInterfaceThemeChangedNotification"`, and `O(viewport)` `TextKit2EditorView` scroller/selection/caret live restyling without incrementing `BufferRevision` (`[AR-003]`, `[BC-006]`, `[UI-003]`, `[UI-007]`, `[UI-012]`).
- Added static UI theme token fitness scanner `ArchitectureImportScanner.scanSwiftEditUIThemeTokens` and `scanSwiftEditUIViewsDirectory` in `SwiftEditCore` (`[AR-006]`, `[TEST-006]`).
- Added `Scripts/stamp-info-plist.sh`, Xcode `PBXShellScriptBuildPhase`, and `InfoPlistVersionStamper.synchronizeInfoPlistIfNeeded` so `XcodeApp/Info.plist` (`CFBundleShortVersionString` / `CFBundleVersion`) always stays synchronized with `version.json` during both builds and tests (`[AR-014]`, `[TEST-008]`).

### Changed
- Removed `public let brandGround` from `PurpleThemePalette` (preserving `#0B0614` in `SwiftEditBrandLogoGeometry.groundHex` and `.black` surfaces) and migrated all 12 workspace, gutter, find-bar, preview, diff, status-bar, banner, and modal sheet views to semantic `PurpleThemePalette` tokens (`[UI-001]`, `[UI-002]`, `[UI-009]`).

### Fixed
- Fixed Light-mode `1.10:1` dark-ground leaks across `AboutSheetView`, `KeyboardShortcutsCheatSheetView`, `FindReplaceGoToLineBar`, `LineNumberGutterView`, `toolbarBar`, `sidebarView`, `collapsedSidebarEdgeHandle`, and `statusBar`, and darkened Light-mode `nestedBracketPalette` colors to `>= 4.5:1` on `#FFFFFF` (`[UI-001]`, `[UI-009]`).
- Guarded `SwiftEditRootView.onChange(of: systemColorScheme)` behind `appearanceMode == .auto` so forced Light/Black `.preferredColorScheme` overrides cannot poison subsequent `.auto` restoration (`[UI-003]`).

### Security
- Enforced explicit `RGBAColorToken` foreground/background/border triples verified at `>= 4.5:1` text and `>= 3.0:1` border contrast for Trojan Source BiDi warnings (`CVE-2021-42574`), Binary Quarantine banners (`DATA-003`), Unbalanced Brackets (`#991B1B`/`#FEE2E2` Light, `#FCA5A5`/`#450A0A` Black), and Inert Raw HTML preview blocks (`CWE-451`, `[SEC-004]`, `[SEC-009]`, `[UI-008]`), alongside fail-closed static view token auditing (`scanSwiftEditUIThemeTokens`).

## [Unreleased] - 2026-11-19 UTC
Branch: feature/FirstStub | Commit: 6dbdc90

### Added
- Added `MarkdownSmartNewlineEngine` in `SwiftEditCore` and wired `NSTextViewDelegate` `insertNewline:` interception to continue Markdown unordered bullets (`-`, `*`, `+`), task checkboxes (`- [ ]`), incremented ordered lists (`N.`, `N)`), and blockquotes (`>`) while clearing empty list markers to exit lists and suppressing continuation inside fenced code blocks (`openspec/specs/editor-ux-highlighting-sidebar-pin-tabs-and-about/spec.md`, archived at `openspec/changes/archive/2026-11-19-008-editor-ux-highlighting-sidebar-pin-tabs-and-about/`).
- Added linear `BacktickHighlightScanner` (`inlineCode` and `fencedMultiline` spans) and extended `BracketMatcher` (`BracketPairSpan.nestingDepth`, `BracketBalanceResult.enclosingPairs`) with non-mutating TextKit 2 visual highlighting in `SwiftEditNSTextView` for full-width current-line background (`#161224` Dark / `#F3F0FA` Light), nested depth-colored brackets, active pair emphasis, unbalanced bracket highlights, and inline/multiline backtick spans (`[AR-012]`, `[UI-002]`, `[UI-005]`).
- Added `WorkspaceTabSession` partition-preserving tab reordering (`moveTab`, `moveTabLeft`, `moveTabRight`) wired to drag-and-drop and left/right controls in `EditorTabStrip` (`[BC-008]`).
- Added pure SwiftUI vector `SwiftEditBrandLogoView` (Concept E2 `logo-e2-refined.svg`) beside `PH.SwiftEdit` in the top bar and large inside `AboutSheetView`, added `About PH.SwiftEdit` to the `Help` menu, and added the MIT License link (`AboutSheetDescriptor.officialLicenseURL`) alongside the GitHub repository link (`[AR-014]`, `[UI-001]`).
- Added percentage-only `SidebarLayoutGeometry` (`12%..65%` of container width with draggable proportional divider across displays), manual sidebar `pin`/collapse control with left-edge reopen handle, sidebar typography zoom scaling (`EditorZoomController.sidebarScaledFontSizePoints`), disabled gray binary file entries (`FolderEntryDescriptor.isBinary`), and interactive right-click `New File…`/`New Folder…` name prompts on both sidebar entries and empty sidebar background (`[UI-001]`, `[UI-004]`).

### Changed
- Hid middle top-bar command buttons right of `PH.SwiftEdit` until mouse hover over the top bar area (honoring `Reduce Motion`) while keeping the Concept E2 logo, title, zoom controls, and appearance selector permanently visible (`[UI-001]`, `[UI-011]`).
- Synchronized `XcodeApp/Info.plist` (`CFBundleVersion`) with `version.json` (`0.0.1-alpha3`) and updated `XcodeAppShellAndPackagingFitnessTests` to validate dynamically against `version.json` as the `nbgv` source of truth (`[AR-014]`).

### Fixed
- Replaced the clipped segmented theme `Picker` stuck on `Auto` with an always-visible 3-way `Light | Dark | Auto` pill selector and synchronized `.auto` dynamically with live macOS `@Environment(\.colorScheme)` instead of hardcoded `systemPrefersDark: true` (`[UI-003]`).

### Security
- Enforced symlink confinement prior to bounded `8 KiB` binary probing in `DotfileFolderNavigator.listEntries` (`CWE-22`, `CWE-400`, `[SEC-002]`, `[SEC-003]`), `4096` UTF-16 line caps and binary guards across `BacktickHighlightScanner`, `BracketMatcher`, and `MarkdownSmartNewlineEngine` (`[BC-011]`, `[SEC-012]`), single-segment `SidebarItemNameValidator` validation on interactive right-click creation prompts, and `https`-only host validation with explicit confirmation on both GitHub repository and MIT License links in `AboutSheetDescriptor` (`[SEC-004]`, `[UI-008]`).

## [Unreleased] - 2026-11-19 UTC
Branch: feature/FirstStub | Commit: ec1cac8

### Added
- Implemented the minimalist `SwiftEditUI` workspace layout (`isLeftSidebarCollapsed = true` default, automatic expansion on `Open Folder` / `Open All Files in Folder`, right-column `EditorTabStrip`, left 1-based `LineNumberGutterView`, and live `Line`/`Column`/`Character count`/`UTF-8`/`LF|CRLF|CR` status bar) (`openspec/specs/ui-minimal-layout-gutter-menus-cheatsheet-and-sidebar-actions/spec.md` and `openspec/specs/swifteditui-purple-zed-layout-textkit2-and-appicons/spec.md`, archived at `openspec/changes/archive/2026-11-19-007-ui-minimal-layout-gutter-menus-cheatsheet-and-sidebar-actions/`).
- Added left-sidebar `...` parent-folder navigation (`DotfileFolderNavigator.resolveParentDirectory` and `SwiftEditWorkbenchModel.navigateToParentFolder`) ascending one directory level whenever not at `"/"` and user permissions permit reading the parent folder (`[BC-007]`, `[DATA-007]`, `[UI-001]`).
- Added `FindReplaceGoToLineBar` (`Cmd+F` Find, `Cmd+H` Find & Replace, `Cmd+G` Go to Line), 3-way `LineEnding` switching (`DocumentSession.setLineEnding`), 10-entry MRU `Open Recent` menu integration, `> 50`-file batch-open confirmation, and `Save / Don't Save / Cancel` prompts on dirty tab close (`Cmd+W`) and application termination (`Cmd+Q`).
- Added `@FocusedValue` `SwiftEditCommands` (`File`, `Edit`, `View`, `Help`, `About`) in `XcodeApp/SwiftEditApp.swift`, graphical `KeyboardShortcutsCheatSheetView` (`KeyboardShortcutsCheatSheetCatalog`), `AboutSheetView` (`AboutSheetDescriptor` reading `version.json` / `Info.plist`), and all 11 sidebar CRUD/Cut-Copy-Paste/Trash and `Finder`/`iTerm2`/`Terminal.app` actions via `DesktopWorkspaceIntegrating` (`MacOSWorkspaceAdapter`).

### Security
- Enforced symlink parent-escape blocking and balanced security-scoped resource bracketing on `...` parent-folder navigation (`DomainError.securityScopeViolation`, `CWE-22`, `CWE-59`, `[SEC-002]`, `[SEC-003]`).
- Enforced directory-only `NSWorkspace` terminal handoff (`DesktopWorkspaceValidator.resolveTerminalLaunch` resolving selected files such as `.command`/`.sh` strictly to their verified parent directory, allowlisting only `com.googlecode.iterm2` and `com.apple.Terminal` with zero subprocesses, `CWE-78`) and HTTPS-only `AboutSheetDescriptor` repository link confirmation (`[SEC-004]`, `[UI-008]`).

## [Unreleased] - 2026-11-19 UTC
Branch: feature/FirstStub | Commit: f6f700a

### Added
- Extended `LineEnding` in `DocumentCore` with Classic Mac `CR` (`\r`) using Unicode scalar scanning (`crlf > cr > lf` precedence) for byte-exact `LF`/`CRLF`/`CR` round-trips (`openspec/specs/document-core-and-spm-scaffold/spec.md`, archived at `openspec/changes/archive/2026-11-19-006-core-cr-lineending-mru-batch-search-and-sidebar-fs/`).
- Implemented `CursorMetricsCalculator` (`line`, UTF-16 `column`, Unicode scalar `characterCount`), `RecentFilesStore` (10-entry path-deduplicated MRU list with `SecurityScopedBookmarkCoding` and `clear()`), `ShallowFolderBatchLoader` (first-level regular non-binary files, `> 50` confirmation gate, `256 MiB` batch cap), `DocumentSearchEngine` (`find`, `replaceAll`, `goToLine` with literal-only matching), and `WorkspaceTabSession.applyRename`/`applyTrash` (`openspec/specs/core-cr-lineending-mru-batch-search-and-sidebar-fs/spec.md`).
- Extended `FileSystemProviding` (`LocalFileSystemAdapter`, `InMemoryFileSystemFake`) with confined sidebar `createDirectory`, `createFile`, `renameItem`, `pasteItem` (`cut`/`copy` with non-overwriting `copy` / `copy N` suffixes), and `trashItem` via `ItemTrashing` (`FileManager.trashItem`).

### Security
- Enforced single-segment `SidebarItemNameValidator` checks (rejecting `.`, `..`, `/`, `:`, NUL/control bytes, BiDi overrides, and `> 255` UTF-8 bytes), `resolvingSymlinksInPath()` confinement, scope-root mutation refusal, symlink-free `1000`-item / `256 MiB` copy pre-scans, and Trash-only deletion detaching dirty tabs without losing unsaved edits (`[SEC-002]`, `[SEC-003]`, `[SEC-012]`).
- Enforced `RecentFilesStore` binary-file exclusion, balanced `startAccessing`/`defer stopAccessing` bookmark resolution with path-parity checks and fail-closed `<= 1 MiB` decoding, `ShallowFolderBatchLoader` escaping-symlink abort, and `DocumentSearchEngine` `1024`-unit query / `100,000`-match caps (`[BC-011]`, `[SEC-011]`, `[SEC-012]`).

## [Unreleased] - 2026-11-18 UTC
Branch: feature/FirstStub | Commit: a227d9a

### Added
- Amended `openspec/Constitution.md` (`v1.2.0` -> `v1.3.0`, `MINOR`) and area micro-files (`UI-001`, `DATA-004`, `SEC-004`) for default-collapsed left sidebar (`Open Folder` auto-expand), right-column `EditorTabStrip`, left 1-based `LineNumberGutterView`, bottom-right `Ln`/`Col`/`Chars`/`UTF-8`/`LF|CRLF|CR` status bar, 3-way `LF`/`CRLF`/`CR` line-ending preservation, and `10`-entry deduplicated MRU bookmarks (`openspec/specs/constitution-v1-3-governance-and-fitness/spec.md`, archived at `openspec/changes/archive/2026-11-18-005-constitution-v1-3-lineending-cr-and-workspace-handoff/`).
- Added pure `Foundation` `ConstitutionGovernanceValidator` in `SwiftEditCore` and `ConstitutionFitnessTests` (`Swift Testing`) enforcing SemVer `1.3.0`, Bare-Bones line caps (`<= 45` / `<= 25` / `<= 40` lines, zero blockquotes), and `v1.3.0` rule invariants (`[SDD-004..009]`, `[TEST-006]`).
- Implemented `SwiftEditUI` Concept E2 Purple (`Viola`: `#0B0614`, `#7C3AED`, `#A78BFA`, `#C4B5FD`) chrome palette (`PurpleThemePalette`, `RGBAColorToken` with WCAG 2.2 `21:1` `#FFFFFF`/`#000000` inverted editor canvas), `50%..300%` `EditorZoomController`, and `@MainActor @Observable` `WorkspaceEditorCoordinator` / `TextKit2BufferAdapter` (`NSTextContentStorage` scoped `performEditingTransaction`) + `DiffPaneCoordinator` (`SideBySideDiffRow`) (`openspec/specs/swifteditui-purple-zed-layout-textkit2-and-appicons/spec.md`, archived at `openspec/changes/archive/2026-11-18-004-swifteditui-purple-zed-layout-textkit2-and-appicons/`).
- Added `XcodeApp/` bundle resources (`Assets.xcassets/AppIcon.appiconset` 10 macOS PNGs, `iOSAssets.xcassets/AppIcon.appiconset` 8 iOS PNGs, `PH.SwiftEdit.macOS.entitlements`, `PH.SwiftEdit.iOS.entitlements`, `Info.plist`) alongside `EntitlementsFitnessValidator` and `InfoPlistVersionStamper` (`0.0.1-alpha1` from `version.json`) (`[AR-001]`, `[AR-014]`, `[TEST-007]`, `[TEST-008]`).
- Implemented `WorkspaceTabSession` (`TabDescriptor`) in `SwiftEditCore` with pinned-first tab ordering, active tab fallback, and pinned-tab close protection (`DomainError.pinnedTabCloseForbidden`, `DomainError.tabNotFound`) (`openspec/specs/notepadpp-tabs-session-recovery-and-dotfiles/spec.md`, archived at `openspec/changes/archive/2026-11-18-003-notepadpp-tabs-session-recovery-and-dotfiles/`).
- Implemented `SessionRecoveryStore` (`SessionRecoveryManifest`, `RecoveredDocumentSnapshot`) for atomic `session-manifest.json` and `<UUID>.recovery` persistence with immediate unlink on tab closure and deterministic startup orphan garbage collection (`[DATA-005]`, `[DATA-006]`).
- Implemented `DotfileFolderNavigator` (`SecurityScopedResourceAccessing`, `FolderEntryDescriptor`) for shallow directory enumeration including hidden dotfiles (`.env`, `.gitignore`) sorted directories-first, alongside `EditorPreferencesStore` (`AppearanceMode`, `50%..300%` clamped zoom) on isolated `UserDefaults` suites (`[DATA-007]`, `[DATA-008]`).
- Implemented `MarkdownLintAndFormatEngine` (`lint`, `formatDocument`, `formatSection`) using `swiftlang/swift-markdown` 100% offline in `SwiftEditCore` to detect `missingHeadingSpace`, `emptyLinkTarget`, `unsafeLinkScheme`, and `unbalancedFencedCodeBlock` and emit `TextEdit` batches preserving fenced code blocks (`openspec/specs/markdown-lint-format-bracket-and-diff/spec.md`, archived at `openspec/changes/archive/2026-11-18-002-markdown-lint-format-bracket-and-diff/`).
- Added atomic `DocumentSession.applyTextEdits(_:expectedRevision:)` advancing `BufferRevision` once per batch (`DomainEvent.formatBatchApplied`) and rejecting stale revisions (`DomainError.staleBufferRevision`) or overlapping/out-of-bounds ranges (`DomainError.invalidTextRange`) without buffer mutation (`[BC-003]`, `[BC-004]`).
- Implemented `SearchDiffAndBracketEngine.evaluateBrackets(in:caretLocation:)` for nested `()`, `{}`, and `[]` matching, active caret pair resolution, and unbalanced delimiter reporting, alongside `computeMyersDiff(lhs:rhs:clock:)` for stateless line-level Myers shortest-edit-script diffs (`DiffHunk`, `FileCompareDiffResult`) (`[AR-012]`, `[BC-006]`).

### Security
- Enforced `SDD-007`/`SDD-009` active security-floor validation, `resolvingSymlinksInPath()` confinement inside `openspec/`, and `SEC-004` (`CWE-78`) offline zero-socket, zero-subprocess, and directory-only `NSWorkspace` Terminal (`com.googlecode.iterm2`, `com.apple.Terminal`) / `Finder` invariants in `ConstitutionGovernanceValidator` (`[SEC-003]`, `[SEC-004]`, `[SDD-007]`).
- Enforced UI-level binary read-only lockout (`canSave`/`canFormat`/`canPinTab == false`), Unicode Trojan Source bidirectional scalar badges (`U+202A..U+202E`, `U+2066..U+2069`, `U+061C`, `CWE-1007`), inert plain-text HTML Markdown preview projection (`isInertPlainTextHTML == true`), external URI confirmation (`https`/`http`/`mailto` only), and App Sandbox least-privilege `.entitlements` validation (`EntitlementsFitnessValidator`) (`[SEC-001]`, `[SEC-004]`, `[SEC-008]`, `[UI-006]`, `[UI-008]`).
- Enforced `0700`/`0600` POSIX permissions, iOS `FileProtectionType.complete`, `isExcludedFromBackup = true`, `64 MiB` (`67_108_864` bytes) aggregate quota (`DomainError.sessionRecoveryQuotaExceeded`), binary buffer non-retention (`DomainError.binaryFileSaveForbidden`), and symlink rejection across `WorkspaceTabSession` and `SessionRecoveryStore` (`[BC-008]`, `[DATA-003]`, `[SEC-007]`, `[SEC-011]`).
- Enforced balanced `startAccessing`/`defer { stopAccessing }` security-scoped resource bracketing and `resolvingSymlinksInPath()` confinement (`DomainError.securityScopeViolation`, `CWE-22`) in `DotfileFolderNavigator` (`[SEC-002]`, `[SEC-003]`, `[SEC-012]`).
- Enforced Markdown link URI scheme allowlisting (`https`, `http`, `mailto`, relative/fragment paths) flagging `javascript:`, `file:`, and `data:` links as `.unsafeLinkScheme`, iterative `128`-level AST depth caps, and `250 ms` `ElapsedTimeProviding` cooperative deadlines returning `.degradedOrTimedOut` (`[AR-013]`, `[BC-011]`, `[SEC-004]`, `[SEC-012]`).
- Enforced `4096` UTF-16 code-unit per-line caps in `evaluateBrackets`, `10 MiB` (`10_485_760` UTF-8 bytes) and `500 ms` cooperative deadlines in `computeMyersDiff`, and fail-closed binary/degraded snapshot rejection across both engines (`[BC-011]`, `[SEC-012]`).

## [Unreleased] - 2026-11-17 UTC
Branch: feature/FirstStub | Commit: bca0e90

### Added
- Scaffolded cross-platform Swift 6 `Package.swift` (`.macOS(.v26)`, `.iOS(.v26)`, `-strict-concurrency=complete`) declaring `SwiftEditCore` (`swiftlang/swift-markdown` `0.9.0`), `SwiftEditUI` (`#if os(macOS)` / `#if os(iOS)`), and `SwiftEditTests` (`Swift Testing`), alongside `ArchitectureImportScanner` and `PackageManifestDumpValidator` (`openspec/specs/document-core-and-spm-scaffold/spec.md`, archived at `openspec/changes/archive/2026-11-17-001-swifteditcore-document-and-binary-guard/`).
- Implemented `DocumentCore` (`DocumentSession`, `DocumentLoader`, `DocumentCodec`, `FileSystemProviding`, `LocalFileSystemAdapter`, `InMemoryFileSystemFake`) with lossless `UTF-8`/`UTF-8 BOM`/`UTF-16LE BOM`/`UTF-16BE BOM` and `LF`/`CRLF` round-trip encoding, `10 MiB` plain-text degraded mode, and deterministic `Cmd+D` (`duplicateLineOrSelection`) line and selection duplication (`[AR-012]`, `[BC-003]`, `[DATA-004]`).
- Promoted Concept E2 brand icons (`logo-e2-refined.svg`, `logo-e2-refined-512.png`), macOS (`10` PNGs `16..1024 px`) and iOS (`8` PNGs across `9` slots `40..1024 px`) `AppIcon.appiconset` catalogs, minimal Purple (`Viola`) chrome and inverted `#FFFFFF`/`#000000` editor canvas specification (`color-schemes-and-zed-layout.md`), and three UI preview mockups to `docs/design/` (`openspec/specs/design-assets-promotion/spec.md`, archived at `openspec/changes/archive/2026-11-17-000-promote-design-and-app-icons-to-docs/`).
- Updated root `README.md` with relative links to `docs/design/color-schemes-and-zed-layout.md`, `docs/design/assets/app-icons-riepilogo.md`, and `openspec/Constitution.md`.
- Added pure Swift 6 CLI asset verifier and 14-test `--self-test` harness (`Scripts/verify-design-assets.swift`) using `Foundation`, `ImageIO`, and `CoreGraphics` to validate file completeness, brand tokens, `Contents.json` slots, and PNG pixel dimensions (`[AR-001]`, `[UI-001]`, `[TEST-007]`).
- Configured Nerdbank.GitVersioning (`version.json` at `0.0.0`, `feature/FirstStub` `0.0.1-alpha1`) and ratified the Bare-Bones `openspec/Constitution.md` (`v1.2.0`) alongside the `swift-macos-expert` agent profile (`e2af960`, `9008090`, `0a74b1f`).

### Security
- Enforced pre-allocation `64 MiB` ceiling (`DomainError.fileTooLarge`), `8 KiB` `0x00` NUL binary-file quarantine (`isBinaryReadOnly`, `1 MiB` inspection preview cap, `DomainError.binaryFileSaveForbidden` on edits/`Cmd+D`/saves), strict UTF-8/UTF-16 decoding (`DomainError.unsupportedEncoding`), and `resolvingSymlinksInPath()` workspace scope confinement (`DomainError.securityScopeViolation`, `CWE-22`) in `DocumentCore` (`[DATA-002]`, `[DATA-003]`, `[SEC-003]`, `[SEC-011]`, `[SEC-012]`).
- Scrubbed workstation-local `file://` and `/Users/` URIs (`CWE-200`) from promoted documentation and enforced symlink/parent-traversal confinement inside `docs/design/` (`CWE-22`, `[SEC-003]`, `[SEC-005]`).
- Enforced SVG active-content rejection (`<script>`, `<foreignObject>`, `javascript:`, `<!ENTITY`, `CWE-79`/`CWE-611`), `16 MiB` per-asset size caps (`CWE-400`), and platform alpha-channel invariants (`hasAlpha == false` on iOS App Store icons for `ITMS-90717`, `hasAlpha == true` on macOS icons).
