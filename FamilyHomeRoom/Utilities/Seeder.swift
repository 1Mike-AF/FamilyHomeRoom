import Foundation
import SwiftData

/// First-run seeding: a school year, the default grading scale, and the
/// Illinois-preset metric goals. Idempotent — guarded by the seeded_version
/// setting AND per-row existence checks, because CloudKit may deliver another
/// device's seeds after this device already seeded (dedup cleans up the rest).
@MainActor
enum Seeder {
    static let version = "1"

    static func seedIfNeeded(context: ModelContext) {
        let settings = (try? context.fetch(FetchDescriptor<AppSetting>())) ?? []
        guard AppSetting.value(AppSetting.seededVersion, in: settings) != version else { return }

        // --- School year: assume Aug 15 – May 31 around today; fully editable.
        let years = (try? context.fetch(FetchDescriptor<SchoolYear>())) ?? []
        var yearId: UUID
        if let existing = years.max(by: { $0.startYear < $1.startYear }) {
            yearId = existing.id
        } else {
            let calendar = Calendar.current
            let now = Date.now
            let thisYear = calendar.component(.year, from: now)
            let month = calendar.component(.month, from: now)
            let startYear = month >= 6 ? thisYear : thisYear - 1
            let start = calendar.date(from: DateComponents(year: startYear, month: 8, day: 15)) ?? now
            let end = calendar.date(from: DateComponents(year: startYear + 1, month: 5, day: 31)) ?? now
            let year = SchoolYear(label: "\(startYear)–\(startYear + 1)",
                                  startYear: startYear, startDate: start, endDate: end,
                                  isCurrent: true)
            context.insert(year)
            yearId = year.id
        }

        // --- Default grading scale.
        let scales = (try? context.fetch(FetchDescriptor<GradingScale>())) ?? []
        if scales.isEmpty {
            let scale = GradingScale(name: "Standard", isDefault: true,
                                     bandsJSON: GradingScale.defaultBandsJSON)
            context.insert(scale)
        }

        // --- Illinois-preset metric goals (176 days, 880 h ≈ 5 h/day).
        // These are the USER'S goals (disclaimerKey == "user_goal"), pre-filled
        // with the public-school benchmark — never a legal requirement.
        let goals = (try? context.fetch(FetchDescriptor<MetricGoal>())) ?? []
        if goals.isEmpty {
            let presets: [(key: String, value: Double, unit: String)] = [
                ("days_in_session", 176, "days"),
                ("instructional_hours", 880, "hours"),
                ("pe_minutes", 3600, "minutes"),        // ~100 min/week × 36 weeks
                ("reading_minutes", 5400, "minutes"),   // ~150 min/week × 36 weeks
            ]
            for (index, preset) in presets.enumerated() {
                context.insert(MetricGoal(schoolYearId: yearId, metricKey: preset.key,
                                          targetValue: preset.value, unit: preset.unit,
                                          sortOrder: Double(index + 1) * 100))
            }
        }

        // --- Coverage defaults.
        let defaults: [(String, String)] = [
            (AppSetting.coverageRule, "minutes"),
            (AppSetting.coverageMinMinutes, "600"),
            (AppSetting.coverageMinActivities, "5"),
            (AppSetting.includeSupportInCoverage, "0"),
            (AppSetting.reportIncludeClinicalNotes, "0"),
            (AppSetting.seededVersion, version),
        ]
        for (key, value) in defaults where AppSetting.latest(key, in: settings) == nil {
            context.insert(AppSetting(key: key, value: value))
        }

        try? context.save()
    }
}
