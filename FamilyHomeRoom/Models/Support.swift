import Foundation
import SwiftData

// ============================================================================
// Support Services — the app's privacy boundary.
//
// These two models are deliberately separate from ActivityLog so no generic
// activity fetch ever pulls clinical rows into the dashboard, widgets,
// Spotlight, or an export. Rules (see repo AGENTS.md):
//   - never donated to CoreSpotlight
//   - never in the dashboard feed or any widget payload
//   - `clinicalNotes` never exports unless opted in, and the opt-in resets
//     every launch (`AppSetting.reportIncludeClinicalNotes`)
// ============================================================================

/// A therapist, tutor, or other provider. NOT year-scoped — carries across years.
@Model
final class SupportProvider {
    var id: UUID = UUID()
    var name: String = ""
    var organization: String = ""
    var role: String = "tutor"                  // tutor, speech, ot, pt, aba, counselor, evaluator, coach, music, other
    var phone: String = ""
    var email: String = ""
    var address: String = ""
    var website: String = ""
    var rate: Double = 0
    var rateUnit: String = "session"            // session, hour, month
    var isActive: Bool = true
    var notes: String = ""
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(name: String = "", role: String = "tutor") {
        self.name = name
        self.role = role
    }
}

/// One session with a provider. `summary` is safe-for-report; `clinicalNotes`
/// is the sensitive field and never leaves the app by default.
@Model
final class SupportSession {
    var id: UUID = UUID()
    var studentId: UUID = UUID()
    var schoolYearId: UUID = UUID()
    var providerId: UUID = UUID()
    var dayKey: String = ""
    var date: Date = Date.now
    var startTime: Date?
    var minutes: Int = 0
    var kind: String = "therapy"                // therapy, tutoring, evaluation, consult, iep_meeting, other
    var modality: String = "in_person"          // in_person, teletherapy, home, clinic, school
    var status: String = "completed"            // scheduled, completed, cancelled, no_show
    var branchKey: String = ""                  // "" = not attributed to a branch
    var contributesToInstruction: Bool = false  // DEFAULT OFF — opt-in per session
    var cost: Double = 0
    var goalIds: [String] = []                  // uuidStrings
    var summary: String = ""                    // safe-for-report one-liner
    var clinicalNotes: String = ""              // NEVER exported unless opted in per-export
    var isConfidential: Bool = true
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(studentId: UUID = UUID(), schoolYearId: UUID = UUID(), providerId: UUID = UUID(),
         date: Date = Date.now, kind: String = "therapy") {
        self.studentId = studentId
        self.schoolYearId = schoolYearId
        self.providerId = providerId
        self.date = Calendar.current.startOfDay(for: date)
        self.dayKey = date.dayKey
        self.kind = kind
    }
}
