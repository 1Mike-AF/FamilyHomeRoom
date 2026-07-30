import Foundation

// ============================================================================
// GradeEngine — assignments → percent → letter, with a configurable scale.
// Pure functions over value snapshots; no ModelContext.
//
// The two details that are the whole ballgame:
//  1. Weighted categories RENORMALIZE across categories that actually have
//     graded work — otherwise an empty "Final 30%" reports 70% in September.
//  2. Rounding is explicit (rule + decimal places) and surfaced in the UI's
//     grade-breakdown sheet, because "why is my 89.5 a B?" is the #1 complaint.
// ============================================================================

struct AssignmentSnapshot: Sendable {
    var subjectId: UUID = UUID()
    var termId: UUID?
    var category: String = ""
    var status: String = "graded"
    var pointsEarned: Double = 0
    var pointsPossible: Double = 100
    var weightMultiplier: Double = 1
    var isExtraCredit: Bool = false
}

struct GradeBand: Sendable, Codable, Equatable {
    var letter: String
    var min: Double
    var gpa: Double
}

struct CategoryBreakdown: Sendable, Identifiable {
    var category: String
    var earned: Double
    var possible: Double
    var percent: Double            // 0…100 within the category
    var weight: Double             // configured weight
    var normalizedWeight: Double   // weight after renormalization
    var id: String { category }
}

struct GradeResult: Sendable {
    var rawPercent: Double?        // nil = no graded work (or non-percent grading mode)
    var roundedPercent: Double?
    var letter: String?
    var gpa: Double?
    var gradedCount: Int
    var categories: [CategoryBreakdown]   // empty for total-points subjects
}

enum GradeEngine {

    static func decodeBands(_ json: String) -> [GradeBand] {
        guard let data = json.data(using: .utf8),
              let bands = try? JSONDecoder().decode([GradeBand].self, from: data) else {
            return []
        }
        return bands.sorted { $0.min > $1.min }
    }

    static func decodeWeights(_ json: String) -> [String: Double] {
        guard let data = json.data(using: .utf8),
              let weights = try? JSONDecoder().decode([String: Double].self, from: data) else {
            return [:]
        }
        return weights
    }

    /// Grade for ONE subject. Callers pre-filter to student + subject + year
    /// (+ term when the subject is term-scoped).
    static func grade(assignments: [AssignmentSnapshot],
                      weightsJSON: String = "",
                      bandsJSON: String,
                      roundingRule: String = "half_up",   // half_up, floor, none
                      decimalPlaces: Int = 1) -> GradeResult {
        let graded = assignments.filter {
            $0.status == "graded" && ($0.pointsPossible > 0 || $0.isExtraCredit)
        }
        guard !graded.isEmpty else {
            return GradeResult(rawPercent: nil, roundedPercent: nil, letter: nil,
                               gpa: nil, gradedCount: 0, categories: [])
        }

        let weights = decodeWeights(weightsJSON)
        let raw: Double
        var breakdowns: [CategoryBreakdown] = []

        if weights.isEmpty {
            raw = totalPointsPercent(graded)
        } else {
            // Weighted categories, renormalized over the ones with graded work.
            var present: [(category: String, weight: Double, pct: Double,
                           earned: Double, possible: Double)] = []
            for (category, weight) in weights.sorted(by: { $0.key < $1.key }) {
                let inCategory = graded.filter { $0.category == category }
                guard !inCategory.isEmpty else { continue }   // drop empty categories
                let pct = totalPointsPercent(inCategory)
                let earned = inCategory.reduce(0) { $0 + $1.pointsEarned * $1.weightMultiplier }
                let possible = inCategory.reduce(0) {
                    $0 + ($1.isExtraCredit ? 0 : $1.pointsPossible * $1.weightMultiplier)
                }
                present.append((category, weight, pct, earned, possible))
            }
            // Uncategorized graded work (category not in the weight map) counts
            // as its own implicit bucket so it is never silently dropped.
            let known = Set(weights.keys)
            let uncategorized = graded.filter { !known.contains($0.category) }
            if !uncategorized.isEmpty {
                let pct = totalPointsPercent(uncategorized)
                let earned = uncategorized.reduce(0) { $0 + $1.pointsEarned * $1.weightMultiplier }
                let possible = uncategorized.reduce(0) {
                    $0 + ($1.isExtraCredit ? 0 : $1.pointsPossible * $1.weightMultiplier)
                }
                let implicitWeight = 1.0 - weights.values.reduce(0, +)
                present.append(("(uncategorized)", max(0.05, implicitWeight), pct, earned, possible))
            }

            let weightSum = present.reduce(0) { $0 + $1.weight }
            if weightSum > 0 {
                raw = present.reduce(0) { $0 + $1.pct * ($1.weight / weightSum) }
                breakdowns = present.map {
                    CategoryBreakdown(category: $0.category, earned: $0.earned,
                                      possible: $0.possible, percent: $0.pct,
                                      weight: $0.weight,
                                      normalizedWeight: $0.weight / weightSum)
                }
            } else {
                raw = totalPointsPercent(graded)
            }
        }

        let rounded = round(raw, rule: roundingRule, places: decimalPlaces)
        let bands = decodeBands(bandsJSON)
        let band = bands.first { rounded >= $0.min }

        return GradeResult(rawPercent: raw, roundedPercent: rounded,
                           letter: band?.letter, gpa: band?.gpa,
                           gradedCount: graded.count, categories: breakdowns)
    }

    /// Σ(earned × mult) / Σ(possible × mult); extra credit adds to the
    /// numerator only.
    static func totalPointsPercent(_ assignments: [AssignmentSnapshot]) -> Double {
        let earned = assignments.reduce(0) { $0 + $1.pointsEarned * $1.weightMultiplier }
        let possible = assignments.reduce(0) {
            $0 + ($1.isExtraCredit ? 0 : $1.pointsPossible * $1.weightMultiplier)
        }
        guard possible > 0 else { return earned > 0 ? 100 : 0 }
        return earned / possible * 100
    }

    static func round(_ value: Double, rule: String, places: Int) -> Double {
        let factor = pow(10.0, Double(max(0, places)))
        switch rule {
        case "floor": return (value * factor).rounded(.down) / factor
        case "none":  return value
        default:      return (value * factor).rounded(.toNearestOrAwayFromZero) / factor  // half_up
        }
    }

    /// GPA across subjects: Σ(gpa × credits) / Σ(credits).
    /// Pass only subjects where countsTowardGPA && credits > 0.
    static func gpa(_ entries: [(gpa: Double, credits: Double)]) -> Double? {
        let totalCredits = entries.reduce(0) { $0 + $1.credits }
        guard totalCredits > 0 else { return nil }
        return entries.reduce(0) { $0 + $1.gpa * $1.credits } / totalCredits
    }
}
