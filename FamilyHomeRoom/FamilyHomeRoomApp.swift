import SwiftUI
import SwiftData

@main
struct FamilyHomeRoomApp: App {
    /// Single shared container — created once in HomeRoomStore.
    let sharedModelContainer: ModelContainer = HomeRoomStore.shared

    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState)
                .tint(HRTheme.accent)
                .task {
                    LaunchMaintenance.run(context: sharedModelContainer.mainContext)
                    Seeder.seedIfNeeded(context: sharedModelContainer.mainContext)
                    appState.resolveViewingYear(context: sharedModelContainer.mainContext)
                }
        }
        .modelContainer(sharedModelContainer)
        #if os(macOS)
        .defaultSize(width: 1180, height: 760)
        #endif
    }
}

/// Cross-view UI state. The VIEWING year is device-local on purpose — syncing
/// it would make the Mac's screen jump when the iPad opens last year.
@Observable @MainActor
final class AppState {
    var viewingYearId: UUID? {
        didSet {
            UserDefaults.standard.set(viewingYearId?.uuidString ?? "", forKey: "viewing_school_year_id")
        }
    }
    var selectedStudentId: UUID? {
        didSet {
            UserDefaults.standard.set(selectedStudentId?.uuidString ?? "", forKey: "selected_student_id")
        }
    }
    /// True when CloudKit fell back to local-only (shown honestly in the UI).
    var isLocalOnly: Bool { HomeRoomStore.didFallBackToLocalOnly }

    init() {
        if let stored = UserDefaults.standard.string(forKey: "viewing_school_year_id"),
           let id = UUID(uuidString: stored) {
            viewingYearId = id
        }
        if let stored = UserDefaults.standard.string(forKey: "selected_student_id"),
           let id = UUID(uuidString: stored) {
            selectedStudentId = id
        }
    }

    /// Seed the viewing year from the synced isCurrent flag on first launch,
    /// and heal it if the stored year no longer exists.
    func resolveViewingYear(context: ModelContext) {
        let years = (try? context.fetch(FetchDescriptor<SchoolYear>())) ?? []
        if let id = viewingYearId, years.contains(where: { $0.id == id }) { return }
        let current = years.filter(\.isCurrent).max { $0.updatedAt < $1.updatedAt }
        viewingYearId = (current ?? years.max { $0.startYear < $1.startYear })?.id
    }
}
