import SwiftUI
import SwiftData

/// Session hours for the viewing year — the live Hours Tracker, not a placeholder.
///
/// Totals come from `MetricsEngine.summarize` with the same done + counting
/// rules Overview and Metrics already use. The drill-down is the year's
/// `ActivityLog` rows after the same branch resolution. No new SwiftData model.
struct HoursTrackerView: View {
    let yearId: UUID

    @Query(sort: [SortDescriptor(\Student.sortOrder), SortDescriptor(\Student.firstName)])
    private var students: [Student]
    @Query private var activities: [ActivityLog]
    @Query private var attendance: [AttendanceDay]
    @Query private var subjects: [Subject]
    @Query private var metricGoals: [MetricGoal]

    @State private var showingQuickLog = false

    init(yearId: UUID) {
        self.yearId = yearId
        _activities = Query(filter: #Predicate<ActivityLog> { $0.schoolYearId == yearId })
        _attendance = Query(filter: #Predicate<AttendanceDay> { $0.schoolYearId == yearId })
        _subjects = Query(filter: #Predicate<Subject> { $0.schoolYearId == yearId })
        _metricGoals = Query(filter: #Predicate<MetricGoal> { $0.schoolYearId == yearId },
                             sort: [SortDescriptor(\.sortOrder)])
    }

    private var activeStudents: [Student] { students.filter(\.isActive) }

    private var subjectLites: [SubjectLite] {
        subjects.map { SubjectLite(id: $0.id, branchKey: $0.branchKey) }
    }

    private var activitySnapshots: [ActivitySnapshot] {
        activities.map { Self.snapshot(from: $0) }
    }

    private var logRows: [HoursLogRow] {
        MetricsEngine.hoursLogRows(activities: activitySnapshots, subjects: subjectLites)
    }

    var body: some View {
        Group {
            if activeStudents.isEmpty {
                ContentUnavailableView {
                    Label("Add a student first", systemImage: "clock")
                } description: {
                    Text("Hours are tracked per student from Quick Log minutes and attendance.")
                }
            } else {
                List {
                    Section {
                        ForEach(activeStudents) { student in
                            studentHoursRow(student)
                        }
                    } header: {
                        Text("Session hours")
                    } footer: {
                        GoalDisclaimer()
                    }

                    Section {
                        if logRows.isEmpty {
                            Text("No time logged this year yet. Use Log Time — totals above move as soon as minutes are saved.")
                                .foregroundStyle(HRTheme.inkSecondary)
                        } else {
                            ForEach(logRows) { row in
                                activityRow(row)
                            }
                        }
                    } header: {
                        Text("Logged time")
                    }
                }
            }
        }
        .navigationTitle("Hours Tracker")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingQuickLog = true
                } label: {
                    Label("Log Time", systemImage: "plus.circle")
                }
                .disabled(activeStudents.isEmpty)
            }
        }
        .sheet(isPresented: $showingQuickLog) {
            QuickLogView(yearId: yearId)
        }
    }

    @ViewBuilder
    private func studentHoursRow(_ student: Student) -> some View {
        let summary = summary(for: student)
        let hoursGoal = enabledGoal(metricKey: "instructional_hours", studentId: student.id)
        let hoursValue = hoursGoal.map {
            MetricsEngine.currentValue(metricKey: $0.metricKey, unit: $0.unit, summary: summary)
        }

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle().fill(Color(hex: student.colorHex)).frame(width: 10, height: 10)
                Text(student.displayName).font(.headline).foregroundStyle(HRTheme.ink)
                Spacer()
                Text("^[\(summary.daysInSession) day](inflect: true)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(HRTheme.inkSecondary)
            }

            HStack(alignment: .firstTextBaseline) {
                Text("\(summary.instructionalHours, format: .number.precision(.fractionLength(1))) hrs")
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(HRTheme.ink)
                if summary.peMinutes > 0 || summary.readingMinutes > 0 {
                    Text(secondaryMinutesLine(summary))
                        .font(.caption)
                        .foregroundStyle(HRTheme.inkSecondary)
                }
            }

            if let hoursGoal, let hoursValue {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Instructional hours")
                            .font(.caption)
                            .foregroundStyle(HRTheme.inkSecondary)
                        Spacer()
                        Text("\(hoursValue, format: .number.precision(.fractionLength(1))) / \(hoursGoal.targetValue, format: .number.precision(.fractionLength(0))) \(hoursGoal.unit)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(HRTheme.inkSecondary)
                    }
                    ProgressView(value: min(hoursValue, hoursGoal.targetValue),
                                 total: max(hoursGoal.targetValue, 1))
                        .tint(hoursValue >= hoursGoal.targetValue ? HRTheme.ok : HRTheme.accent)
                }
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func activityRow(_ row: HoursLogRow) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(displayDate(row.dayKey))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(HRTheme.ink)
                Text(studentName(row.studentId))
                    .font(.caption)
                    .foregroundStyle(HRTheme.inkSecondary)
            }
            .frame(minWidth: 96, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(kindLabel(row.kind))
                    .font(.subheadline)
                    .foregroundStyle(HRTheme.ink)
                HStack(spacing: 6) {
                    Text(Branch(key: row.branchKey).displayName)
                    if let badge = statusBadge(row) {
                        Text(badge)
                    }
                }
                .font(.caption)
                .foregroundStyle(HRTheme.inkSecondary)
            }

