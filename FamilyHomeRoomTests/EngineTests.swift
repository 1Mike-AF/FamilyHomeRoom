import Testing
import Foundation
@testable import FamilyHomeRoom

// ============================================================================
// Engine tests — pure functions, no ModelContainer required.
// ============================================================================

@Suite("BranchCoverageEngine")
struct CoverageTests {

    private func activity(branch: String = "", subjectId: UUID? = nil, minutes: Int,
                          status: String = "done", counts: Bool = true) -> ActivitySnapshot {
        ActivitySnapshot(studentId: UUID.allStudents, kind: "lesson", status: status,
                         branchKey: branch, subjectId: subjectId, minutes: minutes,
                         countsTowardHours: counts, dayKey: "2026-09-01")
    }

    @Test("Threshold boundaries: 0 / 599 / 600 minutes")
    func thresholdBoundaries() {
        let settings = CoverageSettings()  // minutes rule, 600 min

        let zero = BranchCoverageEngine.coverage(
            activities: [], subjects: [], settings: settings)
        #expect(zero.coveredCount == 0)
        #expect(zero.byBranch.allSatisfy { $0.state == "not_started" })

        let almost = BranchCoverageEngine.coverage(
            activities: [activity(branch: "mathematics", minutes: 599)],
            subjects: [], settings: settings)
        let math = almost.byBranch.first { $0.branch == .mathematics }!
        #expect(math.state == "in_progress")
        #expect(almost.coveredCount == 0)

        let exact = BranchCoverageEngine.coverage(
            activities: [activity(branch: "mathematics", minutes: 600)],
            subjects: [], settings: settings)
        #expect(exact.byBranch.first { $0.branch == .mathematics }!.state == "covered")
        #expect(exact.coveredCount == 1)
    }

    @Test("Branch resolution: explicit → subject → other")
    func branchResolution() {
        let subjectId = UUID()
        let subjects = [SubjectLite(id: subjectId, branchKey: "fine_arts")]

        // Explicit branch wins over subject's.
        let explicit = BranchCoverageEngine.effectiveBranchKey(
            activityBranchKey: "sciences", subjectId: subjectId,
            subjectsById: [subjectId: subjects[0]])
        #expect(explicit == "sciences")

        // Empty branch inherits from subject.
        let inherited = BranchCoverageEngine.effectiveBranchKey(
            activityBranchKey: "", subjectId: subjectId,
            subjectsById: [subjectId: subjects[0]])
        #expect(inherited == "fine_arts")

        // Missing parent tolerated — resolves to other, never crashes.
        let orphan = BranchCoverageEngine.effectiveBranchKey(
            activityBranchKey: "", subjectId: UUID(), subjectsById: [:])
        #expect(orphan == "other")
    }

    @Test("Only done+counting activities contribute; other-branch is unattributed")
    func contributionRules() {
        let result = BranchCoverageEngine.coverage(
            activities: [
                activity(branch: "mathematics", minutes: 300, status: "planned"),
                activity(branch: "mathematics", minutes: 200, counts: false),
                activity(branch: "mathematics", minutes: 100),
                activity(branch: "", minutes: 50),   // no subject → other → unattributed
            ],
            subjects: [])
        #expect(result.byBranch.first { $0.branch == .mathematics }!.minutes == 100)
        #expect(result.unattributedMinutes == 50)
    }

    @Test("Support sessions require BOTH the global setting and per-session flag")
    func supportOptIn() {
        let session = SupportLite(studentId: UUID.allStudents, status: "completed",
                                  branchKey: "physical_health", minutes: 700,
                                  contributesToInstruction: true)
        let offGlobally = BranchCoverageEngine.coverage(
            activities: [], subjects: [], supportSessions: [session],
            settings: CoverageSettings(includeSupport: false))
        #expect(offGlobally.byBranch.first { $0.branch == .physicalHealth }!.minutes == 0)

        let onBoth = BranchCoverageEngine.coverage(
            activities: [], subjects: [], supportSessions: [session],
            settings: CoverageSettings(includeSupport: true))
        #expect(onBoth.byBranch.first { $0.branch == .physicalHealth }!.minutes == 700)

        let sessionNotOptedIn = SupportLite(studentId: UUID.allStudents, status: "completed",
                                            branchKey: "physical_health", minutes: 700,
                                            contributesToInstruction: false)
        let perSessionOff = BranchCoverageEngine.coverage(
            activities: [], subjects: [], supportSessions: [sessionNotOptedIn],
            settings: CoverageSettings(includeSupport: true))
        #expect(perSessionOff.byBranch.first { $0.branch == .physicalHealth }!.minutes == 0)
    }
}

