import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Print-ready reports: report card, attendance record, hours summary.
/// Rendered clean black-on-white (no app theme), exported as PDF in seconds.
/// Support Services data NEVER appears here (M1 has no support UI yet; the
/// exclusion is structural — these queries never touch those models).
struct ReportsView: View {
    let yearId: UUID

    @Environment(AppState.self) private var appState
    @Query(filter: #Predicate<Student> { $0.isActive },
           sort: [SortDescriptor(\Student.sortOrder), SortDescriptor(\Student.firstName)])
    private var students: [Student]
    @Query private var years: [SchoolYear]
    @Query private var subjects: [Subject]
    @Query private var assignments: [Assignment]
    @Query private var attendance: [AttendanceDay]
    @Query private var activities: [ActivityLog]
    @Query private var scales: [GradingScale]
    @Query private var enrollments: [Enrollment]

    @State private var reportKind: ReportKind = .reportCard
    @State private var exportDocument: PDFExportDocument?
    @State private var showingExporter = false

    enum ReportKind: String, CaseIterable, Identifiable {
        case reportCard = "Report Card"
        case attendance = "Attendance Record"
        case hours = "Hours Summary"
        var id: String { rawValue }
    }

    init(yearId: UUID) {
        self.yearId = yearId
        _subjects = Query(filter: #Predicate<Subject> { $0.schoolYearId == yearId })
        _assignments = Query(filter: #Predicate<Assignment> { $0.schoolYearId == yearId })
        _attendance = Query(filter: #Predicate<AttendanceDay> { $0.schoolYearId == yearId })
        _activities = Query(filter: #Predicate<ActivityLog> { $0.schoolYearId == yearId })
        _enrollments = Query(filter: #Predicate<Enrollment> { $0.schoolYearId == yearId })
    }

    private var selectedStudent: Student? {
        students.first { $0.id == appState.selectedStudentId } ?? students.first
    }

    private var year: SchoolYear? { years.first { $0.id == yearId } }

    var body: some View {
        Group {
            if students.isEmpty {
                ContentUnavailableView("Add a student first", systemImage: "doc.text",
                                       description: Text("Reports are generated per student."))
            } else if let student = selectedStudent {
                VStack(spacing: 0) {
                    // Inline, not in the toolbar: on iPhone a `.secondaryAction`
                    // picker collapses into the "..." overflow, which is the
                    // wrong place for this screen's primary control.
                    Picker("Report", selection: $reportKind) {
                        ForEach(ReportKind.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    Divider()
                    ScrollView {
                        reportContent(student)
                            .padding(28)
                            .frame(maxWidth: 640)
                            .background(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                            .padding(24)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle("Reports")
        .toolbar {
            if students.count > 1 {
                ToolbarItem(placement: .navigation) {
                    Picker("Student", selection: studentBinding) {
                        ForEach(students) { Text($0.displayName).tag($0.id as UUID?) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    exportPDF()
                } label: {
                    Label("Export PDF", systemImage: "square.and.arrow.up")
                }
                .disabled(selectedStudent == nil)
            }
        }
        .fileExporter(isPresented: $showingExporter,
                      document: exportDocument,
                      contentType: .pdf,
                      defaultFilename: exportFilename) { _ in }
    }

    private var studentBinding: Binding<UUID?> {
        Binding(get: { selectedStudent?.id }, set: { appState.selectedStudentId = $0 })
    }

    private var exportFilename: String {
        let name = selectedStudent?.displayName ?? "Student"
        let label = year?.label ?? ""
        return "\(name) \(reportKind.rawValue) \(label)".replacingOccurrences(of: "/", with: "-")
    }

    @ViewBuilder
    private func reportContent(_ student: Student) -> some View {
        switch reportKind {
        case .reportCard:
            ReportCardContent(student: student, year: year,
                              gradeLevel: enrollments.first { $0.studentId == student.id }?.gradeLevel ?? "",
                              subjects: subjects.filter { $0.studentId == student.id && !$0.isArchived },
                              assignments: assignments.filter { $0.studentId == student.id },
                              scales: scales)
        case .attendance:
            AttendanceReportContent(student: student, year: year,
                                    days: attendance.filter { $0.studentId == student.id })
        case .hours:
            HoursReportContent(student: student, year: year,
                               activities: activities.filter { $0.studentId == student.id },
                               attendance: attendance.filter { $0.studentId == student.id },
                               subjects: subjects.filter { $0.studentId == student.id })
        }
    }

    @MainActor
    private func exportPDF() {
        guard let student = selectedStudent else { return }
        let content = reportContent(student)
            .padding(36)
            .frame(width: 612)   // US Letter width in points
            .background(.white)
        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(width: 612, height: nil)

        let data = NSMutableData()
        renderer.render { size, renderFunc in
            var mediaBox = CGRect(origin: .zero,
                                  size: CGSize(width: 612, height: max(size.height, 792)))
            guard let consumer = CGDataConsumer(data: data as CFMutableData),
                  let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)
            else { return }
            context.beginPDFPage(nil)
            // Flip so SwiftUI content draws top-down.
            context.translateBy(x: 0, y: mediaBox.height - size.height)
            renderFunc(context)
            context.endPDFPage()
            context.closePDF()
        }
        exportDocument = PDFExportDocument(data: data as Data)
        showingExporter = true
    }
}

struct PDFExportDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.pdf]
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// ============================================================================
// Report bodies — deliberately unthemed: black on white, print-first.
// ============================================================================

private struct ReportHeader: View {
    let title: String
    let student: Student
    let year: SchoolYear?
    var subtitle: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title2.bold()).foregroundStyle(.black)
            HStack {
                Text(student.fullName.isEmpty ? student.displayName : student.fullName)
                if !subtitle.isEmpty { Text("· \(subtitle)") }
                Spacer()
                Text("School year \(year?.label ?? "—")")
            }
            .font(.subheadline)
            .foregroundStyle(.black.opacity(0.75))
            Text("Generated \(Date.now, format: .dateTime.month(.wide).day().year()) · Family HomeRoom")
                .font(.caption2)
                .foregroundStyle(.black.opacity(0.5))
            Rectangle().fill(.black).frame(height: 1.5).padding(.top, 6)
        }
    }
}

struct ReportCardContent: View {
    let student: Student
    let year: SchoolYear?
    let gradeLevel: String
    let subjects: [Subject]
    let assignments: [Assignment]
    let scales: [GradingScale]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ReportHeader(title: "Report Card", student: student, year: year,
                         subtitle: gradeLevel.isEmpty ? "" : "Grade \(gradeLevel)")

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow {
                    Text("Subject").gridColumnAlignment(.leading)
                    Text("Branch of education")
                    Text("Grade").gridColumnAlignment(.trailing)
                    Text("Percent").gridColumnAlignment(.trailing)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.black.opacity(0.6))
                Divider()
                ForEach(subjects.sorted { $0.sortOrder < $1.sortOrder }) { subject in
                    let result = grade(subject)
                    GridRow {
                        Text(subject.name)
                        Text(subject.branch.statutoryName).font(.caption)
                        Text(result.letter ?? "—").bold()
                        Text(result.roundedPercent.map {
                            "\($0.formatted(.number.precision(.fractionLength(1))))%" } ?? "—")
                            .monospacedDigit()
                    }
                    .font(.subheadline)
                }
            }
            .foregroundStyle(.black)

            Text("Grading scale: \(scaleSummary)")
                .font(.caption2)
                .foregroundStyle(.black.opacity(0.5))

            Spacer(minLength: 20)
            signatureLine
        }
    }

    private func grade(_ subject: Subject) -> GradeResult {
        let snapshots = assignments.filter { $0.subjectId == subject.id }.map {
            AssignmentSnapshot(subjectId: $0.subjectId, termId: $0.termId,
                               category: $0.category, status: $0.status,
                               pointsEarned: $0.pointsEarned, pointsPossible: $0.pointsPossible,
                               weightMultiplier: $0.weightMultiplier, isExtraCredit: $0.isExtraCredit)
        }
        let scale = scales.first { $0.id == subject.gradingScaleId }
            ?? scales.first { $0.isDefault } ?? scales.first
        return GradeEngine.grade(assignments: snapshots, weightsJSON: subject.weightsJSON,
                                 bandsJSON: scale?.bandsJSON ?? GradingScale.defaultBandsJSON,
                                 roundingRule: scale?.roundingRule ?? "half_up",
                                 decimalPlaces: scale?.decimalPlaces ?? 1)
    }

    private var scaleSummary: String {
        let scale = scales.first { $0.isDefault } ?? scales.first
        let bands = GradeEngine.decodeBands(scale?.bandsJSON ?? GradingScale.defaultBandsJSON)
        return bands.map { "\($0.letter) ≥ \($0.min.formatted(.number.precision(.fractionLength(0))))" }
            .joined(separator: "  ·  ")
    }

    private var signatureLine: some View {
        HStack(spacing: 40) {
            VStack(alignment: .leading, spacing: 2) {
                Rectangle().fill(.black).frame(width: 200, height: 1)
                Text("Parent / Instructor").font(.caption2).foregroundStyle(.black.opacity(0.6))
            }
            VStack(alignment: .leading, spacing: 2) {
                Rectangle().fill(.black).frame(width: 120, height: 1)
                Text("Date").font(.caption2).foregroundStyle(.black.opacity(0.6))
            }
        }
    }
}

struct AttendanceReportContent: View {
    let student: Student
    let year: SchoolYear?
    let days: [AttendanceDay]

    var body: some View {
        let inSession = days.filter(\.countsAsSchoolDay)
        let byMonth = Dictionary(grouping: inSession) { String($0.dayKey.prefix(7)) }

        VStack(alignment: .leading, spacing: 14) {
            ReportHeader(title: "Attendance Record", student: student, year: year)

            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 6) {
                GridRow {
                    Text("Days in session").font(.subheadline)
                    Text("\(Set(inSession.map(\.dayKey)).count)").font(.subheadline.bold())
                        .gridColumnAlignment(.trailing)
                }
                GridRow {
                    Text("Full days").font(.subheadline)
                    Text("\(days.filter { $0.status == "present" }.count)")
                        .font(.subheadline).gridColumnAlignment(.trailing)
                }
                GridRow {
                    Text("Half days").font(.subheadline)
                    Text("\(days.filter { $0.status == "half" }.count)")
                        .font(.subheadline).gridColumnAlignment(.trailing)
                }
                GridRow {
                    Text("Absent / sick").font(.subheadline)
                    Text("\(days.filter { $0.status == "absent" || $0.status == "sick" }.count)")
                        .font(.subheadline).gridColumnAlignment(.trailing)
                }
            }
            .foregroundStyle(.black)

            if !byMonth.isEmpty {
                Text("By month").font(.caption.weight(.semibold))
                    .foregroundStyle(.black.opacity(0.6))
                Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 4) {
                    ForEach(byMonth.keys.sorted(), id: \.self) { month in
                        GridRow {
                            Text(monthName(month)).font(.subheadline)
                            Text("\(Set(byMonth[month]!.map(\.dayKey)).count) days")
                                .font(.subheadline.monospacedDigit())
                                .gridColumnAlignment(.trailing)
                        }
                    }
                }
                .foregroundStyle(.black)
            }

            Text("Illinois has no attendance-reporting requirement for homeschools; this record is maintained voluntarily by the family.")
                .font(.caption2)
                .foregroundStyle(.black.opacity(0.5))
        }
    }

    private func monthName(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let month = Int(parts[1]) else { return key }
        return "\(Calendar.current.monthSymbols[month - 1]) \(parts[0])"
    }
}

struct HoursReportContent: View {
    let student: Student
    let year: SchoolYear?
    let activities: [ActivityLog]
    let attendance: [AttendanceDay]
    let subjects: [Subject]

    var body: some View {
        let summary = MetricsEngine.summarize(
            activities: activities.map {
                ActivitySnapshot(studentId: $0.studentId, kind: $0.kind, status: $0.status,
                                 branchKey: $0.branchKey, subjectId: $0.subjectId,
                                 minutes: $0.minutes, countsTowardHours: $0.countsTowardHours,
                                 dayKey: $0.dayKey)
            },
            attendance: attendance.map {
                AttendanceSnapshot(studentId: $0.studentId, status: $0.status,
                                   dayKey: $0.dayKey, manualMinutes: $0.manualMinutes)
            },
            subjects: subjects.map { SubjectLite(id: $0.id, branchKey: $0.branchKey) },
            gradedAssignmentCount: 0)

        VStack(alignment: .leading, spacing: 14) {
            ReportHeader(title: "Instructional Hours Summary", student: student, year: year)

            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 6) {
                GridRow {
                    Text("Total instructional hours").font(.subheadline)
                    Text("\(summary.instructionalHours, format: .number.precision(.fractionLength(1)))")
                        .font(.subheadline.bold()).gridColumnAlignment(.trailing)
                }
                GridRow {
                    Text("Days in session").font(.subheadline)
                    Text("\(summary.daysInSession)").font(.subheadline)
                        .gridColumnAlignment(.trailing)
                }
            }
            .foregroundStyle(.black)

            Text("Hours by branch of education (105 ILCS 5/27-1)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.black.opacity(0.6))
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 4) {
                ForEach(Branch.six) { branch in
                    GridRow {
                        Text(branch.statutoryName).font(.subheadline)
                        Text(hoursText(summary.minutesByBranch[branch.rawValue] ?? 0))
                            .font(.subheadline.monospacedDigit())
                            .gridColumnAlignment(.trailing)
                    }
                }
                if summary.unattributedMinutes > 0 {
                    GridRow {
                        Text("Unattributed").font(.subheadline).foregroundStyle(.black.opacity(0.6))
                        Text(hoursText(summary.unattributedMinutes))
                            .font(.subheadline.monospacedDigit())
                            .gridColumnAlignment(.trailing)
                    }
                }
            }
            .foregroundStyle(.black)

            Text("Illinois sets no instructional-hours requirement for homeschools. Hour targets in Family HomeRoom are the family's own goals.")
                .font(.caption2)
                .foregroundStyle(.black.opacity(0.5))
        }
    }

    private func hoursText(_ minutes: Int) -> String {
        String(format: "%.1f h", Double(minutes) / 60)
    }
}
