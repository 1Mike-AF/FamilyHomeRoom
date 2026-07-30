import Foundation

/// The six Illinois "branches of education" (105 ILCS 5/27-1), plus `other`.
///
/// Code-only enum — never a stored property type. Models store `branchKey: String`
/// and views/engines resolve through `Branch(key:)`. This is the app's compliance
/// backbone: every loggable activity resolves to exactly one branch so the
/// Overview coverage ring can answer "are all six being taught this year?"
enum Branch: String, CaseIterable, Identifiable, Codable, Sendable {
    case languageArts   = "language_arts"
    case mathematics    = "mathematics"
    case sciences       = "sciences"          // biological and physical sciences
    case socialSciences = "social_sciences"
    case fineArts       = "fine_arts"
    case physicalHealth = "physical_health"   // physical development and health
    case other          = "other"             // not one of the six; excluded from coverage

    var id: String { rawValue }

    /// The six statutory branches, in display order. Excludes `.other`.
    static var six: [Branch] {
        [.languageArts, .mathematics, .sciences, .socialSciences, .fineArts, .physicalHealth]
    }

    init(key: String) {
        self = Branch(rawValue: key) ?? .other
    }

    /// Short UI name.
    var displayName: String {
        switch self {
        case .languageArts:   "Language Arts"
        case .mathematics:    "Mathematics"
        case .sciences:       "Sciences"
        case .socialSciences: "Social Sciences"
        case .fineArts:       "Fine Arts"
        case .physicalHealth: "PE & Health"
        case .other:          "Other"
        }
    }

    /// Exact statutory phrase — used in report headers.
    var statutoryName: String {
        switch self {
        case .languageArts:   "Language arts"
        case .mathematics:    "Mathematics"
        case .sciences:       "Biological and physical sciences"
        case .socialSciences: "Social sciences"
        case .fineArts:       "Fine arts"
        case .physicalHealth: "Physical development and health"
        case .other:          "Other"
        }
    }

    var symbolName: String {
        switch self {
        case .languageArts:   "text.book.closed"
        case .mathematics:    "x.squareroot"
        case .sciences:       "atom"
        case .socialSciences: "globe.americas"
        case .fineArts:       "paintpalette"
        case .physicalHealth: "figure.run"
        case .other:          "tray"
        }
    }
}

extension UUID {
    /// Sentinel meaning "applies to all students". Used instead of an optional FK
    /// because `#Predicate` over optional UUIDs is unreliable in SwiftData.
    static let allStudents = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
}

extension Date {
    /// Authoritative day identity ("2025-09-08") — time-zone/DST-safe dedup key.
    /// The `date` property on models is display/sort only; `dayKey` is truth.
    var dayKey: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: self)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
