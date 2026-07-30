import Foundation
import SwiftData

/// Key/value app settings (clone of TCC's AppConfig pattern).
///
/// CloudKit can duplicate rows (no unique constraints), so ALL reads go through
/// `latest(_:in:)` — never `first(where:)`. Launch-time dedup keeps the newest
/// `updatedAt` per key.
@Model
final class AppSetting {
    var id: UUID = UUID()
    var key: String = ""
    var value: String = ""
    var updatedAt: Date = Date.now
    var createdAt: Date = Date.now

    init(key: String = "", value: String = "") {
        self.key = key
        self.value = value
    }

    // Well-known keys
    static let activeSchoolYearId = "active_school_year_id"
    static let coverageRule = "coverage_rule"                    // minutes, activities, any
    static let coverageMinMinutes = "coverage_min_minutes"       // default 600
    static let coverageMinActivities = "coverage_min_activities" // default 5
    static let includeSupportInCoverage = "include_support_in_coverage" // "1"/"0", default 0
    static let defaultGradingScaleId = "default_grading_scale_id"
    static let weekStart = "week_start"                          // monday, sunday
    static let reportIncludeClinicalNotes = "report_include_clinical_notes" // RESET TO "0" EVERY LAUNCH
    static let rolloverRuns = "rollover_runs"
    static let seededVersion = "seeded_version"

    /// The one legal way to read a setting — newest row wins across CloudKit duplicates.
    static func latest(_ key: String, in settings: [AppSetting]) -> AppSetting? {
        settings.filter { $0.key == key }.max { $0.updatedAt < $1.updatedAt }
    }

    static func value(_ key: String, in settings: [AppSetting], default def: String = "") -> String {
        latest(key, in: settings)?.value ?? def
    }
}
