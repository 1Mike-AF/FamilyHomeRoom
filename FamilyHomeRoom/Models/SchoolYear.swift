import Foundation
import SwiftData

/// A school year ("2026–2027"). A real row, not a derived date range — years can
/// overlap, and the user decides which year a summer activity belongs to.
/// Never deleted at rollover; `isArchived` hides it from pickers.
@Model
final class SchoolYear {
    var id: UUID = UUID()
    var label: String = ""                      // "2026–2027"
    var startYear: Int = 0                      // 2026 — sort key
    var startDate: Date = Date.now
    var endDate: Date = Date.now
    var isCurrent: Bool = false                 // synced "what year are we in"; ties resolved by newest updatedAt
    var isArchived: Bool = false
    var plannedInstructionalDays: Int = 176     // IL public-school benchmark; drives pacing, user-editable
    var notes: String = ""
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(label: String = "", startYear: Int = 0, startDate: Date = Date.now,
         endDate: Date = Date.now, isCurrent: Bool = false) {
        self.label = label
        self.startYear = startYear
        self.startDate = startDate
        self.endDate = endDate
        self.isCurrent = isCurrent
    }
}

/// Grading/planning period inside a school year.
@Model
final class Term {
    var id: UUID = UUID()
    var schoolYearId: UUID = UUID()
    var name: String = ""                       // "Quarter 1"
    var kind: String = "quarter"                // quarter, semester, trimester, unit, summer
    var startDate: Date = Date.now
    var endDate: Date = Date.now
    var sortOrder: Double = 0
    var sourceId: UUID?                         // rollover origin — makes rollover idempotent
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(schoolYearId: UUID = UUID(), name: String = "", kind: String = "quarter",
         startDate: Date = Date.now, endDate: Date = Date.now, sortOrder: Double = 0) {
        self.schoolYearId = schoolYearId
        self.name = name
        self.kind = kind
        self.startDate = startDate
        self.endDate = endDate
        self.sortOrder = sortOrder
    }
}

/// One row per student per school year — carries the grade level.
@Model
final class Enrollment {
    var id: UUID = UUID()
    var studentId: UUID = UUID()
    var schoolYearId: UUID = UUID()
    var gradeLevel: String = ""                 // PreK, K, 1…12, Ungraded
    var status: String = "enrolled"             // enrolled, withdrawn, graduated, not_enrolled
    var startDate: Date?
    var endDate: Date?
    var notes: String = ""
    var sourceId: UUID?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(studentId: UUID = UUID(), schoolYearId: UUID = UUID(), gradeLevel: String = "") {
        self.studentId = studentId
        self.schoolYearId = schoolYearId
        self.gradeLevel = gradeLevel
    }
}
