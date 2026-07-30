import SwiftUI
import SwiftData

/// The drill-down behind a student's coverage ring: per-branch minutes with
/// pacing, plus every MetricGoal with progress — always under the disclaimer.
struct MetricsDetailView: View {
    /// Minutes of expected-to-date progress before the "behind pace" badge is
    /// worth showing — roughly three weeks into a 176-day year.
    private static let paceBadgeFloor = 60

    let yearId: UUID
    let studentId: UUID

    @Query private var students: [Student]
    @Query private var activities: [ActivityLog]
    @Query private var attendance: [AttendanceDay]
    @Query private var subjects: [Subject]
    @Query private var assignments: [Assignment]
    @Query private var metricGoals: [MetricGoal]
    @Query private var settings: [AppSetting]

    init(yearId: UUID, studentId: UUID) {
        self.yearId = yearId
        self.studentId = studentId
        _students = Query(filter: #Predicate<Student> { $0.id == studentId })
        _activities = Query(filter: #Predicate<ActivityLog> {
            $0.schoolYearId == yearId && $0.studentId == studentId })
        _attendance = Query(filter: #Predicate<AttendanceDay> {
            $0.schoolYearId == yearId && $0.studentId == studentId })
        _subjects = Query(filter: #Predicate<Subject> {
            $0.schoolYearId == yearId && $0.studentId == studentId })
        _assignments = Query(filter: #Predicate<Assignment> {
            $0.schoolYearId == yearId && $0.studentId == studentId })
        _metricGoals = Query(filter: #Predicate<MetricGoal> { $0.schoolYearId == yearId },
                             sort: [SortDescriptor(\.sortOrder)])
        _settings = Query()
    }

    private var summary: MetricsSummary {
        let subjectLites = subjects.map { SubjectLite(id: $0.id, branchKey: $0.branchKey) }
        let activitySnapshots = activities.map {
            ActivitySnapshot(studentId: $0.studentId, kind: $0.kind, status: $0.status,
                             branchKey: $0.branchKey, subjectId: $0.subjectId,
                             minutes: $0.minutes, countsTowardHours: $0.countsTowardHours,
                             dayKey: $0.dayKey)
        }
        let attendanceSnapshots = attendance.map {
            AttendanceSnapshot(studentId: $0.studentId, status: $0.status,
                               dayKey: $0.dayKey, manualMinutes: $0.manualMinutes)
        }
        let books = Set(activities.filter { $0.kind == "reading" && !$0.bookTitle.isEmpty }
            .map(\.bookTitle)).count
        return MetricsEngine.summarize(
            activities: activitySnapshots, attendance: attendanceSnapshots,
            subjects: subjectLites,
            gradedAssignmentCount: assignments.filter { $0.status == "graded" }.count,
            pagesRead: activities.reduce(0) { $0 + $1.pagesRead },
            booksFinished: books)
    }

    private var coverageSettings: CoverageSettings {
        CoverageSettings(
            rule: AppSetting.value(AppSetting.coverageRule, in: settings, default: "minutes"),
            minMinutes: Int(AppSetting.value(AppSetting.coverageMinMinutes, in: settings, default: "600")) ?? 600,
            minActivities: Int(AppSetting.value(AppSetting.coverageMinActivities, in: settings, default: "5")) ?? 5,
            includeSupport: AppSetting.value(AppSetting.includeSupportInCoverage, in: settings) == "1"
        )
    }

    var body: some View {
        let summary = self.summary
        let subjectLites = subjects.map { SubjectLite(id: $0.id, branchKey: $0.branchKey) }
        let coverage = BranchCoverageEngine.coverage(
            activities: activities.map {
                ActivitySnapshot(studentId: $0.studentId, kind: $0.kind, status: $0.status,
                                 branchKey: $0.branchKey, subjectId: $0.subjectId,
                                 minutes: $0.minutes, countsTowardHours: $0.countsTowardHours,
                                 dayKey: $0.dayKey)
            },
            subjects: subjectLites, settings: coverageSettings,
            daysInSession: summary.daysInSession, plannedDays: 176)

        List {
            Section {
                ForEach(coverage.byBranch) { status in
                    branchRow(status)
                }
                if coverage.unattributedMinutes > 0 || summary.unattributedMinutes > 0 {
                    HStack {
                        Label("Unattributed time", systemImage: "tray")
                            .foregroundStyle(HRTheme.inkSecondary)
                        Spacer()
                        Text("\(summary.unattributedMinutes) min")
                            .foregroundStyle(HRTheme.inkSecondary)
                    }
                    .font(.subheadline)
                }
            } header: {
                Text("Illinois branches")
            } footer: {
                Text("Illinois requires the six branches of education be taught (105 ILCS 5/27-1). \"Covered\" is your own threshold — \(coverageSettings.minMinutes) minutes per branch per year.")
            }

            Section {
                ForEach(metricGoals.filter { $0.isEnabled &&
                    ($0.studentId == UUID.allStudents || $0.studentId == studentId) }) { goal in
                    goalRow(goal, summary: summary)
                }
            } header: {
                Text("Your goals")
            } footer: {
                GoalDisclaimer()
            }
        }
        .navigationTitle(students.first?.displayName ?? "Metrics")
    }

    @ViewBuilder
    private func branchRow(_ status: BranchStatus) -> some View {
        HStack {
            Label(status.branch.displayName, systemImage: status.branch.symbolName)
            Spacer()
            // Only flag pace once the year is far enough along for the signal to
            // mean something — on day 1 of 176 every branch is "behind," which
            // is noise, not information.
            if status.expectedMinutesToDate >= Self.paceBadgeFloor
                && status.state != "covered"
                && status.minutes < status.expectedMinutesToDate {
                Text("behind pace")
                    .font(.caption2)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(HRTheme.warn.opacity(0.15), in: Capsule())
                    .foregroundStyle(HRTheme.warn)
            }
            Text("\(status.minutes) min")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(HRTheme.inkSecondary)
            Image(systemName: stateSymbol(status.state))
                .foregroundStyle(stateColor(status.state))
        }
    }

    @ViewBuilder
    private func goalRow(_ goal: MetricGoal, summary: MetricsSummary) -> some View {
        let current = MetricsEngine.currentValue(metricKey: goal.metricKey,
                                                unit: goal.unit, summary: summary)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(metricDisplayName(goal.metricKey))
                Spacer()
                Text("\(current, format: .number.precision(.fractionLength(0))) / \(goal.targetValue, format: .number.precision(.fractionLength(0))) \(goal.unit)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(HRTheme.inkSecondary)
            }
            ProgressView(value: min(current, goal.targetValue),
                         total: max(goal.targetValue, 1))
                .tint(current >= goal.targetValue ? HRTheme.ok : HRTheme.accent)
        }
    }

    private func stateSymbol(_ state: String) -> String {
        switch state {
        case "covered":     "checkmark.circle.fill"
        case "in_progress": "circle.lefthalf.filled"
        default:            "circle.dotted"
        }
    }

    private func stateColor(_ state: String) -> Color {
        switch state {
        case "covered":     HRTheme.ringCovered
        case "in_progress": HRTheme.ringInProgress
        default:            HRTheme.inkSecondary
        }
    }

    private func metricDisplayName(_ key: String) -> String {
        switch key {
        case "days_in_session":     return "Days in session"
        case "instructional_hours": return "Instructional hours"
        case "pe_minutes":          return "PE minutes"
        case "reading_minutes":     return "Reading minutes"
        case "assignments_graded":  return "Assignments graded"
        default:
            if key.hasPrefix("branch_hours_") {
                let branch = Branch(key: String(key.dropFirst("branch_hours_".count)))
                return "\(branch.displayName) hours"
            }
            return key
        }
    }
}
