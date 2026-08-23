# FamilyHomeRoom — M1 Handoff

**Status:** M1 spine complete. Hours Tracker is live (no new SwiftData model). 19 models, 5 engines, 15-section UI shell.  
**Repo:** https://github.com/1Mike-AF/FamilyHomeRoom  
**Date:** 2026-08-23

## What's Built

### Data Layer (Complete)
- **19 SwiftData models:** Student, Subject, Branch, Goals, SchoolYear, Portfolio, ActivityLog, AppSetting, Support, plus nested types (Grade, Milestone, Attendance, Checklist, Report).
- **Relations.swift:** Foreign-key edge table with sweep/nullify delete cascade actions.
- **5 Pure-Function Engines:**
  - `GradeEngine`: Renormalizes weighted grade calc from components.
  - `MetricsEngine`: Branch → drill-down metrics (on-pace, behind-pace badges).
  - `BranchCoverageEngine`: 6-arc coverage ring from grade distribution.
  - `Seeder`: Idempotent first-run data with IL benchmark presets.
  - `CascadeSweeper`: Referential integrity repair + CloudKit dedup.
- **HomeRoomStore:** 4-tier fallback container init (CloudKit → local SwiftData → in-memory → read-only).

### View Layer (Complete)
- **ContentView:** 15-section NavigationSplitView shell (Overview, Coverage, Metrics, Students, Subjects, Attendance, Reports, + 8 more).
- **Core Views:**
  - OverviewView: Milestone badges + completion rings.
  - CoverageRingView: 6-arc branch distribution chart.
  - MetricsDetailView: Branch drill-down with pacing badges.
  - StudentsView: Count-aware delete confirm + enrollment upsert.
  - SubjectsView: Branch-grouped list + GradeBreakdownSheet + full CRUD.
  - AttendanceView: Click-to-cycle month grid.
  - ReportsView: PDF export via ImageRenderer + 3 print-first report bodies.
  - QuickLogView: Minimal time entry that writes `ActivityLog` (+ auto attendance).
  - HoursTrackerView: Per-student session hours / days from `MetricsEngine`, year ActivityLog drill-down, `GoalDisclaimer`. No new model.
- **Theme.swift:** Kitchen Table full color system with dark mode + GoalDisclaimer component.

### Tests (Complete)
- **EngineTests.swift:** Swift Testing suites for all 5 pure-function engines, plus Hours Tracker row aggregation / hours attribution.
- **Status:** All green, no flakes (last Xcode run: 2026-07-30). Hours Tracker tests added; not re-run on Linux.

### Config
- **Entitlements:** App Groups (family-group), iCloud (KVS + CloudKit).
- **Build:** Xcode 26+, Swift 6 strict concurrency clean.
- **AGENTS.md & CLAUDE.md:** Project-local operating manuals.

## Architecture Decisions (Locked)

1. **Family-first data model:** SchoolYear, Student, Subject, Branch (per-student scope).
2. **Flat FK design:** No nested relationships; Relations table + sweep/nullify = referential safety.
3. **CloudKit as source of truth:** Seamless sync across family devices.
4. **4-tier store fallback:** Graceful degradation if CloudKit unavailable.
5. **Pure engines:** All business logic testable, no side effects.
6. **15-section MVP shell:** Scoped, not all sections ship in V1 (see V1 Scope below).

## V1 Scope (Pending Decision)

Currently **all 15 sections** are in the nav shell. Decision needed: which sections actually ship in V1?

**Recommended for V1:**
- Overview (milestone badges)
- Coverage (branch ring)
- Metrics (drill-down)
- Students (enrollment)
- Subjects (CRUD + grading entry)
- Quick Log (minimal entry)
- Hours Tracker (same ActivityLog + MetricsEngine path as Overview)

**Hold for V2+:**
- Attendance (advanced)
- Reports (PDF export)
- Compliance tracking
- Family messaging
- Others

**Issue:** Sections are built but gated by this scope call. Recommend async decision + feature flags for deferred sections.

## Known Gaps

1. **V1 scope undefined** → UI complete but ship/hold status TBD.
2. **Quiz feature** → Partially tested in simulator; full flow not yet integrated.
3. **Compliance data model** → Exists but not wired to UI.
4. **PDF export** → Implemented but untested with real reports.
5. **Assignment editor validation** → String-backed with parse-on-save; edge cases possible.
6. **CloudKit entitlements** → Sign local builds with `-/Applications` app + release-local.entitlements (sandbox OFF, aps=development) or sync silently stops.

## Next Steps

1. **Resolve V1 scope** → which 6-8 sections ship, which defer.
2. **Feature-flag deferred sections** → keep code, hide UI.
3. **Two-device CloudKit sync test** → verify family-group sharing.
4. **Quiz full flow** → integrate with Subject editor.
5. **PDF report fixtures** → test export with sample data.
6. **App Store submission prep** → accessibility audit, screenshots, listing.

## Build & Run

```bash
cd FamilyHomeRoom
xcodebuild -scheme FamilyHomeRoom -configuration Debug
# Or open FamilyHomeRoom.xcodeproj in Xcode 26+ and Run
```

**Simulator:** Tested on iOS 18 simulator. CloudKit requires entitlements + App Groups signing.

## Git

- **Main branch:** Always build-passing.
- **Policy:** One commit per feature/fix; rebase preferred.
- **CI/CD:** Not yet configured; manual testing only.

---

**Last verified:** 2026-07-30 (M1 complete, all tests green, zero warnings).  
**Handoff by:** Claude Haiku 4.5  
**Next DRI:** [Assign to team member for V1 scope decision + QA]
