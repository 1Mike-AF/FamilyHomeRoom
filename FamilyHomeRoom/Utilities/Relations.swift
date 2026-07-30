import Foundation

// ============================================================================
// Relations — the declared FK-edge table.
//
// There is no @Relationship in this schema (see AGENTS.md), so referential
// integrity is entirely ours. Every foreign-key edge in the schema is declared
// here, and a unit test asserts that every schema entity carrying a
// `studentId` attribute appears in this table — adding a model and forgetting
// its sweep entry is the failure mode this file exists to prevent.
// ============================================================================

/// What CascadeSweeper does with the child rows when the parent is deleted.
enum FKDeleteAction: String, Sendable {
    case sweep      // delete the child rows
    case nullify    // set the FK to nil / ""
}

struct FKEdge: Sendable {
    let childModel: String        // entity name as in the Schema
    let foreignKey: String        // attribute name on the child
    let parentModel: String
    let onParentDelete: FKDeleteAction
}

enum Relations {
    /// Every FK edge in the schema. Keep in sync with the models — the
    /// RelationsCoverage test fails the build if a `studentId` edge is missing.
    static let edges: [FKEdge] = [
        // --- children of Student (delete student → sweep the record trail) ---
        FKEdge(childModel: "Enrollment",      foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),
        FKEdge(childModel: "Subject",         foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),
        FKEdge(childModel: "Assignment",      foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),
        FKEdge(childModel: "CurriculumItem",  foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),
        FKEdge(childModel: "ActivityLog",     foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),
        FKEdge(childModel: "AttendanceDay",   foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),
        FKEdge(childModel: "CalendarEvent",   foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),   // sentinel allStudents rows untouched
        FKEdge(childModel: "LearningGoal",    foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),
        FKEdge(childModel: "MetricGoal",      foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),   // sentinel allStudents rows untouched
        FKEdge(childModel: "EvidenceLink",    foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),
        FKEdge(childModel: "PortfolioItem",   foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),
        FKEdge(childModel: "ReportSnapshot",  foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),
        FKEdge(childModel: "SupportSession",  foreignKey: "studentId", parentModel: "Student", onParentDelete: .sweep),

        // --- children of Subject (delete subject → keep the logs, drop the FK) ---
        FKEdge(childModel: "Assignment",      foreignKey: "subjectId", parentModel: "Subject", onParentDelete: .sweep),   // grades are meaningless without their subject; UI confirms
        FKEdge(childModel: "ActivityLog",     foreignKey: "subjectId", parentModel: "Subject", onParentDelete: .nullify),
        FKEdge(childModel: "CurriculumItem",  foreignKey: "subjectId", parentModel: "Subject", onParentDelete: .nullify),
        FKEdge(childModel: "LearningGoal",    foreignKey: "subjectId", parentModel: "Subject", onParentDelete: .nullify),
        FKEdge(childModel: "PortfolioItem",   foreignKey: "subjectId", parentModel: "Subject", onParentDelete: .nullify),

        // --- children of SchoolYear (years are never deleted, only archived;
        //     declared for completeness, action unused) ---
        FKEdge(childModel: "Term",            foreignKey: "schoolYearId", parentModel: "SchoolYear", onParentDelete: .sweep),
        FKEdge(childModel: "Enrollment",      foreignKey: "schoolYearId", parentModel: "SchoolYear", onParentDelete: .sweep),

        // --- children of SupportProvider ---
        FKEdge(childModel: "SupportSession",  foreignKey: "providerId", parentModel: "SupportProvider", onParentDelete: .nullify),
    ]

    /// Child models swept when a Student is deleted.
    static var studentSweepModels: [String] {
        edges.filter { $0.parentModel == "Student" && $0.onParentDelete == .sweep }
            .map(\.childModel)
    }
}
