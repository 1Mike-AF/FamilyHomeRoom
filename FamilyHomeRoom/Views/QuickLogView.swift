import SwiftUI
import SwiftData

/// Quick time entry — creates one `ActivityLog` row.
///
/// M1 needs this even though the rich Lesson Planner is M2: without it nothing
/// feeds the coverage ring or the hours report, and the Overview would read
/// "0 of 6 branches covered" all year. The M2 planner will build on these same
/// rows (planned → done), so nothing logged here is throwaway.
struct QuickLogView: View {
    let yearId: UUID
    var initialStudentId: UUID?
    var initialDate: Date = .now

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(filter: #Predicate<Student> { $0.isActive },
           sort: [SortDescriptor(\Student.sortOrder), SortDescriptor(\Student.firstName)])
    private var students: [Student]
    @Query private var subjects: [Subject]

    @State private var studentId: UUID?
    @State private var date = Date.now
    @State private var kind = "lesson"
    @State private var subjectId: UUID?
    @State private var branchKey = Branch.languageArts.rawValue
    @State private var minutesText = "30"
    @State private var title = ""
    @State private var bookTitle = ""
    @State private var activityType = ""
    @State private var location = ""
    @State private var notes = ""
    @FocusState private var minutesFocused: Bool

    private static let kinds = ["lesson", "reading", "pe", "excursion", "instruction"]

    init(yearId: UUID, initialStudentId: UUID? = nil, initialDate: Date = .now) {
        self.yearId = yearId
        self.initialStudentId = initialStudentId
        self.initialDate = initialDate
        _subjects = Query(filter: #Predicate<Subject> {
            $0.schoolYearId == yearId && !$0.isArchived },
                          sort: [SortDescriptor(\.sortOrder)])
    }

    private var studentSubjects: [Subject] {
        subjects.filter { $0.studentId == studentId }
    }

    private var parsedMinutes: Int? {
        Int(minutesText.trimmingCharacters(in: .whitespaces))
    }

    /// What the coverage ring will actually credit — subject's branch wins
    /// unless there's no subject, mirroring BranchCoverageEngine exactly.
    private var effectiveBranch: Branch {
        if let subjectId, let subject = studentSubjects.first(where: { $0.id == subjectId }) {
            return subject.branch
        }
        return Branch(key: branchKey)
    }

    private var canSave: Bool {
        studentId != nil && (parsedMinutes ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if students.count > 1 {
                        Picker("Student", selection: $studentId) {
                            Text("Choose…").tag(nil as UUID?)
                            ForEach(students) { Text($0.displayName).tag($0.id as UUID?) }
                        }
                    }
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    Picker("Type", selection: $kind) {
                        ForEach(Self.kinds, id: \.self) { Text(kindLabel($0)).tag($0) }
                    }
                    HStack {
                        Text("Minutes")
                        Spacer(minLength: 12)
                        TextField("30", text: $minutesText)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .frame(maxWidth: 90)
                            .focused($minutesFocused)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { minutesFocused = true }
                    // Common durations — faster than typing on a phone, and the
                    // reason a parent will actually log at the end of a lesson.
                    HStack(spacing: 8) {
                        ForEach([15, 30, 45, 60, 90], id: \.self) { value in
                            Button("\(value)m") { minutesText = String(value) }
                                .buttonStyle(.bordered)
                                .font(.caption)
                        }
                    }
                }

                Section {
                    Picker("Subject", selection: $subjectId) {
                        Text("None").tag(nil as UUID?)
                        ForEach(studentSubjects) { Text($0.name).tag($0.id as UUID?) }
                    }
                    if subjectId == nil {
                        Picker("Counts toward", selection: $branchKey) {
                            ForEach(Branch.allCases) { branch in
                                Label(branch.displayName, systemImage: branch.symbolName)
                                    .tag(branch.rawValue)
                            }
                        }
                    }
                } header: {
                    Text("Credit")
                } footer: {
                    if effectiveBranch == .other {
                        Text("\"Other\" time counts toward your total hours but toward no branch — it shows as unattributed.")
                    } else {
                        Text("Counts toward \(effectiveBranch.displayName).")
                    }
                }

                Section("Details") {
                    TextField(titlePlaceholder, text: $title)
                    switch kind {
                    case "reading":
                        TextField("Book title", text: $bookTitle)
                    case "pe":
                        TextField("Activity (swim, soccer…)", text: $activityType)
                    case "excursion":
                        TextField("Location", text: $location)
                    default:
                        EmptyView()
                    }
                    TextField("Notes", text: $notes, axis: .vertical)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Log Time")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(!canSave)
                }
            }
            .onAppear {
                studentId = initialStudentId ?? students.first?.id
                date = initialDate
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 520)
        #endif
    }

    private var titlePlaceholder: String {
        switch kind {
        case "reading":   "What was read"
        case "pe":        "What they did"
        case "excursion": "Where you went"
        default:          "What was covered"
        }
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

    private func save() {
        guard let studentId, let minutes = parsedMinutes else { return }
        let log = ActivityLog(studentId: studentId, schoolYearId: yearId, kind: kind,
                              status: "done", date: date,
                              title: title.trimmingCharacters(in: .whitespaces),
                              // Leave branchKey empty when a subject is chosen so the
                              // subject stays the single source of truth for the branch.
                              branchKey: subjectId == nil ? branchKey : "",
                              subjectId: subjectId, minutes: minutes)
        log.bookTitle = bookTitle.trimmingCharacters(in: .whitespaces)
        log.activityType = activityType.trimmingCharacters(in: .whitespaces)
        log.location = location.trimmingCharacters(in: .whitespaces)
        log.notes = notes.trimmingCharacters(in: .whitespaces)
        modelContext.insert(log)

        // A logged day is a day in session — create the attendance row if the
        // parent hasn't marked it, so hours and days never disagree.
        let dayKey = date.dayKey
        let existing = try? modelContext.fetch(FetchDescriptor<AttendanceDay>(
            predicate: #Predicate { $0.studentId == studentId && $0.dayKey == dayKey }))
        if (existing ?? []).isEmpty {
            let day = AttendanceDay(studentId: studentId, schoolYearId: yearId,
                                    date: date, status: "present")
            day.isAuto = true
            modelContext.insert(day)
        }
        try? modelContext.save()
        dismiss()
    }
}
