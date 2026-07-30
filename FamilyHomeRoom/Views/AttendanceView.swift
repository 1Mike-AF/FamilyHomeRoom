import SwiftUI
import SwiftData

/// Click-any-day attendance. Month grid per student; clicking a day cycles
/// present → half → absent → sick → clear. One row per (student, dayKey) —
/// updates edit the existing row rather than inserting (dedup guards the rest).
struct AttendanceView: View {
    let yearId: UUID

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Query(filter: #Predicate<Student> { $0.isActive },
           sort: [SortDescriptor(\Student.sortOrder), SortDescriptor(\Student.firstName)])
    private var students: [Student]
    @Query private var days: [AttendanceDay]

    @State private var displayedMonth: Date = Calendar.current.startOfDay(for: .now)

    private static let cycle = ["present", "half", "absent", "sick", ""]

    init(yearId: UUID) {
        self.yearId = yearId
        _days = Query(filter: #Predicate<AttendanceDay> { $0.schoolYearId == yearId })
    }

    private var selectedStudent: Student? {
        students.first { $0.id == appState.selectedStudentId } ?? students.first
    }

    var body: some View {
        VStack(spacing: 0) {
            if students.isEmpty {
                ContentUnavailableView("Add a student first", systemImage: "person.2",
                                       description: Text("Attendance is tracked per student."))
            } else if let student = selectedStudent {
                header(student)
                Divider()
                ScrollView {
                    monthGrid(student)
                        .padding(16)
                    legend
                        .padding(.bottom, 16)
                }
            }
        }
        .navigationTitle("Attendance")
        .toolbar {
            if students.count > 1 {
                ToolbarItem(placement: .primaryAction) {
                    Picker("Student", selection: studentBinding) {
                        ForEach(students) { Text($0.displayName).tag($0.id as UUID?) }
                    }
                    .pickerStyle(.segmented)
                }
            }
        }
    }

    private var studentBinding: Binding<UUID?> {
        Binding(get: { selectedStudent?.id }, set: { appState.selectedStudentId = $0 })
    }

    @ViewBuilder
    private func header(_ student: Student) -> some View {
        let monthDays = daysInDisplayedMonth()
        let studentDays = days.filter { $0.studentId == student.id }
        let inSession = studentDays.filter(\.countsAsSchoolDay)
        HStack {
            Button {
                shiftMonth(-1)
            } label: {
                Image(systemName: "chevron.left")
            }
            Text(displayedMonth, format: .dateTime.month(.wide).year())
                .font(.title3.weight(.semibold))
                .frame(minWidth: 170)
            Button {
                shiftMonth(1)
            } label: {
                Image(systemName: "chevron.right")
            }
            Spacer()
            let monthKeys = Set(monthDays.map(\.dayKey))
            let monthCount = inSession.filter { monthKeys.contains($0.dayKey) }.count
            Text("\(monthCount) this month · \(Set(inSession.map(\.dayKey)).count) this year")
                .font(.subheadline)
                .foregroundStyle(HRTheme.inkSecondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func monthGrid(_ student: Student) -> some View {
        let dayRows = days.filter { $0.studentId == student.id }
        let byKey = Dictionary(dayRows.map { ($0.dayKey, $0) }, uniquingKeysWith: { a, b in
            a.updatedAt > b.updatedAt ? a : b
        })
        let monthDays = daysInDisplayedMonth()
        let leadingBlanks = leadingBlankCount()

        VStack(spacing: 8) {
            HStack {
                ForEach(["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"], id: \.self) { name in
                    Text(name).font(.caption2.weight(.semibold))
                        .foregroundStyle(HRTheme.inkSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7),
                      spacing: 6) {
                ForEach(0..<leadingBlanks, id: \.self) { _ in Color.clear.frame(height: 46) }
                ForEach(monthDays, id: \.dayKey) { day in
                    dayCell(day, record: byKey[day.dayKey], student: student)
                }
            }
        }
    }

    @ViewBuilder
    private func dayCell(_ day: (date: Date, dayKey: String), record: AttendanceDay?,
                         student: Student) -> some View {
        let status = record?.status ?? ""
        let isToday = day.dayKey == Date.now.dayKey
        Button {
            cycle(day: day, record: record, student: student)
        } label: {
            VStack(spacing: 3) {
                Text(day.date, format: .dateTime.day())
                    .font(.subheadline.weight(isToday ? .bold : .regular))
                    .foregroundStyle(HRTheme.ink)
                Circle()
                    .fill(statusColor(status))
                    .frame(width: 8, height: 8)
                    .opacity(status.isEmpty ? 0 : 1)
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(HRTheme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(isToday ? HRTheme.accent : HRTheme.line,
                                  lineWidth: isToday ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .help(status.isEmpty ? "Not marked" : status.capitalized)
    }

    private var legend: some View {
        HStack(spacing: 14) {
            ForEach(["present", "half", "absent", "sick"], id: \.self) { status in
                HStack(spacing: 4) {
                    Circle().fill(statusColor(status)).frame(width: 8, height: 8)
                    Text(status.capitalized).font(.caption)
                        .foregroundStyle(HRTheme.inkSecondary)
                }
            }
            Text("Click a day to cycle")
                .font(.caption)
                .foregroundStyle(HRTheme.inkSecondary)
        }
    }

    private func statusColor(_ status: String) -> Color {
        switch status {
        case "present":   HRTheme.ok
        case "half":      HRTheme.warn
        case "absent":    HRTheme.alert
        case "sick":      Color(hex: "#8E6AC8")
        case "excursion": HRTheme.accent
        case "holiday", "break", "not_scheduled", "weekend": HRTheme.inkSecondary
        default:          .clear
        }
    }

    private func cycle(day: (date: Date, dayKey: String), record: AttendanceDay?,
                       student: Student) {
        let current = record?.status ?? ""
        let index = Self.cycle.firstIndex(of: current) ?? Self.cycle.count - 1
        let next = Self.cycle[(index + 1) % Self.cycle.count]
        if let record {
            if next.isEmpty {
                modelContext.delete(record)
            } else {
                record.status = next
                record.isAuto = false
                record.updatedAt = .now
            }
        } else if !next.isEmpty {
            modelContext.insert(AttendanceDay(studentId: student.id, schoolYearId: yearId,
                                              date: day.date, status: next))
        }
        try? modelContext.save()
    }

    // MARK: month math

    private func shiftMonth(_ delta: Int) {
        displayedMonth = Calendar.current.date(byAdding: .month, value: delta,
                                               to: displayedMonth) ?? displayedMonth
    }

    private func monthStart() -> Date {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month], from: displayedMonth)
        return calendar.date(from: components) ?? displayedMonth
    }

    private func daysInDisplayedMonth() -> [(date: Date, dayKey: String)] {
        let calendar = Calendar.current
        let start = monthStart()
        let range = calendar.range(of: .day, in: .month, for: start) ?? 1..<29
        return range.compactMap { day in
            guard let date = calendar.date(byAdding: .day, value: day - 1, to: start)
            else { return nil }
            return (date, date.dayKey)
        }
    }

    private func leadingBlankCount() -> Int {
        let weekday = Calendar.current.component(.weekday, from: monthStart())
        return weekday - 1   // grid is Sun-first
    }
}
