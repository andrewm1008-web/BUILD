import Foundation

public struct ProgressAssessment: Equatable, Sendable {
    public var score: Int?
    public var execution: Double?
    public var missedPenalty: Int
    public var coverage: Double
    public var reviewed: Int
    public var due: Int
    public var keyEvidence: Int
    public var outlook: Int?
    public var confidence: String
}

public struct WeekSummary: Identifiable, Sendable {
    public var id: Int { week }
    public var week: Int
    public var specifiedKm: Double
    public var recordedKm: Double
    public var partial: Bool
    public var reviewed: Int
    public var count: Int
    public var execution: Double?
}

public enum TrainingEngine {
    public static func assessment(_ data: TrainingSnapshot, today: String = BuildCalendar.today()) -> ProgressAssessment {
        guard let plan = data.plan else { return .init(score: nil, execution: nil, missedPenalty: 0, coverage: 0, reviewed: 0, due: 0, keyEvidence: 0, outlook: nil, confidence: "Low") }
        let week = BuildCalendar.currentWeek(plan, today: today)
        let due = plan.sessions.filter { $0.impact > 0 && (BuildCalendar.isDue($0, in: plan, today: today) || ($0.week <= week && data.assessments[$0.id] != nil)) }
        let known = due.filter { data.assessments[$0.id] != nil }
        let key = known.filter(\.isKey), recent = known.filter { $0.week >= max(1, week - 2) }
        func average(_ workouts: [Workout], recency: Bool) -> Double? {
            let denominator = workouts.reduce(0.0) { $0 + $1.impact * (recency ? pow(0.9, Double(max(0, week - $1.week))) : 1) }
            guard denominator > 0 else { return nil }
            return workouts.reduce(0.0) { sum, workout in
                sum + Double(data.assessments[workout.id]!.score) * workout.impact * (recency ? pow(0.9, Double(max(0, week - workout.week))) : 1)
            } / denominator
        }
        let possible = due.reduce(0.0) { $0 + $1.impact }, reviewedImpact = known.reduce(0.0) { $0 + $1.impact }
        let coverage = possible > 0 ? reviewedImpact / possible : 0
        let execution = average(known, recency: true), keyExecution = average(key, recency: true), recentExecution = average(recent, recency: false)
        let misses = known.filter { data.assessments[$0.id]!.score == 15 }
        let penalty = min(12, misses.reduce(0) { $0 + ($1.isKey ? 4 : 1) })
        let score = execution.map { Int(max(0, min(100, $0 - Double(penalty))).rounded()) }
        let enough = known.count >= 4 && !key.isEmpty && coverage >= 0.30
        let confidenceValue = min(1, coverage * 0.55 + min(1, Double(known.count) / 10) * 0.25 + min(1, Double(key.count) / 5) * 0.20)
        let confidence = !enough ? "Low" : confidenceValue >= 0.72 ? "High" : confidenceValue >= 0.45 ? "Medium" : "Low"
        var outlook: Int?
        if enough, let execution {
            let recentValue = recentExecution ?? execution
            let base = execution * 0.35 + (keyExecution ?? execution) * 0.40 + recentValue * 0.25
            let trend = min(5, max(-5, (recentValue - execution) * 0.22))
            outlook = Int(max(0, min(100, base + trend - Double(penalty) * 0.4)).rounded())
        }
        return .init(score: score, execution: execution, missedPenalty: penalty, coverage: coverage, reviewed: known.count,
                     due: due.count, keyEvidence: key.count, outlook: outlook, confidence: confidence)
    }
    public static func week(_ number: Int, data: TrainingSnapshot) -> WeekSummary {
        let sessions = data.plan?.sessions.filter { $0.week == number && $0.impact > 0 } ?? []
        let known = sessions.filter { data.assessments[$0.id] != nil }
        let weight = known.reduce(0.0) { $0 + $1.impact }
        let score = weight > 0 ? known.reduce(0.0) { $0 + Double(data.assessments[$1.id]!.score) * $1.impact } / weight : nil
        let recorded = known.reduce(0.0) { sum, workout in
            guard workout.isRunning, let review = data.assessments[workout.id], review.score != 15 else { return sum }
            return sum + (review.actualDistanceKm ?? data.activities.first(where: { $0.id == review.activityId })?.distanceKm ?? 0)
        }
        return .init(week: number, specifiedKm: sessions.filter(\.isRunning).compactMap(\.distanceKm).reduce(0, +), recordedKm: recorded,
                     partial: sessions.contains { $0.isRunning && $0.distanceKm == nil }, reviewed: known.count, count: sessions.count, execution: score)
    }
    public static func automaticMatches(_ data: TrainingSnapshot) -> [String: String] {
        guard let plan = data.plan else { return [:] }
        var occupied = Set(data.assessments.keys)
        let reviewed = Set(data.assessments.values.compactMap(\.activityId))
        let sessions = plan.sessions.filter { $0.isRunning && !occupied.contains($0.id) && BuildCalendar.scheduled($0, in: plan) != nil }
        struct Proposal { let run: Activity; let session: Workout; let score: Double; let exact: Bool }
        func score(_ run: Activity, _ session: Workout) -> Double {
            let distance = session.distanceKm.map { max(0, 1 - abs(run.distanceKm - $0) / max($0, 5)) } ?? 0.55
            let scheduled = BuildCalendar.scheduled(session, in: plan)
            let delta = abs(BuildCalendar.daysUntil(scheduled, today: run.date) ?? 10)
            let name = run.name.lowercased()
            var semantic = 0.45
            if session.type == "long" && (name.contains("long") || run.distanceKm >= 22) { semantic = 0.9 }
            if session.type == "interval" && (name.contains("interval") || name.contains("track")) { semantic = 0.85 }
            if session.type == "threshold" && (name.contains("threshold") || name.contains("tempo")) { semantic = 0.9 }
            if session.type == "marathon" && (name.contains("marathon") || name.contains("mp")) { semantic = 0.9 }
            return (100 * (distance * 0.5 + max(0, 1 - Double(delta) / 5) * 0.25 + semantic * 0.25)).rounded()
        }
        var proposals: [Proposal] = []
        for run in data.activities where run.source == "strava-api" && !run.date.isEmpty && !reviewed.contains(run.id) {
            let sameDay = sessions.filter { BuildCalendar.scheduled($0, in: plan) == run.date }
            let candidates = sameDay.isEmpty ? sessions.filter {
                abs(BuildCalendar.daysUntil(BuildCalendar.scheduled($0, in: plan), today: run.date) ?? 10) <= 1 &&
                $0.distanceKm.map { abs(run.distanceKm - $0) / max($0, 5) <= 0.25 } == true
            } : sameDay
            let ranked = candidates.map { Proposal(run: run, session: $0, score: score(run, $0), exact: BuildCalendar.scheduled($0, in: plan) == run.date) }.sorted { $0.score > $1.score }
            guard let best = ranked.first, ranked.count == 1 || best.score - ranked[1].score >= 12 else { continue }
            proposals.append(best)
        }
        proposals.sort { a, b in a.exact != b.exact ? a.exact : a.score != b.score ? a.score > b.score : a.run.id < b.run.id }
        var result: [String: String] = [:]
        for proposal in proposals {
            let competing = proposals.contains { $0.session.id == proposal.session.id && $0.run.id != proposal.run.id && $0.exact == proposal.exact && abs($0.score - proposal.score) < 12 }
            if !occupied.contains(proposal.session.id) && !competing { result[proposal.run.id] = proposal.session.id; occupied.insert(proposal.session.id) }
        }
        return result
    }
    public static func upcoming(_ data: TrainingSnapshot, today: String = BuildCalendar.today()) -> [Workout] {
        guard let plan = data.plan else { return [] }
        let linked = Set(automaticMatches(data).values), week = BuildCalendar.currentWeek(plan, today: today)
        return plan.sessions.filter { workout in
            guard data.assessments[workout.id] == nil, !linked.contains(workout.id), workout.isRunning else { return false }
            if let date = BuildCalendar.scheduled(workout, in: plan) { return date >= today }
            return workout.week >= week
        }
    }
}