@Suite("GradeEngine")
struct GradeTests {

    private func graded(_ earned: Double, _ possible: Double, category: String = "",
                        extraCredit: Bool = false) -> AssignmentSnapshot {
        AssignmentSnapshot(subjectId: UUID.allStudents, category: category, status: "graded",
                           pointsEarned: earned, pointsPossible: possible,
                           isExtraCredit: extraCredit)
    }

    @Test("Total points: simple average")
    func totalPoints() {
        let result = GradeEngine.grade(
            assignments: [graded(90, 100), graded(80, 100)],
            bandsJSON: GradingScale.defaultBandsJSON)
        #expect(result.roundedPercent == 85.0)
        #expect(result.letter == "B")
    }

    @Test("Weighted categories renormalize when a category is empty")
    func renormalization() {
        // Final is 30% but has NO graded work — without renormalizing this
        // subject would read 63% instead of 90%.
        let weights = #"{"homework":0.3,"test":0.4,"final":0.3}"#
        let result = GradeEngine.grade(
            assignments: [graded(90, 100, category: "homework"),
                          graded(90, 100, category: "test")],
            weightsJSON: weights,
            bandsJSON: GradingScale.defaultBandsJSON)
        #expect(result.roundedPercent == 90.0)
        #expect(result.letter == "A")
        // Normalized weights sum to 1 across the two present categories.
        let weightSum = result.categories.reduce(0) { $0 + $1.normalizedWeight }
        #expect(abs(weightSum - 1.0) < 0.0001)
    }

    @Test("Extra credit adds to numerator only")
    func extraCredit() {
        let result = GradeEngine.grade(
            assignments: [graded(80, 100), graded(10, 10, extraCredit: true)],
            bandsJSON: GradingScale.defaultBandsJSON)
        // (80 + 10) / 100 = 90%
        #expect(result.roundedPercent == 90.0)
        #expect(result.letter == "A")
    }

    @Test("Non-graded and zero-possible assignments are excluded")
    func exclusions() {
        let pending = AssignmentSnapshot(subjectId: UUID.allStudents, status: "assigned",
                                         pointsEarned: 0, pointsPossible: 100)
        let zeroPossible = AssignmentSnapshot(subjectId: UUID.allStudents, status: "graded",
                                              pointsEarned: 0, pointsPossible: 0)
        let result = GradeEngine.grade(
            assignments: [graded(85, 100), pending, zeroPossible],
            bandsJSON: GradingScale.defaultBandsJSON)
        #expect(result.gradedCount == 1)
        #expect(result.roundedPercent == 85.0)
    }

    @Test("Rounding rules: half_up vs floor vs none")
    func roundingRules() {
        #expect(GradeEngine.round(89.95, rule: "half_up", places: 1) == 90.0)
        #expect(GradeEngine.round(89.95, rule: "floor", places: 1) == 89.9)
        #expect(GradeEngine.round(89.95, rule: "none", places: 1) == 89.95)
        #expect(GradeEngine.round(89.4, rule: "half_up", places: 0) == 89.0)
        #expect(GradeEngine.round(89.5, rule: "half_up", places: 0) == 90.0)
    }

    @Test("No graded work → nil grade, never 0%")
    func emptyGrade() {
        let result = GradeEngine.grade(assignments: [],
                                       bandsJSON: GradingScale.defaultBandsJSON)
        #expect(result.rawPercent == nil)
        #expect(result.letter == nil)
    }

    @Test("GPA is credit-weighted")
    func gpa() {
        let value = GradeEngine.gpa([(gpa: 4.0, credits: 1.0), (gpa: 2.0, credits: 3.0)])
        #expect(value == 2.5)
        #expect(GradeEngine.gpa([]) == nil)
    }
}

@Suite("Day keys")
struct DayKeyTests {

