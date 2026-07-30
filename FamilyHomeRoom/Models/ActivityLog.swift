import Foundation
import SwiftData

/// The activity spine. ONE model backs five sections — Lesson Planner, Reading
/// Log, PE Log, Learning Excursions, and generic instruction — because all five
/// are the same tuple (student, year, day, branch, minutes, title, subject).
///
/// Planned vs. actual is a STATUS, not a type: checking off a planned lesson
/// (`planned` → `done`) turns the plan row into the record row. There is no
/// separate planner store to reconcile.
///
/// `kind` is immutable in the UI after creation. Type-specific fields are sparse
/// typed columns (not JSON) so reports can sort/filter on them.
@Model
final class ActivityLog {
    var id: UUID = UUID()
    var studentId: UUID = UUID()
    var schoolYearId: UUID = UUID()
    var kind: String = "lesson"                 // lesson, reading, pe, excursion, instruction, other
    var status: String = "done"                 // planned, done, skipped, cancelled
    var dayKey: String = ""                     // "2026-09-08" — authoritative day identity
    var date: Date = Date.now                   // startOfDay; display/sort only
    var startTime: Date?                        // set by Calendar Planner
    var endTime: Date?
    var title: String = ""
    var detail: String = ""
    var branchKey: String = ""                  // "" = inherit from subject; else language_arts, mathematics, sciences, social_sciences, fine_arts, physical_health, other
    var subjectId: UUID?
    var termId: UUID?
    var curriculumItemId: UUID?
    var unitLabel: String = ""                  // "Lesson 42" — drives curriculum progress
    var minutes: Int = 0                        // ACTUAL minutes — the app's ONLY source of instructional time
    var plannedMinutes: Int = 0
    var countsTowardHours: Bool = true          // off to suppress a deliberate double-log
    var completedAt: Date?
    // --- reading ---
    var bookTitle: String = ""
    var bookAuthor: String = ""
    var pagesRead: Int = 0
    var readingMode: String = ""                // independent, read_aloud, audiobook, shared
    // --- pe ---
    var activityType: String = ""               // swim, soccer, hike, dance, …
    var intensity: String = ""                  // light, moderate, vigorous
    // --- excursion ---
    var location: String = ""
    var organization: String = ""
    var cost: Double = 0
    var companions: String = ""
    // --- shared ---
    var tags: [String] = []
    var notes: String = ""
    var sourceId: UUID?                         // planner-template / rollover origin
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(studentId: UUID = UUID(), schoolYearId: UUID = UUID(), kind: String = "lesson",
         status: String = "done", date: Date = Date.now, title: String = "",
         branchKey: String = "", subjectId: UUID? = nil, minutes: Int = 0) {
        self.studentId = studentId
        self.schoolYearId = schoolYearId
        self.kind = kind
        self.status = status
        self.date = Calendar.current.startOfDay(for: date)
        self.dayKey = date.dayKey
        self.title = title
        self.branchKey = branchKey
        self.subjectId = subjectId
        self.minutes = minutes
        if status == "done" { self.completedAt = Date.now }
    }
}

/// One row per student per day with uniqueness semantics (dedup key:
/// studentId + dayKey). Deliberately NOT merged into ActivityLog — attendance
/// is the day's single verdict; activities are many-per-day.
@Model
final class AttendanceDay {
    var id: UUID = UUID()
    var studentId: UUID = UUID()
    var schoolYearId: UUID = UUID()
    var dayKey: String = ""                     // dedup key with studentId
    var date: Date = Date.now
    var status: String = "present"              // present, half, absent, sick, holiday, break, weekend, excursion, not_scheduled
    var manualMinutes: Int = 0                  // 0 = derive from ActivityLog; >0 = UNATTRIBUTED instructional time (no branch)
    var isAuto: Bool = false                    // created by an auto-mark sweep; safe to overwrite
    var note: String = ""
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(studentId: UUID = UUID(), schoolYearId: UUID = UUID(), date: Date = Date.now,
         status: String = "present") {
        self.studentId = studentId
        self.schoolYearId = schoolYearId
        self.date = Calendar.current.startOfDay(for: date)
        self.dayKey = date.dayKey
        self.status = status
    }

    /// Counts as a day in session (for the days-in-session metric).
    var countsAsSchoolDay: Bool {
        status == "present" || status == "half" || status == "excursion"
    }
}

/// Calendar item that is NOT instruction — holidays, breaks, deadlines, events.
/// Not branch-attributable, so kept out of the activity spine.
@Model
final class CalendarEvent {
    var id: UUID = UUID()
    var schoolYearId: UUID = UUID()
    var studentId: UUID = UUID.allStudents      // sentinel 000…0 = applies to every student
    var kind: String = "event"                  // holiday, break, no_school, event, assessment, deadline, reminder, note
    var title: String = ""
    var detail: String = ""
    var startDate: Date = Date.now
    var endDate: Date = Date.now
    var isAllDay: Bool = true
    var excludesFromAttendance: Bool = false    // holidays/breaks prefill AttendanceDay
    var colorHex: String = ""
    var tags: [String] = []
    var sourceId: UUID?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(schoolYearId: UUID = UUID(), studentId: UUID = UUID.allStudents,
         kind: String = "event", title: String = "",
         startDate: Date = Date.now, endDate: Date = Date.now) {
        self.schoolYearId = schoolYearId
        self.studentId = studentId
        self.kind = kind
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
    }
}
