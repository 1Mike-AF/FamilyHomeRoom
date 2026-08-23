import Foundation

// ============================================================================
// MetricsEngine — the drill-down numbers behind the coverage ring.
// Days in session, instructional hours, per-branch hours, PE minutes, reading
// minutes, assignments graded — each shown against a MetricGoal the user owns.
// Pure functions over snapshots, like BranchCoverageEngine.
// ============================================================================

struct AttendanceSnapshot: Sendable {
    var studentId: UUID = UUID()
    var status: String = "present"
    var dayKey: String = ""
    var manualMinutes: Int = 0

    var countsAsSchoolDay: Bool {
        status == "present" || status == "half" || status == "excursion"
    }
}

struct MetricsSummary: Sendable {
    var daysInSession: Int = 0
    var instructionalMinutes: Int = 0       // attributed activity minutes + manual unattributed
    var unattributedMinutes: Int = 0        // the manualMinutes portion (no branch)
    var minutesByBranch: [String: Int] = [:]
    var peMinutes: Int = 0
    var readingMinutes: Int = 0
    var pagesRead: Int = 0
    var booksFinished: Int = 0
    var assignmentsGraded: Int = 0
    var excursionCount: Int = 0

    var instructionalHours: Double { Double(instructionalMinutes) / 60 }
}

enum MetricsEngine {

    /// Metrics for ONE student. Callers pre-filter snapshots to student + year.
    static func summarize(activities: [ActivitySnapshot],
                          attendance: [AttendanceSnapshot],
                          subjects: [SubjectLite],
                          gradedAssignmentCount: Int,
                          pagesRead: Int = 0,
                          booksFinished: Int = 0) -> MetricsSummary {
        let subjectsById = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })
        var summary = MetricsSummary()
        summary.assignmentsGraded = gradedAssignmentCount
        summary.pagesRead = pagesRead
        summary.booksFinished = booksFinished

        // Days in session: distinct dayKeys with a counting status.
        summary.daysInSession = Set(
            attendance.filter(\.countsAsSchoolDay).map(\.dayKey)
        ).count

        // Manual day minutes are real instructional time with no branch.
        summary.unattributedMinutes = attendance.reduce(0) { $0 + $1.manualMinutes }

        for a in activities where a.status == "done" && a.countsTowardHours {
            let key = BranchCoverageEngine.effectiveBranchKey(
                activityBranchKey: a.branchKey, subjectId: a.subjectId,
                subjectsById: subjectsById)
            if key != Branch.other.rawValue {
                summary.minutesByBranch[key, default: 0] += a.minutes
            } else {
                summary.unattributedMinutes += a.minutes
            }
            if a.kind == "pe" || key == Branch.physicalHealth.rawValue {
                summary.peMinutes += a.minutes
            }
            if a.kind == "reading" { summary.readingMinutes += a.minutes }
            if a.kind == "excursion" { summary.excursionCount += 1 }
        }

        summary.instructionalMinutes =
            summary.minutesByBranch.values.reduce(0, +) + summary.unattributedMinutes
        return summary
    }

    /// Current value for a MetricGoal key, in the goal's own unit.
    static func currentValue(metricKey: String, unit: String, summary: MetricsSummary) -> Double {
        let minutes: Int
        switch metricKey {
        case "days_in_session":      return Double(summary.daysInSession)
        case "assignments_graded":   return Double(summary.assignmentsGraded)
        case "instructional_hours":  minutes = summary.instructionalMinutes
        case "pe_minutes":           minutes = summary.peMinutes
        case "reading_minutes":      minutes = summary.readingMinutes
        default:
            if metricKey.hasPrefix("branch_hours_") {
                let branchKey = String(metricKey.dropFirst("branch_hours_".count))
                minutes = summary.minutesByBranch[branchKey] ?? 0
            } else {
                minutes = 0
            }
        }
        switch unit {
        case "hours":   return Double(minutes) / 60
        case "minutes": return Double(minutes)
        default:        return Double(minutes)
        }
    }

    /// Drill-down rows for Hours Tracker. Year filtering is the caller's job
    /// (the SwiftData query). Branch resolution matches `summarize()`.
    /// Newest `dayKey` first; same-day rows are stable by id.
    static func hoursLogRows(activities: [ActivitySnapshot],
                             subjects: [SubjectLite]) -> [HoursLogRow] {
        let subjectsById = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })
        return activities.map { activity in
            let branchKey = BranchCoverageEngine.effectiveBranchKey(
                activityBranchKey: activity.branchKey, subjectId: activity.subjectId,
                subjectsById: subjectsById)
            return HoursLogRow(
                id: activity.id,
                dayKey: activity.dayKey,
                studentId: activity.studentId,
                kind: activity.kind,
                minutes: activity.minutes,
                branchKey: branchKey,
                status: activity.status,
                countsTowardHours: activity.countsTowardHours)
        }
        .sorted { lhs, rhs in
            if lhs.dayKey != rhs.dayKey { return lhs.dayKey > rhs.dayKey }
            return lhs.id.uuidString > rhs.id.uuidString
        }
    }
}

/// One ActivityLog row after Hours Tracker branch resolution.
struct HoursLogRow: Sendable, Identifiable, Equatable {
    var id: UUID
    var dayKey: String
    var studentId: UUID
    var kind: String
    var minutes: Int
    var branchKey: String
    var status: String
    var countsTowardHours: Bool
}
