import Foundation
import SwiftData

// ============================================================================
// CascadeSweeper — hand-rolled referential integrity.
//
// No @Relationship means no automatic .cascade — deleting a parent goes
// through here, always. The sweep is deterministic and runs on the deleting
// device; CloudKit propagates the same deletions to other devices.
//
// Deliberately NO launch-time orphan deletion: a row whose parent is missing
// may be an in-flight sync whose parent simply hasn't arrived yet. Joins
// tolerate missing parents instead ("Unassigned"), so orphans are harmless.
// ============================================================================

@MainActor
enum CascadeSweeper {

    /// Delete a student and their entire record trail (13 models — see
    /// Relations.edges). The UI must confirm with the row counts first.
    static func deleteStudent(_ studentId: UUID, context: ModelContext) throws {
        try context.delete(model: Enrollment.self,     where: #Predicate { $0.studentId == studentId })
        try context.delete(model: Subject.self,        where: #Predicate { $0.studentId == studentId })
        try context.delete(model: Assignment.self,     where: #Predicate { $0.studentId == studentId })
        try context.delete(model: CurriculumItem.self, where: #Predicate { $0.studentId == studentId })
        try context.delete(model: ActivityLog.self,    where: #Predicate { $0.studentId == studentId })
        try context.delete(model: AttendanceDay.self,  where: #Predicate { $0.studentId == studentId })
        try context.delete(model: CalendarEvent.self,  where: #Predicate { $0.studentId == studentId })
        try context.delete(model: LearningGoal.self,   where: #Predicate { $0.studentId == studentId })
        try context.delete(model: MetricGoal.self,     where: #Predicate { $0.studentId == studentId })
        try context.delete(model: EvidenceLink.self,   where: #Predicate { $0.studentId == studentId })
        try context.delete(model: PortfolioItem.self,  where: #Predicate { $0.studentId == studentId })
        try context.delete(model: ReportSnapshot.self, where: #Predicate { $0.studentId == studentId })
        try context.delete(model: SupportSession.self, where: #Predicate { $0.studentId == studentId })
        try context.delete(model: Student.self,        where: #Predicate { $0.id == studentId })
        try context.save()
    }

    /// Count of rows that would be deleted with the student — for the confirm dialog.
    static func studentRecordCount(_ studentId: UUID, context: ModelContext) -> Int {
        func count<T: PersistentModel>(_ type: T.Type, _ predicate: Predicate<T>) -> Int {
            (try? context.fetchCount(FetchDescriptor<T>(predicate: predicate))) ?? 0
        }
        return count(Enrollment.self,     #Predicate { $0.studentId == studentId })
             + count(Subject.self,        #Predicate { $0.studentId == studentId })
             + count(Assignment.self,     #Predicate { $0.studentId == studentId })
             + count(CurriculumItem.self, #Predicate { $0.studentId == studentId })
             + count(ActivityLog.self,    #Predicate { $0.studentId == studentId })
             + count(AttendanceDay.self,  #Predicate { $0.studentId == studentId })
             + count(CalendarEvent.self,  #Predicate { $0.studentId == studentId })
             + count(LearningGoal.self,   #Predicate { $0.studentId == studentId })
             + count(MetricGoal.self,     #Predicate { $0.studentId == studentId })
             + count(EvidenceLink.self,   #Predicate { $0.studentId == studentId })
             + count(PortfolioItem.self,  #Predicate { $0.studentId == studentId })
             + count(ReportSnapshot.self, #Predicate { $0.studentId == studentId })
             + count(SupportSession.self, #Predicate { $0.studentId == studentId })
    }

    /// Delete a subject: assignments go with it (grades are meaningless without
    /// their subject — the UI confirms), logs keep their minutes with the FK
    /// nullified so hours history survives.
    static func deleteSubject(_ subjectId: UUID, context: ModelContext) throws {
        try context.delete(model: Assignment.self, where: #Predicate { $0.subjectId == subjectId })

        let logs = try context.fetch(FetchDescriptor<ActivityLog>(
            predicate: #Predicate { $0.subjectId == subjectId }))
        for log in logs {
            // Preserve the resolved branch before the subject disappears.
            if log.branchKey.isEmpty,
               let subject = try? context.fetch(FetchDescriptor<Subject>(
                   predicate: #Predicate { $0.id == subjectId })).first {
                log.branchKey = subject.branchKey
            }
            log.subjectId = nil
            log.updatedAt = .now
        }
        let items = try context.fetch(FetchDescriptor<CurriculumItem>(
            predicate: #Predicate { $0.subjectId == subjectId }))
        for item in items { item.subjectId = nil; item.updatedAt = .now }
        let goals = try context.fetch(FetchDescriptor<LearningGoal>(
            predicate: #Predicate { $0.subjectId == subjectId }))
        for goal in goals { goal.subjectId = nil; goal.updatedAt = .now }
        let artifacts = try context.fetch(FetchDescriptor<PortfolioItem>(
            predicate: #Predicate { $0.subjectId == subjectId }))
        for artifact in artifacts { artifact.subjectId = nil; artifact.updatedAt = .now }

        try context.delete(model: Subject.self, where: #Predicate { $0.id == subjectId })
        try context.save()
    }
}

// ============================================================================
// LaunchMaintenance — dedup + hygiene, run once per launch.
// CloudKit has no unique constraints, so duplicates are possible by
// construction; every dedup keeps the newest updatedAt (TCC's proven pattern).
// ============================================================================

@MainActor
enum LaunchMaintenance {

    static func run(context: ModelContext) {
        dedupAttendance(context: context)
        dedupSettings(context: context)
        resolveCurrentYear(context: context)
        resetClinicalNotesOptIn(context: context)
        try? context.save()
    }

    /// One AttendanceDay per (studentId, dayKey) — keep newest updatedAt.
    static func dedupAttendance(context: ModelContext) {
        guard let all = try? context.fetch(FetchDescriptor<AttendanceDay>()) else { return }
        var seen: [String: AttendanceDay] = [:]
        for day in all {
            let key = "\(day.studentId.uuidString)|\(day.dayKey)"
            if let kept = seen[key] {
                if day.updatedAt > kept.updatedAt {
                    context.delete(kept)
                    seen[key] = day
                } else {
                    context.delete(day)
                }
            } else {
                seen[key] = day
            }
        }
    }

    /// One AppSetting per key — keep newest updatedAt.
    static func dedupSettings(context: ModelContext) {
        guard let all = try? context.fetch(FetchDescriptor<AppSetting>()) else { return }
        var seen: [String: AppSetting] = [:]
        for setting in all {
            if let kept = seen[setting.key] {
                if setting.updatedAt > kept.updatedAt {
                    context.delete(kept)
                    seen[setting.key] = setting
                } else {
                    context.delete(setting)
                }
            } else {
                seen[setting.key] = setting
            }
        }
    }

    /// Exactly one SchoolYear.isCurrent — ties resolved by newest updatedAt.
    static func resolveCurrentYear(context: ModelContext) {
        guard let current = try? context.fetch(FetchDescriptor<SchoolYear>(
            predicate: #Predicate { $0.isCurrent })) else { return }
        guard current.count > 1 else { return }
        let winner = current.max { $0.updatedAt < $1.updatedAt }
        for year in current where year !== winner {
            year.isCurrent = false
            year.updatedAt = .now
        }
    }

    /// The clinical-notes export opt-in is per-session-of-use, never sticky.
    static func resetClinicalNotesOptIn(context: ModelContext) {
        guard let settings = try? context.fetch(FetchDescriptor<AppSetting>()) else { return }
        if let existing = AppSetting.latest(AppSetting.reportIncludeClinicalNotes, in: settings) {
            if existing.value != "0" {
                existing.value = "0"
                existing.updatedAt = .now
            }
        }
    }
}
