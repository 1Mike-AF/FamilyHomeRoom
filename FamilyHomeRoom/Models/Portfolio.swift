import Foundation
import SwiftData

/// Portfolio artifact metadata. Bytes live OUTSIDE SwiftData (iCloud
/// Documents/Portfolio/) — never `@Attribute(.externalStorage)`, which with
/// CloudKit becomes CKAssets that consume the user's quota and stall first sync.
@Model
final class PortfolioItem {
    var id: UUID = UUID()
    var studentId: UUID = UUID()
    var schoolYearId: UUID = UUID()
    var subjectId: UUID?
    var branchKey: String = ""
    var title: String = ""
    var caption: String = ""
    var kind: String = "photo"                  // photo, document, writing, audio, video, link, artifact, award
    var filename: String = ""                   // relative to iCloud Documents/Portfolio/
    var externalURL: String = ""
    var capturedAt: Date = Date.now
    var dayKey: String = ""
    var isFeatured: Bool = false                // pinned to the year showcase / report cover
    var tags: [String] = []
    var sourceActivityId: UUID?
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(studentId: UUID = UUID(), schoolYearId: UUID = UUID(), title: String = "",
         kind: String = "photo") {
        self.studentId = studentId
        self.schoolYearId = schoolYearId
        self.title = title
        self.kind = kind
        self.dayKey = Date.now.dayKey
    }
}

/// A frozen printed report — the numbers on a printed report card must never
/// drift after the fact. Payload is a snapshot, not a live query.
@Model
final class ReportSnapshot {
    var id: UUID = UUID()
    var studentId: UUID = UUID()
    var schoolYearId: UUID = UUID()
    var kind: String = "report_card"            // report_card, transcript, progress_report, attendance, hours, portfolio, coverage, custom
    var title: String = ""
    var generatedAt: Date = Date.now
    var payloadJSON: String = ""                // frozen values; keep under ~200 KB
    var pdfFilename: String = ""                // relative to iCloud Documents/Reports/
    var isFinal: Bool = false
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(studentId: UUID = UUID(), schoolYearId: UUID = UUID(), kind: String = "report_card",
         title: String = "", payloadJSON: String = "") {
        self.studentId = studentId
        self.schoolYearId = schoolYearId
        self.kind = kind
        self.title = title
        self.payloadJSON = payloadJSON
    }
}