public struct WorkoutEvidence: Sendable {
    public var observations: [String]
    public var interpretation: String
    public var limitations: String
    public init(workout: Workout, activity: Activity) {
        observations = ["\(BuildFormat.distance(activity.distanceKm)) km recorded.", "Average moving pace: \(BuildFormat.pace(seconds: activity.movingSeconds, km: activity.distanceKm))."]
        if let planned = workout.distanceKm {
            let delta = activity.distanceKm - planned
            observations.append(abs(delta) < 0.005 ? "Distance matches the supplied total." : "\(BuildFormat.distance(abs(delta))) km \(delta < 0 ? "below" : "above") the supplied \(BuildFormat.distance(planned)) km.")
        } else { observations.append("No total distance was prescribed.") }
        if let hr = activity.averageHeartrate { observations.append("Average heart rate: \(Int(hr.rounded())) bpm.") }
        interpretation = switch workout.type {
        case "easy", "recovery": "Review the prescribed effort. Faster or farther does not mean better execution."
        case "interval": "Whole-run pace cannot verify repetitions or recoveries."
        case "threshold", "marathon": "Whole-run pace cannot isolate the prescribed work block."
        case "long": "Compare the prescribed duration and effort, including any work within the run."
        default: "Compare the completed work with the planned purpose."
        }
        limitations = "Splits, laps and heart-rate streams are unavailable. These observations do not predict a race time."
    }
}
