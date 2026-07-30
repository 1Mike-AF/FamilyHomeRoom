import Foundation
import SwiftData

/// A subject taught to one student in one school year ("Saxon Math 7/6").
/// Maps to an Illinois branch via `branchKey` — the coverage ring's data source.
@Model
final class Subject {
    var id: UUID = UUID()
    var studentId: UUID = UUID()
    var schoolYearId: UUID = UUID()
    var name: String = ""
    var branchKey: String = "language_arts"     // language_arts, mathematics, sciences, social_sciences, fine_arts, physical_health, other
    var gradingMode: String = "points"          // points, mastery, pass_fail, narrative, none
    var gradingScaleId: UUID?                   // nil = app default scale
    var weightsJSON: String = ""                // {"homework":0.3,"quiz":0.3,"test":0.4}; "" = total points
    var credits: Double = 0                     // high-school credit; 0 = not credit-bearing
    var countsTowardGPA: Bool = false
    var termScoped: Bool = false                // compute a grade per Term when true
    var manualPercentOverride: Double = -1      // -1 = computed
    var manualLetterOverride: String = ""       // "" = computed
    var curriculumItemIds: [String] = []        // uuidStrings — single-owner link
    var colorHex: String = ""
    var sortOrder: Double = 0
    var isArchived: Bool = false
    var sourceId: UUID?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(studentId: UUID = UUID(), schoolYearId: UUID = UUID(), name: String = "",
         branchKey: String = "language_arts", sortOrder: Double = 0) {
        self.studentId = studentId
        self.schoolYearId = schoolYearId
        self.name = name
        self.branchKey = branchKey
        self.sortOrder = sortOrder
    }

    var branch: Branch { Branch(key: branchKey) }
}

/// A grading scale (1–3 rows app-wide). NOT year-scoped.
@Model
final class GradingScale {
    var id: UUID = UUID()
    var name: String = "Standard"
    var isDefault: Bool = false
    var bandsJSON: String = ""                  // [{"letter":"A","min":90,"gpa":4.0},…] sorted desc by min
    var roundingRule: String = "half_up"        // half_up, floor, none
    var decimalPlaces: Int = 1
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(name: String = "Standard", isDefault: Bool = false, bandsJSON: String = "") {
        self.name = name
        self.isDefault = isDefault
        self.bandsJSON = bandsJSON
    }

    /// Default US letter scale, used to seed the first row.
    static let defaultBandsJSON = #"[{"letter":"A","min":90,"gpa":4.0},{"letter":"B","min":80,"gpa":3.0},{"letter":"C","min":70,"gpa":2.0},{"letter":"D","min":60,"gpa":1.0},{"letter":"F","min":0,"gpa":0.0}]"#
}

/// A graded piece of work. Contributes points to the subject grade and
/// ZERO minutes to hours — `linkedActivityId` points at the ActivityLog row
/// that owns the instructional time (single source of truth, no double-count).
@Model
final class Assignment {
    var id: UUID = UUID()
    var studentId: UUID = UUID()
    var schoolYearId: UUID = UUID()
    var subjectId: UUID = UUID()
    var termId: UUID?
    var title: String = ""
    var detail: String = ""
    var category: String = ""                   // key into Subject.weightsJSON: homework, quiz, test, project, participation, final
    var status: String = "assigned"             // assigned, submitted, graded, excused, missing
    var assignedDate: Date?
    var dueDate: Date?
    var gradedDate: Date?
    var pointsEarned: Double = 0
    var pointsPossible: Double = 100
    var weightMultiplier: Double = 1            // 2.0 = counts double
    var isExtraCredit: Bool = false             // earned counts, possible does not
    var letterOverride: String = ""
    var linkedActivityId: UUID?
    var feedback: String = ""
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(studentId: UUID = UUID(), schoolYearId: UUID = UUID(), subjectId: UUID = UUID(),
         title: String = "", category: String = "", pointsPossible: Double = 100) {
        self.studentId = studentId
        self.schoolYearId = schoolYearId
        self.subjectId = subjectId
        self.title = title
        self.category = category
        self.pointsPossible = pointsPossible
    }
}

/// A curriculum resource (textbook, online course, co-op…).
/// No `unitsCompleted` counter — progress is DERIVED by counting distinct
/// done ActivityLog.unitLabel values; a stored counter would be corrupted by
/// CloudKit last-write-wins across two devices.
@Model
final class CurriculumItem {
    var id: UUID = UUID()
    var studentId: UUID = UUID()
    var schoolYearId: UUID = UUID()
    var subjectId: UUID?
    var branchKey: String = ""                  // "" = inherit from subject
    var title: String = ""
    var publisher: String = ""
    var author: String = ""
    var kind: String = "textbook"               // textbook, workbook, online_course, video, app, co_op, tutor, library, unit_study, other
    var format: String = ""                     // physical, digital, subscription
    var unitLabelNoun: String = "Lesson"        // "Lesson" / "Chapter" / "Module"
    var unitsTotal: Int = 0
    var status: String = "in_use"               // planned, in_use, completed, paused, dropped
    var startDate: Date?
    var endDate: Date?
    var cost: Double = 0
    var isbn: String = ""
    var url: String = ""
    var notes: String = ""
    var sortOrder: Double = 0
    var sourceId: UUID?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(studentId: UUID = UUID(), schoolYearId: UUID = UUID(), title: String = "",
         kind: String = "textbook") {
        self.studentId = studentId
        self.schoolYearId = schoolYearId
        self.title = title
        self.kind = kind
    }
}
