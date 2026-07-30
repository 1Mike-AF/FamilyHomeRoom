import Foundation
import SwiftData

/// Single source of truth for the SwiftData container (TCC's TCCStore pattern).
///
/// The live store resides in the App Group container so future widgets/intents
/// can share it without a data migration. CloudKit private-database sync is
/// `.automatic`; if CloudKit init fails (no iCloud account, entitlement issues)
/// we fall back to a local-only store and set `didFallBackToLocalOnly` so the
/// UI can say so honestly instead of pretending to sync.
enum HomeRoomStore {
    static let appGroupID = "group.com.mikeaf.familyhomeroom"

    /// One container per process. Every view and every future intent reads and
    /// writes through this instance — never open a second container.
    static let shared: ModelContainer = makeContainer()

    /// True if CloudKit init failed and we fell back to local-only storage.
    nonisolated(unsafe) private(set) static var didFallBackToLocalOnly = false

    static let schema = Schema([
        SchoolYear.self,
        Term.self,
        Student.self,
        Enrollment.self,
        Subject.self,
        GradingScale.self,
        Assignment.self,
        CurriculumItem.self,
        ActivityLog.self,
        AttendanceDay.self,
        CalendarEvent.self,
        LearningGoal.self,
        MetricGoal.self,
        EvidenceLink.self,
        PortfolioItem.self,
        ReportSnapshot.self,
        SupportProvider.self,
        SupportSession.self,
        AppSetting.self,
    ])

    private static func makeContainer() -> ModelContainer {
        // SwiftData traps (fatalError, not a catchable throw) when the app-group
        // entitlement is missing — so probe availability BEFORE building any
        // group-container configuration. Unsigned dev/test builds land here.
        let groupAvailable = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID) != nil

        // Preferred → least preferred. Each fallback exists for a real case:
        //  1. group + CloudKit — production.
        //  2. group, local-only — signed but no iCloud account; same store file,
        //     syncs on a later launch once CloudKit is available.
        //  3. default location, local-only — unsigned dev/test builds where the
        //     App Group container itself is unavailable.
        //  4. in-memory — last resort so the app NEVER crashes at boot.
        var attempts: [(ModelConfiguration, localOnly: Bool)] = []
        if groupAvailable {
            attempts.append((ModelConfiguration(schema: schema,
                                                groupContainer: .identifier(appGroupID),
                                                cloudKitDatabase: .automatic), false))
            attempts.append((ModelConfiguration(schema: schema,
                                                groupContainer: .identifier(appGroupID),
                                                cloudKitDatabase: .none), true))
        }
        attempts.append((ModelConfiguration(schema: schema,
                                            groupContainer: .none,
                                            cloudKitDatabase: .none), true))
        attempts.append((ModelConfiguration(schema: schema,
                                            isStoredInMemoryOnly: true), true))

        for (config, localOnly) in attempts {
            if let container = try? ModelContainer(for: schema, configurations: [config]) {
                didFallBackToLocalOnly = localOnly
                return container
            }
        }
        // Unreachable in practice — in-memory cannot fail to open.
        fatalError("FamilyHomeRoom could not open any data store")
    }
}