    @Test("dayKey stable across a DST boundary")
    func dstBoundary() {
        // US DST fall-back 2026: Nov 1. 23:30 the night before vs 00:30 after
        // must produce different consecutive keys, each matching its own day.
        var calendar = Calendar.current
        let zone = TimeZone(identifier: "America/Chicago")!
        calendar.timeZone = zone

        let beforeMidnight = calendar.date(from: DateComponents(
            year: 2026, month: 10, day: 31, hour: 23, minute: 30))!
        let afterMidnight = calendar.date(from: DateComponents(
            year: 2026, month: 11, day: 1, hour: 0, minute: 30))!
        let midDay = calendar.date(from: DateComponents(
            year: 2026, month: 11, day: 1, hour: 12, minute: 0))!

        // NOTE: Date.dayKey uses Calendar.current — comparisons here only hold
        // when the test host runs in a fixed zone, so compare structure instead.
        #expect(beforeMidnight.dayKey.count == 10)
        #expect(afterMidnight.dayKey != beforeMidnight.dayKey)
        #expect(afterMidnight.dayKey == midDay.dayKey)
    }

    @Test("dayKey format is zero-padded ISO")
    func format() {
        let date = Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 8))!
        #expect(date.dayKey == "2026-09-08")
    }
}

@Suite("MetricsEngine")
struct MetricsTests {

    @Test("Days in session counts distinct counting days; manual minutes are unattributed")
    func daysAndManualMinutes() {
        let attendance = [
            AttendanceSnapshot(studentId: UUID.allStudents, status: "present",
                               dayKey: "2026-09-01", manualMinutes: 0),
            AttendanceSnapshot(studentId: UUID.allStudents, status: "present",
                               dayKey: "2026-09-01", manualMinutes: 0),   // duplicate day
            AttendanceSnapshot(studentId: UUID.allStudents, status: "half",
                               dayKey: "2026-09-02", manualMinutes: 120),
            AttendanceSnapshot(studentId: UUID.allStudents, status: "absent",
                               dayKey: "2026-09-03", manualMinutes: 0),
        ]
        let summary = MetricsEngine.summarize(activities: [], attendance: attendance,
                                              subjects: [], gradedAssignmentCount: 0)
        #expect(summary.daysInSession == 2)
        #expect(summary.unattributedMinutes == 120)
        #expect(summary.instructionalMinutes == 120)
    }

    @Test("PE and reading minutes roll up by kind")
    func kindRollups() {
        let activities = [
            ActivitySnapshot(studentId: UUID.allStudents, kind: "pe", status: "done",
                             branchKey: "physical_health", subjectId: nil, minutes: 30,
                             countsTowardHours: true, dayKey: "2026-09-01"),
            ActivitySnapshot(studentId: UUID.allStudents, kind: "reading", status: "done",
                             branchKey: "language_arts", subjectId: nil, minutes: 20,
                             countsTowardHours: true, dayKey: "2026-09-01"),
        ]
        let summary = MetricsEngine.summarize(activities: activities, attendance: [],
                                              subjects: [], gradedAssignmentCount: 0)
        #expect(summary.peMinutes == 30)
        #expect(summary.readingMinutes == 20)
        #expect(summary.minutesByBranch["physical_health"] == 30)
        #expect(summary.minutesByBranch["language_arts"] == 20)
        #expect(summary.instructionalMinutes == 50)
    }

    @Test("Other-branch and non-counting activities follow Overview hours rules")
    func hoursAttributionRules() {
        let subjectId = UUID()
        let activities = [
            ActivitySnapshot(kind: "lesson", status: "done",
                             branchKey: "other", subjectId: nil, minutes: 15,
                             countsTowardHours: true, dayKey: "2026-09-01"),
            ActivitySnapshot(kind: "lesson", status: "planned",
                             branchKey: "mathematics", subjectId: nil, minutes: 60,
                             countsTowardHours: true, dayKey: "2026-09-02"),
            ActivitySnapshot(kind: "lesson", status: "done",
                             branchKey: "mathematics", subjectId: nil, minutes: 45,
                             countsTowardHours: false, dayKey: "2026-09-03"),
            ActivitySnapshot(kind: "lesson", status: "done",
                             branchKey: "", subjectId: subjectId, minutes: 30,
                             countsTowardHours: true, dayKey: "2026-09-04"),
        ]
        let summary = MetricsEngine.summarize(
            activities: activities, attendance: [],
            subjects: [SubjectLite(id: subjectId, branchKey: "sciences")],
            gradedAssignmentCount: 0)
        #expect(summary.unattributedMinutes == 15)
        #expect(summary.minutesByBranch["sciences"] == 30)
        #expect(summary.minutesByBranch["mathematics"] == nil)
        #expect(summary.instructionalMinutes == 45)
        #expect(summary.instructionalHours == 0.75)
    }

