import SwiftUI
import SwiftData

/// Student management: unlimited students, each with a profile and a per-year
/// enrollment (grade level). Deleting a student sweeps their whole record
/// trail through CascadeSweeper — after an explicit count-aware confirm.
struct StudentsView: View {
    let yearId: UUID

    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\Student.sortOrder), SortDescriptor(\Student.firstName)])
    private var students: [Student]
    @Query private var enrollments: [Enrollment]

    @State private var editingStudent: Student?
    @State private var showingNewStudent = false
    @State private var deleteCandidate: Student?
    @State private var deleteRecordCount = 0

    init(yearId: UUID) {
        self.yearId = yearId
        _enrollments = Query(filter: #Predicate<Enrollment> { $0.schoolYearId == yearId })
    }

    var body: some View {
        List {
            ForEach(students) { student in
                studentRow(student)
            }
        }
        .navigationTitle("Students")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingNewStudent = true
                } label: {
                    Label("Add Student", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingNewStudent) {
            StudentEditor(yearId: yearId, student: nil)
        }
        .sheet(item: $editingStudent) { student in
            StudentEditor(yearId: yearId, student: student)
        }
        .confirmationDialog(
            "Delete \(deleteCandidate?.displayName ?? "student")?",
            isPresented: Binding(get: { deleteCandidate != nil },
                                 set: { if !$0 { deleteCandidate = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete student and \(deleteRecordCount) records", role: .destructive) {
                if let student = deleteCandidate {
                    try? CascadeSweeper.deleteStudent(student.id, context: modelContext)
                }
                deleteCandidate = nil
            }
            Button("Cancel", role: .cancel) { deleteCandidate = nil }
        } message: {
            Text("This permanently deletes their attendance, grades, logs, portfolio, and support records across ALL school years — on every synced device.")
        }
        .overlay {
            if students.isEmpty {
                ContentUnavailableView {
                    Label("No students yet", systemImage: "person.2")
                } description: {
                    Text("Add each child once — grade levels are set per school year.")
                } actions: {
                    Button("Add Student") { showingNewStudent = true }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    @ViewBuilder
    private func studentRow(_ student: Student) -> some View {
        let enrollment = enrollments.first { $0.studentId == student.id }
        HStack(spacing: 12) {
            Circle().fill(Color(hex: student.colorHex)).frame(width: 12, height: 12)
            VStack(alignment: .leading, spacing: 2) {
                Text(student.fullName.isEmpty ? student.displayName : student.fullName)
                    .font(.headline)
                HStack(spacing: 8) {
                    if let grade = enrollment?.gradeLevel, !grade.isEmpty {
                        Text(gradeDisplay(grade))
                    }
                    if let age = student.age {
                        Text("Age \(age)")
                    }
                    if student.isCompulsoryAge {
                        Text("Compulsory 6–17")
                            .font(.caption2)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(HRTheme.line, in: Capsule())
                    }
                }
                .font(.caption)
                .foregroundStyle(HRTheme.inkSecondary)
            }
            Spacer()
            if !student.isActive {
                Text("Inactive").font(.caption).foregroundStyle(HRTheme.inkSecondary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { editingStudent = student }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                deleteRecordCount = CascadeSweeper.studentRecordCount(student.id, context: modelContext)
                deleteCandidate = student
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                editingStudent = student
            } label: {
                Label("Edit", systemImage: "pencil")
            }
        }
        .contextMenu {
            Button("Edit") { editingStudent = student }
            Button("Delete…", role: .destructive) {
                deleteRecordCount = CascadeSweeper.studentRecordCount(student.id, context: modelContext)
                deleteCandidate = student
            }
        }
    }

    private func gradeDisplay(_ grade: String) -> String {
        switch grade {
        case "PreK", "K", "Ungraded": grade
        default: "Grade \(grade)"
        }
    }
}

struct StudentEditor: View {
    let yearId: UUID
    let student: Student?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var enrollments: [Enrollment]

    @State private var firstName = ""
    @State private var lastName = ""
    @State private var preferredName = ""
    @State private var hasBirthDate = false
    @State private var birthDate = Date.now
    @State private var colorHex = "#4F8EF7"
    @State private var gradeLevel = ""
    @State private var isActive = true

    private static let colors = ["#4F8EF7", "#B96A3C", "#4C8A4C", "#8E6AC8", "#C84C6A", "#3CA9B9"]
    private static let grades = ["PreK", "K"] + (1...12).map(String.init) + ["Ungraded"]

    init(yearId: UUID, student: Student?) {
        self.yearId = yearId
        self.student = student
        _enrollments = Query(filter: #Predicate<Enrollment> { $0.schoolYearId == yearId })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("First name", text: $firstName)
                    TextField("Last name", text: $lastName)
                    TextField("Goes by (optional)", text: $preferredName)
                }
                Section("Details") {
                    Toggle("Birth date", isOn: $hasBirthDate)
                    if hasBirthDate {
                        DatePicker("Born", selection: $birthDate, displayedComponents: .date)
                    }
                    Picker("Grade level (this year)", selection: $gradeLevel) {
                        Text("Not set").tag("")
                        ForEach(Self.grades, id: \.self) { Text(gradeLabel($0)).tag($0) }
                    }
                    Toggle("Active", isOn: $isActive)
                }
                Section("Color") {
                    HStack(spacing: 10) {
                        ForEach(Self.colors, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 26, height: 26)
                                .overlay {
                                    if hex == colorHex {
                                        Image(systemName: "checkmark")
                                            .font(.caption.bold()).foregroundStyle(.white)
                                    }
                                }
                                .onTapGesture { colorHex = hex }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(student == nil ? "New Student" : "Edit Student")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(firstName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 460)
        #endif
    }

    private func load() {
        guard let student else { return }
        firstName = student.firstName
        lastName = student.lastName
        preferredName = student.preferredName
        if student.birthDate != Date.distantPast {
            hasBirthDate = true
            birthDate = student.birthDate
        }
        colorHex = student.colorHex
        isActive = student.isActive
        gradeLevel = enrollments.first { $0.studentId == student.id }?.gradeLevel ?? ""
    }

    private func save() {
        let target: Student
        if let student {
            target = student
        } else {
            target = Student()
            target.sortOrder = Double(((try? modelContext.fetchCount(FetchDescriptor<Student>())) ?? 0) + 1) * 100
            modelContext.insert(target)
        }
        target.firstName = firstName.trimmingCharacters(in: .whitespaces)
        target.lastName = lastName.trimmingCharacters(in: .whitespaces)
        target.preferredName = preferredName.trimmingCharacters(in: .whitespaces)
        target.birthDate = hasBirthDate ? birthDate : Date.distantPast
        target.colorHex = colorHex
        target.isActive = isActive
        target.updatedAt = .now

        // Enrollment row for the viewing year.
        if let enrollment = enrollments.first(where: { $0.studentId == target.id }) {
            enrollment.gradeLevel = gradeLevel
            enrollment.updatedAt = .now
        } else if !gradeLevel.isEmpty {
            modelContext.insert(Enrollment(studentId: target.id, schoolYearId: yearId,
                                           gradeLevel: gradeLevel))
        }
        try? modelContext.save()
        dismiss()
    }

    private func gradeLabel(_ grade: String) -> String {
        switch grade {
        case "PreK", "K", "Ungraded": grade
        default: "Grade \(grade)"
        }
    }
}
