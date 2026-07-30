import SwiftUI
import SwiftData

/// Subjects & Grades: per-student subjects mapped to Illinois branches, with
/// assignments that auto-calculate a letter grade. The "Grade breakdown"
/// sheet shows raw vs rounded percent and renormalized weights — the honesty
/// window that pre-empts "why is my 89.5 a B?".
struct SubjectsView: View {
    let yearId: UUID

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Query(filter: #Predicate<Student> { $0.isActive },
           sort: [SortDescriptor(\Student.sortOrder), SortDescriptor(\Student.firstName)])
    private var students: [Student]
    @Query private var subjects: [Subject]
    @Query private var assignments: [Assignment]
    @Query private var scales: [GradingScale]

    @State private var editingSubject: Subject?
    @State private var showingNewSubject = false

    init(yearId: UUID) {
        self.yearId = yearId
        _subjects = Query(filter: #Predicate<Subject> { $0.schoolYearId == yearId },
                          sort: [SortDescriptor(\.sortOrder), SortDescriptor(\.name)])
        _assignments = Query(filter: #Predicate<Assignment> { $0.schoolYearId == yearId })
    }

    private var selectedStudent: Student? {
        students.first { $0.id == appState.selectedStudentId } ?? students.first
    }

    private var defaultScale: GradingScale? {
        scales.first { $0.isDefault } ?? scales.first
    }

    var body: some View {
        Group {
            if students.isEmpty {
                ContentUnavailableView("Add a student first", systemImage: "person.2",
                                       description: Text("Subjects belong to a student and school year."))
            } else if let student = selectedStudent {
                subjectList(student)
            }
        }
        .navigationTitle("Subjects & Grades")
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
                    showingNewSubject = true
                } label: {
                    Label("Add Subject", systemImage: "plus")
                }
                .disabled(selectedStudent == nil)
            }
        }
        .sheet(isPresented: $showingNewSubject) {
            if let student = selectedStudent {
                SubjectEditor(yearId: yearId, studentId: student.id, subject: nil)
            }
        }
        .sheet(item: $editingSubject) { subject in
            SubjectEditor(yearId: yearId, studentId: subject.studentId, subject: subject)
        }
    }

    private var studentBinding: Binding<UUID?> {
        Binding(get: { selectedStudent?.id }, set: { appState.selectedStudentId = $0 })
    }

    @ViewBuilder
    private func subjectList(_ student: Student) -> some View {
        let studentSubjects = subjects.filter { $0.studentId == student.id && !$0.isArchived }
        if studentSubjects.isEmpty {
            ContentUnavailableView {
                Label("No subjects yet", systemImage: "books.vertical")
            } description: {
                Text("Add each subject and map it to an Illinois branch — the Overview ring is computed from these.")
            } actions: {
                Button("Add Subject") { showingNewSubject = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            List {
                ForEach(Branch.allCases.filter { branch in
                    studentSubjects.contains { $0.branchKey == branch.rawValue }
                }) { branch in
                    Section {
                        ForEach(studentSubjects.filter { $0.branchKey == branch.rawValue }) { subject in
                            NavigationLink {
                                SubjectDetailView(subject: subject, scale: scaleFor(subject))
                            } label: {
                                subjectRow(subject)
                            }
                        }
                    } header: {
                        Label(branch.displayName, systemImage: branch.symbolName)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func subjectRow(_ subject: Subject) -> some View {
        let subjectAssignments = assignments.filter { $0.subjectId == subject.id }
        let result = gradeResult(subject, assignments: subjectAssignments)
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(subject.name).font(.body)
                Text("\(subjectAssignments.filter { $0.status == "graded" }.count) graded of \(subjectAssignments.count) assignments")
                    .font(.caption)
                    .foregroundStyle(HRTheme.inkSecondary)
            }
            Spacer()
            if let letter = result.letter, let percent = result.roundedPercent {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(letter).font(.title3.weight(.bold)).foregroundStyle(HRTheme.accent)
                    Text("\(percent, format: .number.precision(.fractionLength(1)))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(HRTheme.inkSecondary)
                }
            } else {
                Text("—").foregroundStyle(HRTheme.inkSecondary)
            }
        }
        .contextMenu {
            Button("Edit Subject") { editingSubject = subject }
            Button("Delete Subject…", role: .destructive) {
                try? CascadeSweeper.deleteSubject(subject.id, context: modelContext)
            }
        }
    }

    private func scaleFor(_ subject: Subject) -> GradingScale? {
        if let id = subject.gradingScaleId {
            return scales.first { $0.id == id } ?? defaultScale
        }
        return defaultScale
    }

    private func gradeResult(_ subject: Subject, assignments: [Assignment]) -> GradeResult {
        let snapshots = assignments.map {
            AssignmentSnapshot(subjectId: $0.subjectId, termId: $0.termId,
                               category: $0.category, status: $0.status,
                               pointsEarned: $0.pointsEarned, pointsPossible: $0.pointsPossible,
                               weightMultiplier: $0.weightMultiplier,
                               isExtraCredit: $0.isExtraCredit)
        }
        let scale = scaleFor(subject)
        return GradeEngine.grade(assignments: snapshots,
                                 weightsJSON: subject.weightsJSON,
                                 bandsJSON: scale?.bandsJSON ?? GradingScale.defaultBandsJSON,
                                 roundingRule: scale?.roundingRule ?? "half_up",
                                 decimalPlaces: scale?.decimalPlaces ?? 1)
    }
}

// MARK: - Subject detail (assignments + breakdown)

struct SubjectDetailView: View {
    let subject: Subject
    let scale: GradingScale?

    @Environment(\.modelContext) private var modelContext
    @Query private var assignments: [Assignment]
    @State private var editingAssignment: Assignment?
    @State private var showingNewAssignment = false
    @State private var showingBreakdown = false

    init(subject: Subject, scale: GradingScale?) {
        self.subject = subject
        self.scale = scale
        let subjectId = subject.id
        _assignments = Query(filter: #Predicate<Assignment> { $0.subjectId == subjectId },
                             sort: [SortDescriptor(\.dueDate, order: .reverse),
                                    SortDescriptor(\.createdAt, order: .reverse)])
    }

    private var result: GradeResult {
        let snapshots = assignments.map {
            AssignmentSnapshot(subjectId: $0.subjectId, termId: $0.termId,
                               category: $0.category, status: $0.status,
                               pointsEarned: $0.pointsEarned, pointsPossible: $0.pointsPossible,
                               weightMultiplier: $0.weightMultiplier,
                               isExtraCredit: $0.isExtraCredit)
        }
        return GradeEngine.grade(assignments: snapshots,
                                 weightsJSON: subject.weightsJSON,
                                 bandsJSON: scale?.bandsJSON ?? GradingScale.defaultBandsJSON,
                                 roundingRule: scale?.roundingRule ?? "half_up",
                                 decimalPlaces: scale?.decimalPlaces ?? 1)
    }

    var body: some View {
        List {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Current grade").font(.caption).foregroundStyle(HRTheme.inkSecondary)
                        if let letter = result.letter, let percent = result.roundedPercent {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(letter).font(.system(size: 34, weight: .bold, design: .rounded))
                                    .foregroundStyle(HRTheme.accent)
                                Text("\(percent, format: .number.precision(.fractionLength(1)))%")
                                    .font(.title3.monospacedDigit())
                                    .foregroundStyle(HRTheme.inkSecondary)
                            }
                        } else {
                            Text("No graded work yet").font(.headline)
                                .foregroundStyle(HRTheme.inkSecondary)
                        }
                    }
                    Spacer()
                    Button("Grade breakdown") { showingBreakdown = true }
                        .disabled(result.gradedCount == 0)
                }
            }
            Section("Assignments") {
                if assignments.isEmpty {
                    Text("No assignments yet — add the first one.")
                        .foregroundStyle(HRTheme.inkSecondary)
                }
                ForEach(assignments) { assignment in
                    assignmentRow(assignment)
                }
            }
        }
        .navigationTitle(subject.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingNewAssignment = true
                } label: {
                    Label("Add Assignment", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingNewAssignment) {
            AssignmentEditor(subject: subject, assignment: nil)
        }
        .sheet(item: $editingAssignment) { assignment in
            AssignmentEditor(subject: subject, assignment: assignment)
        }
        .sheet(isPresented: $showingBreakdown) {
            GradeBreakdownSheet(result: result, scale: scale)
        }
    }

    @ViewBuilder
    private func assignmentRow(_ assignment: Assignment) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(assignment.title.isEmpty ? "Untitled" : assignment.title)
                HStack(spacing: 6) {
                    if !assignment.category.isEmpty {
                        Text(assignment.category.capitalized)
                    }
                    if let due = assignment.dueDate {
                        Text(due, format: .dateTime.month(.abbreviated).day())
                    }
                    if assignment.isExtraCredit { Text("Extra credit") }
                }
                .font(.caption)
                .foregroundStyle(HRTheme.inkSecondary)
            }
            Spacer()
            if assignment.status == "graded" {
                Text("\(assignment.pointsEarned, format: .number.precision(.fractionLength(0...1)))/\(assignment.pointsPossible, format: .number.precision(.fractionLength(0...1)))")
                    .font(.subheadline.monospacedDigit())
            } else {
                Text(assignment.status.capitalized)
                    .font(.caption)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(HRTheme.line, in: Capsule())
                    .foregroundStyle(HRTheme.inkSecondary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { editingAssignment = assignment }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                modelContext.delete(assignment)
                try? modelContext.save()
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}

// MARK: - Grade breakdown sheet

/// Raw percent, rounded percent, and renormalized weights side by side.
struct GradeBreakdownSheet: View {
    let result: GradeResult
    let scale: GradingScale?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Result") {
                    LabeledContent("Raw percent") {
                        Text("\(result.rawPercent ?? 0, format: .number.precision(.fractionLength(3)))%")
                            .monospacedDigit()
                    }
                    LabeledContent("Rounded (\(scale?.roundingRule ?? "half_up"), \(scale?.decimalPlaces ?? 1) dp)") {
                        Text("\(result.roundedPercent ?? 0, format: .number.precision(.fractionLength(1)))%")
                            .monospacedDigit()
                    }
                    LabeledContent("Letter") { Text(result.letter ?? "—") }
                    LabeledContent("Graded assignments") { Text("\(result.gradedCount)") }
                }
                if !result.categories.isEmpty {
                    Section {
                        ForEach(result.categories) { category in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(category.category.capitalized)
                                    Spacer()
                                    Text("\(category.percent, format: .number.precision(.fractionLength(1)))%")
                                        .monospacedDigit()
                                }
                                Text("weight \(category.weight, format: .number.precision(.fractionLength(2))) → \(category.normalizedWeight, format: .number.precision(.fractionLength(2))) after renormalizing · \(category.earned, format: .number.precision(.fractionLength(0)))/\(category.possible, format: .number.precision(.fractionLength(0))) pts")
                                    .font(.caption)
                                    .foregroundStyle(HRTheme.inkSecondary)
                            }
                        }
                    } header: {
                        Text("Categories")
                    } footer: {
                        Text("Weights renormalize across categories that have graded work — an empty category never drags the grade down.")
                    }
                }
            }
            .navigationTitle("Grade breakdown")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 400)
        #endif
    }
}

