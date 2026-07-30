# Project Repository Instructions

Before changing this repository, read:

1. The Cowork OS root `AGENTS.md`.
2. `10 Projects/Family HomeRoom/_Project.md`.
3. Active project decisions in `80 Decisions/` (start with `2026-07-30 Family HomeRoom scope and architecture.md`).
4. This repository's current code, tests, and implementation documentation.

Cowork OS owns intent, status, and decisions. The repository owns implementation truth. Flag conflicts before changing product intent.

## Invariants

- **Flat models, no `@Relationship`.** Associations are `UUID` foreign keys; joins are dictionary lookups over fetched arrays. Every FK edge is declared in `FamilyHomeRoom/Utilities/Relations.swift`; deleting a parent goes through `CascadeSweeper`. Never force-unwrap across an FK — every join tolerates a missing parent.
- **CloudKit-safe schema, forever.** Every non-optional stored property has a default. Additive-only changes, annotated `// (additive, CloudKit-safe)`. No `@Attribute(.unique)` (incompatible with CloudKit) — uniqueness is deterministic keys (`dayKey`, settings `key`) plus launch-time dedup keeping newest `updatedAt`.
- **No stored counters.** Every count is derived; CloudKit last-write-wins silently loses concurrent increments.
- **`dayKey: String` ("YYYY-MM-DD") is the authoritative day identity** on dated rows; `date` is display/sort only.
- **Settings reads go through `AppSetting.latest(_:in:)`**, never `first(where:)` — CloudKit can duplicate rows.
- **Engines are pure functions** (`BranchCoverageEngine`, `GradeEngine`) over value snapshots — no `ModelContext`, testable without a container.
- **Compliance honesty:** hour/day targets are the user's own goals (`MetricGoal.disclaimerKey == "user_goal"`). Never render a target as an Illinois legal requirement; the only mandate is the six branches (105 ILCS 5/27-1).
- **Support Services is a privacy boundary.** `SupportSession`/`SupportProvider` never appear in the dashboard feed, widgets, Spotlight donation, or any export unless explicitly opted in that session; `clinicalNotes` never exports by default and the include toggle resets every launch.
- One shared `ModelContainer` (`HomeRoomStore.shared`) with CloudKit `.automatic` and a local-only fallback; nothing opens a second container.
- Design is its own theme (see `DESIGN.md` when created) — never TCC's Cyber Neon or the vault's amber terminal.

## Build And Verification

- Build: `xcodebuild -project FamilyHomeRoom.xcodeproj -scheme FamilyHomeRoom -destination 'platform=macOS' build`
- Tests: `xcodebuild -project FamilyHomeRoom.xcodeproj -scheme FamilyHomeRoom -destination 'platform=macOS' test`
- User-flow check: run the app; add a student, mark today's attendance, log a graded assignment, confirm the Overview coverage ring moves and each report prints to PDF.
- M1 gate before M2: two-device CloudKit test (log on Mac → appears on iPad; delete a Student on one device → sweeper leaves no orphans on the other).

## Handoff

- Work only in `Cowork OS/Developer/FamilyHomeRoom/` unless Mike explicitly says otherwise.
- Do not sync backups or push remotes until the milestone is approved.
- After meaningful work, update the matching `_Project.md`; create a decision note only for a durable choice.
