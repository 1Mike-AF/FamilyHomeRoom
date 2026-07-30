import Foundation
import SwiftData

/// A learning goal, objective, or standard tracked to mastery.
@Model
final class LearningGoal {
    var id: UUID = UUID()
    var studentId: UUID = UUID()
    var schoolYearId: UUID = UUID()
    var subjectId: UUID?
    var branchKey: String = ""
    var title: String = ""
    var detail: String = ""
    var kind: String = "goal"                   // goal, objective, standard, iep_goal, milestone
    var standardCode: String = ""               // "CCSS.ELA-LITERACY.RL.4.1"
    var standardSource: String = ""             // custom, ccss, ngss, state, iep, other
    var targetDate: Date?
    var status: String = "not_started"          // not_started, in_progress, met, partially_met, deferred, dropped
    var masteryLevel: String = ""               // emerging, developing, proficient, mastery
    var progressPercent: Double = 0
    var reviewedAt: Date?
    var sortOrder: Double = 0
    var sourceId: UUID?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(studentId: UUID = UUID(), schoolYearId: UUID = UUID(), title: String = "",
         kind: String = "goal") {
        self.studentId = studentId
        self.schoolYearId = schoolYearId
        self.title = title
        self.kind = kind
    }
}

/// A user-set target for one metric (days, hours, PE minutes…).
/// `disclaimerKey` is a data property, not UI copy: every rendered target MUST
/// also render the "your goal — not an Illinois legal requirement" disclaimer.
@Model
final class MetricGoal {
    var id: UUID = UUID()
    var studentId: UUID = UUID.allStudents      // sentinel = applies to every student
    var schoolYearId: UUID = UUID()
    var metricKey: String = "instructional_hours"
    // days_in_session, instructional_hours, pe_minutes, reading_minutes, assignments_graded,
    // branch_hours_language_arts, branch_hours_mathematics, branch_hours_sciences,
    // branch_hours_social_sciences, branch_hours_fine_arts, branch_hours_physical_health
    var targetValue: Double = 0
    var unit: String = "hours"                  // days, hours, minutes, count
    var period: String = "year"                 // year, term, week
    var isEnabled: Bool = true
    var origin: String = "preset_il_public"     // preset_il_public, custom
    var disclaimerKey: String = "user_goal"     // user_goal — the ONLY allowed value; never "legal_requirement"
    var sortOrder: Double = 0
    var sourceId: UUID?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(studentId: UUID = UUID.allStudents, schoolYearId: UUID = UUID(),
         metricKey: String = "instructional_hours", targetValue: Double = 0,
         unit: String = "hours", origin: String = "preset_il_public", sortOrder: Double = 0) {
        self.studentId = studentId
        self.schoolYearId = schoolYearId
        self.metricKey = metricKey
        self.targetValue = targetValue
        self.unit = unit
        self.origin = origin
        self.sortOrder = sortOrder
    }
}

/// Generic evidence join — the app's one many-to-many. A portfolio item,
/// assignment, or activity can evidence several goals; hand-rolled because
/// the sources span three model types.
@Model
final class EvidenceLink {
    var id: UUID = UUID()
    var fromKind: String = "portfolio"          // portfolio, assignment, activity, support_session
    var fromId: UUID = UUID()
    var toKind: String = "goal"                 // goal, standard, curriculum, subject
    var toId: UUID = UUID()
    var studentId: UUID = UUID()                // denormalized for cheap scoping
    var schoolYearId: UUID = UUID()
    var note: String = ""
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(fromKind: String = "portfolio", fromId: UUID = UUID(),
         toKind: String = "goal", toId: UUID = UUID(),
         studentId: UUID = UUID(), schoolYearId: UUID = UUID()) {
        self.fromKind = fromKind
        self.fromId = fromId
        self.toKind = toKind
        self.toId = toId
        self.studentId = studentId
        self.schoolYearId = schoolYearId
    }
}