// MARK: - Editors

struct SubjectEditor: View {
    let yearId: UUID
    let studentId: UUID
    let subject: Subject?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var branchKey = Branch.languageArts.rawValue

    var body: some View {
        NavigationStack {
            Form {
                TextField("Subject name", text: $name)
                Picker("Illinois branch", selection: $branchKey) {
                    ForEach(Branch.allCases) { branch in
                        Label(branch.displayName, systemImage: branch.symbolName)
                            .tag(branch.rawValue)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(subject == nil ? "New Subject" : "Edit Subject")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let subject {
                    name = subject.name
                    branchKey = subject.branchKey
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 240)
        #endif
    }

    private func save() {
        if let subject {
            subject.name = name.trimmingCharacters(in: .whitespaces)
            subject.branchKey = branchKey
            subject.updatedAt = .now
        } else {
            let count = (try? modelContext.fetchCount(FetchDescriptor<Subject>())) ?? 0
            let new = Subject(studentId: studentId, schoolYearId: yearId,
                              name: name.trimmingCharacters(in: .whitespaces),
                              branchKey: branchKey, sortOrder: Double(count + 1) * 100)
            modelContext.insert(new)
        }
        try? modelContext.save()
        dismiss()
    }
}

struct AssignmentEditor: View {
    let subject: Subject
    let assignment: Assignment?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var category = ""
    @State private var status = "assigned"
    // Points are String-backed and parsed on save: a number-formatted TextField
    // reformats on every keystroke, which can drop digits mid-entry. A silently
    // wrong grade is the worst bug this app could ship.
    @State private var pointsEarnedText = "0"
    @State private var pointsPossibleText = "100"
    @State private var isExtraCredit = false
    @State private var hasDueDate = false
    @State private var dueDate = Date.now
    @FocusState private var focusedField: PointsField?

    enum PointsField: Hashable { case possible, earned }

    private var parsedEarned: Double? { Double(pointsEarnedText.trimmingCharacters(in: .whitespaces)) }
    private var parsedPossible: Double? { Double(pointsPossibleText.trimmingCharacters(in: .whitespaces)) }

    private var pointsAreValid: Bool {
        guard let possible = parsedPossible, possible >= 0 else { return false }
        guard status == "graded" else { return true }
        guard let earned = parsedEarned, earned >= 0 else { return false }
        return true
    }

    private static let categories = ["", "homework", "quiz", "test", "project", "participation", "final"]
    private static let statuses = ["assigned", "submitted", "graded", "excused", "missing"]

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                Picker("Category", selection: $category) {
                    ForEach(Self.categories, id: \.self) { value in
                        Text(value.isEmpty ? "None" : value.capitalized).tag(value)
                    }
                }
                Picker("Status", selection: $status) {
                    ForEach(Self.statuses, id: \.self) { Text($0.capitalized).tag($0) }
                }
                Toggle("Due date", isOn: $hasDueDate)
                if hasDueDate {
                    DatePicker("Due", selection: $dueDate, displayedComponents: .date)
                }
                Section {
                    numberRow("Possible", placeholder: "100",
                              text: $pointsPossibleText, field: .possible)
                    if status == "graded" {
                        numberRow("Earned", placeholder: "0",
                                  text: $pointsEarnedText, field: .earned)
                    }
                    Toggle("Extra credit", isOn: $isExtraCredit)
                } header: {
                    Text("Points")
                } footer: {
                    if !pointsAreValid {
                        Text("Enter a number for points.").foregroundStyle(HRTheme.alert)
                    } else if status == "graded", let earned = parsedEarned,
                              let possible = parsedPossible, !isExtraCredit, earned > possible {
                        Text("Earned is more than possible — allowed, but check it's intended.")
                            .foregroundStyle(HRTheme.warn)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(assignment == nil ? "New Assignment" : "Edit Assignment")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty
                                  || !pointsAreValid)
                }
            }
            .onAppear(perform: load)
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 420)
        #endif
    }

    /// Tapping anywhere on the row focuses the field — a 90pt number field is a
    /// small target, and a missed tap on a grade entry is worse than on most.
    @ViewBuilder
    private func numberRow(_ label: String, placeholder: String,
                           text: Binding<String>, field: PointsField) -> some View {
        HStack {
            Text(label)
            Spacer(minLength: 12)
            TextField(placeholder, text: text)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(maxWidth: 90)
                .focused($focusedField, equals: field)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
        }
        .contentShape(Rectangle())
        .onTapGesture { focusedField = field }
    }

    private func load() {
        guard let assignment else { return }
        title = assignment.title
        category = assignment.category
        status = assignment.status
        pointsEarnedText = Self.numberText(assignment.pointsEarned)
        pointsPossibleText = Self.numberText(assignment.pointsPossible)
        isExtraCredit = assignment.isExtraCredit
        if let due = assignment.dueDate {
            hasDueDate = true
            dueDate = due
        }
    }

    /// Trailing ".0" is noise on a points field — show 92, not 92.0.
    private static func numberText(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }

    private func save() {
        let target: Assignment
        if let assignment {
            target = assignment
        } else {
            target = Assignment(studentId: subject.studentId, schoolYearId: subject.schoolYearId,
                                subjectId: subject.id)
            modelContext.insert(target)
        }
        target.title = title.trimmingCharacters(in: .whitespaces)
        target.category = category
        target.status = status
        target.pointsEarned = parsedEarned ?? 0
        target.pointsPossible = parsedPossible ?? 100
        target.isExtraCredit = isExtraCredit
        target.dueDate = hasDueDate ? dueDate : nil
        if status == "graded" && target.gradedDate == nil { target.gradedDate = .now }
        target.updatedAt = .now
        try? modelContext.save()
        dismiss()
    }
}
