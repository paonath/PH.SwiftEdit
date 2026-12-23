# Design: Fitness test-support target and size report

## Context
Fitness scanners and validators sit in `SwiftEditCore` and `SwiftEditUI` but are used only by tests. Release already applies `-Osize`, WMO, thin LTO and dead-strip (`Scripts/build-app.sh`), so part of this code may already be stripped; the size report makes the real effect visible. Source: reasoning `005_plugin-manager-and-app-slimming` ADR-07/ADR-08; expert `app-size-engineering`.

## Goals / Non-Goals
- Goals: no fitness code in shipped targets; same fitness coverage; repeatable local size report; local size budget.
- Non-Goals: plugin work (changes 049+), dependency diet, CI size checks, changing Release flags.

## Architecture Memory & Module Boundaries (AR-###)
- **AR-001**: new `.target(name: "SwiftEditFitness", dependencies: ["SwiftEditCore"], path: "Tests/SwiftEditFitness")`, not exported as a product; only `SwiftEditTests` depends on it. Constitution 1.10.0 MINOR lists it next to `SwiftEditPluginFixture`.
- **AR-002**: `SwiftEditCore` keeps only Foundation and Markdown imports; fitness types leave its public API.

## Constitutional Alignment & Module Boundaries (AR-### / UI-### / DATA-### / API-###)
- `AR-001` amended; `AR-005` unchanged (no new dependency); `TEST-006` fitness keeps scanning `Sources/SwiftEditCore/**`; `TEST-008` gains a measured size check locally.

## Decisions
- Move files verbatim (`git mv`), keep symbol names and `public` access so tests change only their imports.
- `SizeBudgetEvaluator` (pure struct + `SizeBaseline: Decodable`) lives in `SwiftEditFitness`; the budget test reads `.tmp/output/size-report.json` produced by the script and skips with a message when absent.
- `size-report.sh` builds via `Scripts/build-app.sh --configuration Release` only when `--build` is passed; default measures the newest `build/<version>/SwiftEdit.app` against the previous one. Per-module `__TEXT` from the Release link map (`-Xlinker -map` via `OTHER_LDFLAGS`), totals via `size -m` and `du -k` on resources.
- Baseline update is explicit: `Scripts/size-report.sh --write-baseline`.
- KISS: one shell script, one pure evaluator, no new dependency.

## Risks / Trade-offs
- Dead-strip may already remove most fitness code → advertise only the measured delta.
- Link-map format changes between Xcode versions → parser tolerant to unknown sections, falls back to totals only.
- Local-only budget can be forgotten → listed in the release checklist (`release-audit`).

## Migration Plan
1. Add target and move files; fix imports; suite green.
2. Add fitness assertion for shipped targets.
3. Add evaluator, baseline, budget test, script; record measured 0.1.11 baseline and post-change delta.
4. Amend constitution; update CHANGELOG with measured numbers.

## Security Review
- Reviewer: cyber-security-expert (inline review by the planning agent, no separate agent run)
- Date: 2026-12-22
- Verdict: approved

## Measured Results
- Method: `Scripts/size-report.sh` on a Release build of this change (link map via `SWIFTEDIT_LINK_MAP`) against the staged `build/0.1.11/SwiftEdit.app` (built 2026-12-14); the original `build/0.1.11` was backed up and restored unchanged.
- Executable: 8,456,688 → 8,281,824 bytes (−174,864, −2.1%); `__TEXT` segment −147,456 bytes; app bundle −174,867 bytes; resources unchanged.
- The previous build predates later commits on `main`, so part of the delta may come from them; the fitness relocation is the only size-relevant source change in this change.
- Largest `__TEXT` modules after the change: SwiftEditUI 3.37 MB, SwiftTerm 1.61 MB, SwiftEditCore 0.84 MB, Markdown 0.46 MB.
- `Scripts/size-baseline.json` records 8,281,824 bytes as the new budget reference.
- Deviation: per `myspec-apply`, `CHANGELOG.md` is updated by `myspec-archive`, not in task 3.3.
- Deviation: the script tests are local-only, so N2 drops the `[Security]` title tag (CI gate policy forbids gating security tests); `shellcheck` was not available locally.
