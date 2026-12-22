# Proposal: Fitness test-support target and size report

## Why
Architecture and packaging fitness code (`Sources/SwiftEditCore/ArchitectureFitness/*`, `Sources/SwiftEditUI/Packaging/XcodePackagingFitness.swift`, ~2.8 kLOC) ships inside production libraries although only `Tests/SwiftEditTests` uses it. Shrinking the app (reasoning `005_plugin-manager-and-app-slimming`, ADR-07) needs this code out of shipped targets and a repeatable way to measure bundle weight, because Release already uses `-Osize`, WMO, thin LTO and dead-strip and gains cannot be assumed.

## What Changes
- Add test-only target `SwiftEditFitness` (`Tests/SwiftEditFitness`, depends on `SwiftEditCore`) and move the 8 fitness files there with unchanged symbol names.
- Update fitness test suites to `import SwiftEditFitness`; fitness scanners now also assert shipped targets contain no fitness types.
- Amend `AR-001` (constitution 1.10.0 MINOR) to list `SwiftEditFitness` as test-only.
- Add `Scripts/size-report.sh`: Release link map, per-module `__TEXT`, resources, delta against the previous `build/<version>/SwiftEdit.app`, output in `.tmp/output/`.
- Add `Scripts/size-baseline.json` and a local-only size budget test (executable ≤ baseline + 2%) gated by `SWIFTEDIT_RELEASE_PIPELINE`.

## Capabilities
- ADDED: `app-size-budget-and-fitness-isolation`.

## Impact
- `Package.swift`, `Sources/SwiftEditCore/ArchitectureFitness/` (removed), `Sources/SwiftEditUI/Packaging/` (removed), new `Tests/SwiftEditFitness/`, ~11 test files (import line), `Tests/SwiftEditTests/ReleasePipelineTestGate.swift` and `CIGateFitness.swift` (local-only list), `Scripts/`, constitution `01-architecture/module-topology.md`.
- No user-visible behaviour change; measured size delta recorded in the change notes and `CHANGELOG.md`.

## Security Impact
- Smaller shipped surface: filesystem-walking scanners leave the app binary.
- Script is local-only, no network, writes only under `.tmp/output/`.

## Metadata
- Owner: Paolo Innocenti
- Domain: apple-swift-macos, app-size-engineering
- Reviewer: cyber-security-expert
- Branch: main (implement on feature/fitness-test-support-and-size-report) (implemented: main)
- Manual-Steps: none
- Modifies-Specs: none
- Constitutional-Rules: [AR-001, AR-002, AR-005, TEST-001, TEST-006, TEST-008, SDD-001, SDD-006]
- Amends-Constitution: AR-001 (MINOR)

## Prerequisites
- Human approval of the 1.10.0 amendment: given by the owner in reasoning `005_plugin-manager-and-app-slimming` (TOPIC-05 review and final validation, 2026-12-22) and Phase 2 confirmation of this change.
- Brief: `openspec/briefs/brief-fitness-test-support-and-size-report.md`.
