---
name: "app-size-engineering"
domain_family: "macOS app bundle weight measurement and feature extraction criteria"
version: "1.0.0"
source_briefs:
  - "reasoning/005_plugin-manager-and-app-slimming/brief/topic-05-domain-expert-brief.md"
---

# app-size-engineering

## Purpose
Guards the weight of `SwiftEdit.app`. Consulted for any change that adds a dependency, adds bundled resources, or proposes to move a feature into a plugin, an asset pack or a test-only target.

## Invariants and Constraints
- Release is already `-Osize`, whole-module, thin LTO and dead-strip (`Scripts/build-app.sh`); never claim a size gain without a measured Release build.
- Measure with the Release link map (`-Xlinker -map`) and `size -m`: per-module `__TEXT`, plus bundle resources; compare with the previous `build/<version>/SwiftEdit.app`.
- Baseline 0.1.11: app 9.2 MB, executable 8.1 MB (`__text` 5.4 MB), helper 136 KB, OpenDyslexic fonts 760 KB. Largest dependency: SwiftTerm.
- Code used only by tests (`ArchitectureFitness`, packaging fitness) belongs in a test-support target, never in a shipped library.

## Plugin extraction criteria (out-of-process model)
| Criterion | GO | NO-GO |
|---|---|---|
| UI | Expressible with the host declarative nodes | Needs a native NSView (terminal, diagram canvas) |
| Call frequency | On user command or commit | Per keystroke / per render (lint, highlighting, live preview) |
| Data | Own data folder via storage broker | Needs the live document model |
| Assets only | Asset pack (`kind: assets`) | — |

## TDD Criteria
- [RED] A size-budget check in the local suite fails when the executable grows beyond the recorded baseline plus tolerance.
- [GREEN] The change records the new baseline with its measured delta.
- Size checks run locally only (`Scripts/test-local.sh`), never in GitHub CI.