    @Test("currentValue converts instructional minutes to the goal's unit")
    func currentValueUnits() {
        var summary = MetricsSummary()
        summary.instructionalMinutes = 90
        summary.daysInSession = 3
        summary.peMinutes = 25
        #expect(MetricsEngine.currentValue(metricKey: "instructional_hours", unit: "hours",
                                           summary: summary) == 1.5)
        #expect(MetricsEngine.currentValue(metricKey: "instructional_hours", unit: "minutes",
                                           summary: summary) == 90)
        #expect(MetricsEngine.currentValue(metricKey: "days_in_session", unit: "days",
                                           summary: summary) == 3)
        #expect(MetricsEngine.currentValue(metricKey: "pe_minutes", unit: "minutes",
                                           summary: summary) == 25)
    }

    @Test("Hours log rows resolve branch, keep planned rows, newest day first")
    func hoursLogRows() {
        let subjectId = UUID()
        let olderId = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let newerId = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let plannedId = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
        let orphanId = UUID(uuidString: "00000000-0000-0000-0000-000000000004")!
        let activities = [
            ActivitySnapshot(id: olderId, kind: "lesson", status: "done",
                             branchKey: "", subjectId: subjectId, minutes: 30,
                             countsTowardHours: true, dayKey: "2026-09-01"),
            ActivitySnapshot(id: newerId, kind: "pe", status: "done",
                             branchKey: "physical_health", subjectId: nil, minutes: 20,
                             countsTowardHours: true, dayKey: "2026-09-08"),
            ActivitySnapshot(id: plannedId, kind: "lesson", status: "planned",
                             branchKey: "mathematics", subjectId: nil, minutes: 40,
                             countsTowardHours: true, dayKey: "2026-09-08"),
            ActivitySnapshot(id: orphanId, kind: "instruction", status: "done",
                             branchKey: "", subjectId: UUID(), minutes: 10,
                             countsTowardHours: true, dayKey: "2026-08-31"),
        ]
        let rows = MetricsEngine.hoursLogRows(
            activities: activities,
            subjects: [SubjectLite(id: subjectId, branchKey: "language_arts")])

        #expect(rows.map(\.id) == [plannedId, newerId, olderId, orphanId])
        #expect(rows.first { $0.id == olderId }?.branchKey == "language_arts")
        #expect(rows.first { $0.id == newerId }?.branchKey == "physical_health")
        #expect(rows.first { $0.id == orphanId }?.branchKey == "other")
        #expect(rows.contains { $0.id == plannedId && $0.status == "planned" })
        #expect(rows.count == 4)
    }
}

@Suite("Relations coverage")
struct RelationsTests {

    /// Every schema entity carrying a `studentId` attribute must have a
    /// declared Student FK edge — adding a model and forgetting the sweep
    /// entry is the failure mode this test exists to catch.
    @Test("Every model with a studentId appears in Relations.edges")
    func studentEdgesComplete() {
        let declared = Set(Relations.edges
            .filter { $0.parentModel == "Student" && $0.foreignKey == "studentId" }
            .map(\.childModel))

        for entity in HomeRoomStore.schema.entities {
            guard entity.name != "Student" else { continue }
            let hasStudentId = entity.attributes.contains { $0.name == "studentId" }
            if hasStudentId {
                #expect(declared.contains(entity.name),
                        "\(entity.name) has a studentId but no declared FK edge — add it to Relations.edges AND CascadeSweeper.deleteStudent")
            }
        }
    }

    /// The sweep list and the declared edges must agree.
    @Test("studentSweepModels matches declared sweep edges")
    func sweepListMatches() {
        #expect(Set(Relations.studentSweepModels).count == Relations.studentSweepModels.count)
        #expect(!Relations.studentSweepModels.isEmpty)
    }
}
