import SwiftUI
import SwiftData

/// The 15 sections. Core School destinations plus Hours Tracker are live; the
/// rest are placeholders that name their milestone so the sidebar shows the
/// full shape from day one.
enum AppSection: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case students = "Students"
    case attendance = "Attendance"
    case subjects = "Subjects & Grades"
    case reports = "Reports"
    // Daily logs — Hours Tracker is live; remaining destinations are M2.
    case lessonPlanner = "Lesson Planner"
    case hours = "Hours Tracker"
    case reading = "Reading Log"
    case pe = "PE Log"
    case calendar = "Calendar"
    // M3
    case portfolio = "Portfolio"
    case curriculum = "Curriculum"
    case goals = "Goals & Standards"
    case excursions = "Excursions"
    case support = "Support Services"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .overview:      "gauge.with.dots.needle.50percent"
        case .students:      "person.2"
        case .attendance:    "checkmark.circle"
        case .subjects:      "books.vertical"
        case .reports:       "doc.text"
        case .lessonPlanner: "square.grid.3x3.square"
        case .hours:         "clock"
        case .reading:       "book"
        case .pe:            "figure.run"
        case .calendar:      "calendar"
        case .portfolio:     "folder"
        case .curriculum:    "list.clipboard"
        case .goals:         "target"
        case .excursions:    "mappin.and.ellipse"
        case .support:       "heart.text.square"
        }
    }

    /// Which milestone ships this section — nil means available now.
    var pendingMilestone: String? {
        switch self {
        case .overview, .students, .attendance, .subjects, .reports, .hours: nil
        case .lessonPlanner, .reading, .pe, .calendar: "M2"
        case .portfolio, .curriculum, .goals, .excursions, .support: "M3"
        }
    }

    static let planGroup: [AppSection] = [.overview, .students, .attendance, .subjects, .reports]
    static let dailyGroup: [AppSection] = [.lessonPlanner, .hours, .reading, .pe, .calendar]
    static let depthGroup: [AppSection] = [.portfolio, .curriculum, .goals, .excursions, .support]
}

struct ContentView: View {
    @Environment(AppState.self) private var appState
    @Query(sort: \SchoolYear.startYear, order: .reverse) private var years: [SchoolYear]
    @State private var selection: AppSection? = .overview

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("School") {
                    ForEach(AppSection.planGroup) { sectionRow($0) }
                }
                Section("Daily Logs") {
                    ForEach(AppSection.dailyGroup) { sectionRow($0) }
                }
                Section("Records") {
                    ForEach(AppSection.depthGroup) { sectionRow($0) }
                }
            }
            .navigationTitle("HomeRoom")
            .navigationSplitViewColumnWidth(min: 190, ideal: 220)
            .safeAreaInset(edge: .bottom) { sidebarFooter }
        } detail: {
            detailView
                .background(HRTheme.page)
        }
    }

    @ViewBuilder
    private func sectionRow(_ section: AppSection) -> some View {
        Label {
            HStack {
                Text(section.rawValue)
                if let milestone = section.pendingMilestone {
                    Spacer()
                    Text(milestone)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(HRTheme.line, in: Capsule())
                        .foregroundStyle(HRTheme.inkSecondary)
                }
            }
        } icon: {
            Image(systemName: section.symbolName)
        }
        .tag(section)
    }

    /// Pinned above the sidebar list. Needs an opaque background and a top
    /// divider — a bare `safeAreaInset` lets list rows scroll through it.
    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: 4) {
            Divider()
            if let year = viewingYear {
                HStack(spacing: 4) {
                    Picker("School year", selection: yearBinding) {
                        ForEach(years.filter { !$0.isArchived }) { y in
                            Text(y.label.isEmpty ? "Year \(y.startYear)" : y.label).tag(y.id as UUID?)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .font(.caption)
                    if year.isCurrent {
                        Text("· current")
                            .font(.caption2)
                            .foregroundStyle(HRTheme.inkSecondary)
                    }
                }
            }
            if appState.isLocalOnly {
                Label("Local only — iCloud unavailable", systemImage: "icloud.slash")
                    .font(.caption2)
                    .foregroundStyle(HRTheme.warn)
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    private var viewingYear: SchoolYear? {
        years.first { $0.id == appState.viewingYearId } ?? years.first
    }

    private var yearBinding: Binding<UUID?> {
        Binding(
            get: { viewingYear?.id },
            set: { appState.viewingYearId = $0 }
        )
    }

    @ViewBuilder
    private var detailView: some View {
        if let yearId = viewingYear?.id {
            switch selection ?? .overview {
            case .overview:   OverviewView(yearId: yearId)
            case .students:   StudentsView(yearId: yearId)
            case .attendance: AttendanceView(yearId: yearId)
            case .subjects:   SubjectsView(yearId: yearId)
            case .reports:    ReportsView(yearId: yearId)
            case .hours:      HoursTrackerView(yearId: yearId)
            default:
                PlaceholderView(section: selection ?? .overview)
            }
        } else {
            ContentUnavailableView("Setting up…", systemImage: "graduationcap",
                                   description: Text("Creating your first school year."))
        }
    }
}

/// M2/M3 sections — named and dated rather than hidden, so the sidebar shows
/// the finished shape of the app from the first launch.
struct PlaceholderView: View {
    let section: AppSection

    var body: some View {
        ContentUnavailableView {
            Label(section.rawValue, systemImage: section.symbolName)
        } description: {
            Text("Coming in \(section.pendingMilestone ?? "a later") milestone. The data model is already in place — nothing logged elsewhere will be lost.")
        }
    }
}