            Spacer(minLength: 8)

            Text("\(row.minutes) min")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(row.countsTowardHours && row.status == "done"
                                 ? HRTheme.ink : HRTheme.inkSecondary)
        }
        .opacity(row.countsTowardHours && row.status == "done" ? 1 : 0.65)
    }

    private func summary(for student: Student) -> MetricsSummary {
        let subjectLites = subjects.filter { $0.studentId == student.id }
            .map { SubjectLite(id: $0.id, branchKey: $0.branchKey) }
        let activitySnapshots = activities.filter { $0.studentId == student.id }
            .map { Self.snapshot(from: $0) }
        let attendanceSnapshots = attendance.filter { $0.studentId == student.id }
            .map { AttendanceSnapshot(studentId: $0.studentId, status: $0.status,
                                      dayKey: $0.dayKey, manualMinutes: $0.manualMinutes) }
        return MetricsEngine.summarize(activities: activitySnapshots,
                                       attendance: attendanceSnapshots,
                                       subjects: subjectLites,
                                       gradedAssignmentCount: 0)
    }

    private func enabledGoal(metricKey: String, studentId: UUID) -> MetricGoal? {
        metricGoals.first { goal in
            goal.isEnabled && goal.metricKey == metricKey
                && (goal.studentId == UUID.allStudents || goal.studentId == studentId)
        }
    }

    private func studentName(_ id: UUID) -> String {
        students.first { $0.id == id }?.displayName ?? "Unknown student"
    }

    private func secondaryMinutesLine(_ summary: MetricsSummary) -> String {
        var parts: [String] = []
        if summary.peMinutes > 0 { parts.append("PE \(summary.peMinutes) min") }
        if summary.readingMinutes > 0 { parts.append("Reading \(summary.readingMinutes) min") }
        return parts.joined(separator: " · ")
    }

    private func displayDate(_ dayKey: String) -> String {
        let parts = dayKey.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              let date = Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
        else { return dayKey }
        return date.formatted(date: .abbreviated, time: .omitted)
    }

    private func kindLabel(_ value: String) -> String {
        switch value {
        case "lesson":      "Lesson"
        case "reading":     "Reading"
        case "pe":          "PE / Health"
        case "excursion":   "Excursion"
        case "instruction": "General instruction"
        default:            value.capitalized
        }
    }

    private func statusBadge(_ row: HoursLogRow) -> String? {
        switch row.status {
        case "planned":   return "Planned"
        case "skipped":   return "Skipped"
        case "cancelled": return "Cancelled"
        default:
            return row.countsTowardHours ? nil : "Not counted"
        }
    }

    private static func snapshot(from log: ActivityLog) -> ActivitySnapshot {
        ActivitySnapshot(id: log.id, studentId: log.studentId, kind: log.kind, status: log.status,
                         branchKey: log.branchKey, subjectId: log.subjectId,
                         minutes: log.minutes, countsTowardHours: log.countsTowardHours,
                         dayKey: log.dayKey)
    }
}
