import Foundation

// ============================================================================
// BranchCoverageEngine — "6 of 6 branches covered"
//
// Pure static functions over value-type snapshots. No ModelContext, no @Model —
// fully unit-testable without a container, and safe to call from anywhere
// (snapshots are Sendable; @Model classes are not).
// ============================================================================

/// Value snapshot of an ActivityLog, made on the main actor before computation.
struct ActivitySnapshot: Sendable {
    var id: UUID = UUID()
    var studentId: UUID = UUID()
    var kind: String = "lesson"
    var status: String = "done"
    var branchKey: String = ""
    var subjectId: UUID?
    var minutes: Int = 0
    var countsTowardHours: Bool = true
    var dayKey: String = ""
}

/// Value snapshot of a Subject (just what coverage needs).
struct SubjectLite: Sendable {
    var id: UUID = UUID()
    var branchKey: String = "other"
}

/// Value snapshot of a SupportSession (opt-in instruction minutes).
struct SupportLite: Sendable {
    var studentId: UUID = UUID()
    var status: String = "completed"
    var branchKey: String = ""
    var minutes: Int = 0
    var contributesToInstruction: Bool = false
}

struct CoverageSettings: Sendable {
    var rule: String = "minutes"            // minutes, activities, any
    var minMinutes: Int = 600               // 10 h/branch/year ≈ 20 min/week over 36 weeks
    var minActivities: Int = 5
    var includeSupport: Bool = false
}

struct BranchStatus: Sendable, Identifiable {
    var branch: Branch
    var minutes: Int
    var activityCount: Int
    var state: String                       // not_started, in_progress, covered
    var expectedMinutesToDate: Int          // pacing line, 0 if unknowable
    var id: String { branch.rawValue }

    /// 0…1 progress toward "covered" for partial ring arcs.
    var progressFraction: Double {
        guard state != "covered" else { return 1 }
        return 0
    }
}

struct CoverageResult: Sendable {
    var byBranch: [BranchStatus]            // always the six, in Branch.six order
    var coveredCount: Int                   // 0…6
    var inProgressCount: Int
    var unattributedMinutes: Int            // effective branch resolved to "other"

    /// "4 of 6 branches covered · 2 in progress"
    var headline: String {
        var s = "\(coveredCount) of 6 branches covered"
        if inProgressCount > 0 { s += " · \(inProgressCount) in progress" }
        return s
    }
}

enum BranchCoverageEngine {

    /// One rule, applied everywhere: explicit branch → subject's branch → "other".
    static func effectiveBranchKey(activityBranchKey: String, subjectId: UUID?,
                                   subjectsById: [UUID: SubjectLite]) -> String {
        if !activityBranchKey.isEmpty { return activityBranchKey }
        if let subjectId, let subject = subjectsById[subjectId] { return subject.branchKey }
        return Branch.other.rawValue
    }

    /// Coverage for ONE student. Callers pre-filter snapshots to the student+year.
    ///
    /// - Parameters:
    ///   - daysInSession: attendance days counted so far (drives the pacing line).
    ///   - plannedDays: SchoolYear.plannedInstructionalDays (0 = no pacing line).
    static func coverage(activities: [ActivitySnapshot],
                         subjects: [SubjectLite],
                         supportSessions: [SupportLite] = [],
                         settings: CoverageSettings = CoverageSettings(),
                         daysInSession: Int = 0,
                         plannedDays: Int = 0) -> CoverageResult {
        let subjectsById = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })

        var minutesByBranch: [String: Int] = [:]
        var countByBranch: [String: Int] = [:]
        var unattributed = 0

        for a in activities where a.status == "done" && a.countsTowardHours {
            let key = effectiveBranchKey(activityBranchKey: a.branchKey,
                                         subjectId: a.subjectId,
                                         subjectsById: subjectsById)
            if key == Branch.other.rawValue {
                unattributed += a.minutes
                continue
            }
            minutesByBranch[key, default: 0] += a.minutes
            countByBranch[key, default: 0] += 1
        }

        // Support minutes only when BOTH the global setting and the per-session
        // flag are on, and only into an explicitly attributed branch.
        if settings.includeSupport {
            for s in supportSessions
            where s.status == "completed" && s.contributesToInstruction && !s.branchKey.isEmpty {
                if s.branchKey == Branch.other.rawValue { continue }
                minutesByBranch[s.branchKey, default: 0] += s.minutes
                countByBranch[s.branchKey, default: 0] += 1
            }
        }

        let paceFraction: Double =
            plannedDays > 0 ? min(1, Double(daysInSession) / Double(plannedDays)) : 0

        var statuses: [BranchStatus] = []
        for branch in Branch.six {
            let minutes = minutesByBranch[branch.rawValue] ?? 0
            let count = countByBranch[branch.rawValue] ?? 0
            let state = coverageState(minutes: minutes, count: count, settings: settings)
            let expected = Int(Double(settings.minMinutes) * paceFraction)
            statuses.append(BranchStatus(branch: branch, minutes: minutes,
                                         activityCount: count, state: state,
                                         expectedMinutesToDate: expected))
        }

        return CoverageResult(
            byBranch: statuses,
            coveredCount: statuses.filter { $0.state == "covered" }.count,
            inProgressCount: statuses.filter { $0.state == "in_progress" }.count,
            unattributedMinutes: unattributed
        )
    }

    /// Three states, not two — a binary ring reads 0/6 for the first six weeks
    /// of every year and trains the user to ignore it.
    static func coverageState(minutes: Int, count: Int, settings: CoverageSettings) -> String {
        let started = minutes > 0 || count > 0
        guard started else { return "not_started" }
        let covered: Bool
        switch settings.rule {
        case "activities": covered = count >= settings.minActivities
        case "any":        covered = true
        default:           covered = minutes >= settings.minMinutes   // "minutes"
        }
        return covered ? "covered" : "in_progress"
    }

    /// Fraction of the threshold reached, 0…1 — drives the partial ring arcs.
    static func thresholdFraction(minutes: Int, count: Int, settings: CoverageSettings) -> Double {
        switch settings.rule {
        case "activities":
            guard settings.minActivities > 0 else { return count > 0 ? 1 : 0 }
            return min(1, Double(count) / Double(settings.minActivities))
        case "any":
            return count > 0 || minutes > 0 ? 1 : 0
        default:
            guard settings.minMinutes > 0 else { return minutes > 0 ? 1 : 0 }
            return min(1, Double(minutes) / Double(settings.minMinutes))
        }
    }
}
