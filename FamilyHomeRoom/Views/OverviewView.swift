import SwiftUI
import SwiftData

/// The year at a glance: one card per student with the six-branch coverage
/// ring as the hero stat and a quiet days/hours line under it. Tapping a card
/// opens the full Metrics drill-down.
struct OverviewView: View {
    let yearId: UUID

    @Query private var students: [Student]
    @Query private var activities: [ActivityLog]
    @Query private var attendance: [AttendanceDay]
    @Query private var subjects: [Subject]
    @Query private var assignments: [Assignment]
    @Query private var metricGoals: [MetricGoal]
    @Query private var settings: [AppSetting]

    init(yearId: UUID) {
        self.yearId = yearId
        _students = Query(filter: #Predicate<Student> { $0.isActive },
                          sort: [SortDescriptor(\.sortOrder), SortDescriptor(\.firstName)])
        _activities = Query(filter: #Predicate<ActivityLog> { $0.schoolYearId == yearId })
        _attendance = Query(filter: #Predicate<AttendanceDay> { $0.schoolYearId == yearId })
        _subjects = Query(filter: #Predicate<Subject> { $0.schoolYearId == yearId })
        _assignments = Query(filter: #Predicate<Assignment> { $0.schoolYearId == yearId })
        _metricGoals = Query(filter: #Predicate<MetricGoal> { $0.schoolYearId == yearId })
        _settings = Query()
    }

    private var coverageSettings: CoverageSettings {
        CoverageSettings(
            rule: AppSetting.value(AppSetting.coverageRule, in: settings, default: "minutes"),
            minMinutes: Int(AppSetting.value(AppSetting.coverageMinMinutes, in: settings, default: "600")) ?? 600,
            minActivities: Int(AppSetting.value(AppSetting.coverageMinActivities, in: settings, default: "5")) ?? 5,
            includeSupport: AppSetting.value(AppSetting.includeSupportInCoverage, in: settings) == "1"
        )
    }

    @State private var showingQuickLog = false

    var body: some View {
        ScrollView {
            if students.isEmpty {
                ContentUnavailableView {
                    Label("No students yet", systemImage: "person.2")
                } description: {
                    Text("Add your students in the Students section — each gets their own coverage ring here.")
                }
                .padding(.top, 80)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: 16)],
                          spacing: 16) {
                    ForEach(students) { student in
                        NavigationLink {
                            MetricsDetailView(yearId: yearId, studentId: student.id)
                        } label: {
                            studentCard(student)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle("Overview")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingQuickLog = true
                } label: {
                    Label("Log Time", systemImage: "plus.circle")
                }
                .disabled(students.isEmpty)
            }
        }
        .sheet(isPresented: $showingQuickLog) {
            QuickLogView(yearId: yearId)
        }
    }

    @ViewBuilder
    private func studentCard(_ student: Student) -> some View {
        let subjectLites = subjects.filter { $0.studentId == student.id }
            .map { SubjectLite(id: $0.id, branchKey: $0.branchKey) }
        let activitySnapshots = activities.filter { $0.studentId == student.id }
            .map { ActivitySnapshot(studentId: $0.studentId, kind: $0.kind, status: $0.status,
                                    branchKey: $0.branchKey, subjectId: $0.subjectId,
                                    minutes: $0.minutes, countsTowardHours: $0.countsTowardHours,
                                    dayKey: $0.dayKey) }
        let attendanceSnapshots = attendance.filter { $0.studentId == student.id }
            .map { AttendanceSnapshot(studentId: $0.studentId, status: $0.status,
                                      dayKey: $0.dayKey, manualMinutes: $0.manualMinutes) }
        let gradedCount = assignments.filter { $0.studentId == student.id && $0.status == "graded" }.count
        let summary = MetricsEngine.summarize(activities: activitySnapshots,
                                              attendance: attendanceSnapshots,
                                              subjects: subjectLites,
                                              gradedAssignmentCount: gradedCount)
        let coverage = BranchCoverageEngine.coverage(
            activities: activitySnapshots, subjects: subjectLites,
            settings: coverageSettings, daysInSession: summary.daysInSession,
            plannedDays: 176)

        HRCard {
            VStack(spacing: 12) {
                HStack {
                    Circle().fill(Color(hex: student.colorHex)).frame(width: 10, height: 10)
                    Text(student.displayName).font(.headline).foregroundStyle(HRTheme.ink)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption).foregroundStyle(HRTheme.inkSecondary)
                }
                CoverageRingView(coverage: coverage, settings: coverageSettings)
                    .frame(width: 150, height: 150)
                Text(coverage.headline)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(HRTheme.ink)
                Text("^[\(summary.daysInSession) day](inflect: true) · \(summary.instructionalHours, format: .number.precision(.fractionLength(0))) hrs logged")
                    .font(.caption)
                    .foregroundStyle(HRTheme.inkSecondary)
            }
        }
    }
}

/// Six arcs, one per branch. covered = solid green, in-progress = amber with
/// partial fill, not started = neutral track. Never a binary 0/6 shame ring.
struct CoverageRingView: View {
    let coverage: CoverageResult
    var settings: CoverageSettings = CoverageSettings()

    private let gapDegrees = 6.0

    var body: some View {
        ZStack {
            ForEach(Array(coverage.byBranch.enumerated()), id: \.element.id) { index, status in
                arc(index: index, status: status)
            }
            VStack(spacing: 2) {
                Text("\(coverage.coveredCount)/6")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(HRTheme.ink)
                Text("branches")
                    .font(.caption2)
                    .foregroundStyle(HRTheme.inkSecondary)
            }
        }
    }

    @ViewBuilder
    private func arc(index: Int, status: BranchStatus) -> some View {
        let segment = 360.0 / 6.0
        let start = Angle(degrees: Double(index) * segment - 90 + gapDegrees / 2)
        let end = Angle(degrees: Double(index + 1) * segment - 90 - gapDegrees / 2)
        let fillFraction = BranchCoverageEngine.thresholdFraction(
            minutes: status.minutes, count: status.activityCount, settings: settings)
        let fillEnd = Angle(degrees: start.degrees + (end.degrees - start.degrees) * fillFraction)

        // Track
        ArcShape(start: start, end: end)
            .stroke(HRTheme.ringNotStarted, style: StrokeStyle(lineWidth: 12, lineCap: .round))
        // Fill
        if fillFraction > 0 {
            ArcShape(start: start, end: fillEnd)
                .stroke(status.state == "covered" ? HRTheme.ringCovered : HRTheme.ringInProgress,
                        style: StrokeStyle(lineWidth: 12, lineCap: .round))
        }
    }
}

struct ArcShape: Shape {
    let start: Angle
    let end: Angle

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 - 8
        path.addArc(center: center, radius: radius, startAngle: start, endAngle: end,
                    clockwise: false)
        return path
    }
}
