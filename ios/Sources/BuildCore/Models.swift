import Foundation

public enum BuildError: LocalizedError, Equatable, Sendable {
    case invalid(String)
    public var errorDescription: String? { switch self { case .invalid(let message): message } }
}

public struct Workout: Codable, Identifiable, Hashable, Sendable {
    public var week: Int
    public var day: String
    public var title: String
    public var type: String
    public var target: String
    public var objective: String
    public var distanceKm: Double?
    public var details: String?
    public var pace: String?
    public var phase: String?
    public var weeklyTargetKm: Double?
    public var weekGoal: String?
    public var weekFocus: String?
    public var originalType: String?
    public var classificationNote: String?
    public var id: String { "\(week)|\(day)|\(title)" }
    public var isRunning: Bool { !["strength", "cross", "rest"].contains(type) }
    public var impact: Double {
        ["long": 1, "marathon": 0.94, "interval": 0.86, "threshold": 0.80, "steady": 0.4,
         "easy": 0.36, "strength": 0.28, "cross": 0.22, "recovery": 0.2, "race": 0, "rest": 0][type] ?? 0.4
    }
    public var isKey: Bool { impact >= 0.78 }
    public var typeName: String {
        ["long": "Long run", "marathon": "Marathon pace", "interval": "Intervals", "threshold": "Threshold",
         "steady": "Steady", "easy": "Easy", "strength": "Strength", "cross": "Cross-training",
         "recovery": "Recovery", "race": "Race", "rest": "Rest / optional"][type] ?? "Session"
    }
    public init(week: Int, day: String, title: String, type: String = "easy", target: String = "As prescribed",
                objective: String = "", distanceKm: Double? = nil) {
        self.week = week; self.day = day; self.title = title; self.type = type
        self.target = target; self.objective = objective; self.distanceKm = distanceKm
    }

    enum CodingKeys: String, CodingKey {
        case week, day, title, type, target, objective, distanceKm, details, pace, phase, weeklyTargetKm, weekGoal, weekFocus, originalType, classificationNote
    }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        week = try c.decode(Int.self, forKey: .week)
        let suppliedDay = try c.decode(String.self, forKey: .day)
        day = BuildCalendar.days.first { $0.lowercased() == suppliedDay.prefix(3).lowercased() } ?? suppliedDay
        title = try c.decode(String.self, forKey: .title)
        type = try PlanImporter.normalizedType(c.decodeIfPresent(String.self, forKey: .type) ?? "easy")
        target = try c.decodeIfPresent(String.self, forKey: .target) ?? "As prescribed"
        objective = try c.decodeIfPresent(String.self, forKey: .objective) ?? ""
        distanceKm = try c.decodeIfPresent(Double.self, forKey: .distanceKm)
        details = try c.decodeIfPresent(String.self, forKey: .details)
        pace = try c.decodeIfPresent(String.self, forKey: .pace)
        phase = try c.decodeIfPresent(String.self, forKey: .phase)
        weeklyTargetKm = try c.decodeIfPresent(Double.self, forKey: .weeklyTargetKm)
        weekGoal = try c.decodeIfPresent(String.self, forKey: .weekGoal)
        weekFocus = try c.decodeIfPresent(String.self, forKey: .weekFocus)
        originalType = try c.decodeIfPresent(String.self, forKey: .originalType)
        classificationNote = try c.decodeIfPresent(String.self, forKey: .classificationNote)
    }
}

public struct TrainingPlan: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var race: String
    public var goal: String
    public var weeks: Int
    public var currentWeek: Int
    public var startDate: String?
    public var raceDate: String?
    public var sessions: [Workout]
    public init(id: String = UUID().uuidString, name: String = "Imported plan", race: String = "Marathon",
                goal: String = "", weeks: Int, currentWeek: Int = 1, startDate: String? = nil,
                raceDate: String? = nil, sessions: [Workout]) {
        self.id = id; self.name = name; self.race = race; self.goal = goal; self.weeks = weeks
        self.currentWeek = currentWeek; self.startDate = startDate; self.raceDate = raceDate; self.sessions = sessions
    }
    enum CodingKeys: String, CodingKey { case id, name, race, goal, weeks, currentWeek, startDate, raceDate, sessions }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessions = try c.decode([Workout].self, forKey: .sessions)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Imported plan"
        race = try c.decodeIfPresent(String.self, forKey: .race) ?? "Marathon"
        goal = try c.decodeIfPresent(String.self, forKey: .goal) ?? ""
        weeks = try c.decodeIfPresent(Int.self, forKey: .weeks) ?? sessions.map(\.week).max() ?? 1
        currentWeek = try c.decodeIfPresent(Int.self, forKey: .currentWeek) ?? 1
        startDate = try c.decodeIfPresent(String.self, forKey: .startDate)
        raceDate = try c.decodeIfPresent(String.self, forKey: .raceDate)
    }
    public func validated() throws -> Self {
        guard (1...52).contains(weeks), (1...weeks).contains(currentWeek), (1...2000).contains(sessions.count) else {
            throw BuildError.invalid("A plan needs 1–52 weeks and 1–2,000 sessions.")
        }
        for (value, label) in [(startDate, "Start date"), (raceDate, "Race date")] {
            if let value, !value.isEmpty, BuildCalendar.date(value) == nil { throw BuildError.invalid("\(label) must be a valid YYYY-MM-DD date.") }
        }
        var keys = Set<String>()
        for (index, workout) in sessions.enumerated() {
            guard (1...weeks).contains(workout.week), BuildCalendar.days.contains(workout.day),
                  !workout.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, workout.title.count <= 240,
                  PlanImporter.types.contains(workout.type) else { throw BuildError.invalid("Session \(index + 1) has an invalid week, day, title or type.") }
            if let km = workout.distanceKm, !km.isFinite || !(0...300).contains(km) { throw BuildError.invalid("Session \(index + 1): distance must be 0–300 km or blank.") }
            if let km = workout.weeklyTargetKm, !km.isFinite || !(0...1000).contains(km) { throw BuildError.invalid("Session \(index + 1): invalid weekly target.") }
            guard keys.insert(workout.id).inserted else { throw BuildError.invalid("Duplicate session: week \(workout.week), \(workout.day), \(workout.title).") }
        }
        var copy = self
        copy.sessions.sort { $0.week == $1.week ? BuildCalendar.days.firstIndex(of: $0.day)! < BuildCalendar.days.firstIndex(of: $1.day)! : $0.week < $1.week }
        return copy
    }
}

public struct Activity: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var date: String
    public var distanceKm: Double
    public var movingSeconds: Double
    public var source: String
    public var averageHeartrate: Double?
    public init(id: String = UUID().uuidString, name: String, date: String, distanceKm: Double,
                movingSeconds: Double, source: String = "manual", averageHeartrate: Double? = nil) {
        self.id = id; self.name = name; self.date = date; self.distanceKm = distanceKm
        self.movingSeconds = movingSeconds; self.source = source; self.averageHeartrate = averageHeartrate
    }
}

public enum ReviewOutcome: Int, CaseIterable, Identifiable, Sendable {
    case asPlanned = 100, mostly = 84, modified = 58, missed = 15
    public var id: Int { rawValue }
    public var label: String { switch self { case .asPlanned: "As planned"; case .mostly: "Mostly"; case .modified: "Modified"; case .missed: "Missed" } }
}

public struct WorkoutReview: Codable, Equatable, Sendable {
    public var score: Int
    public var label: String
    public var at: String
    public var notes: String
    public var activityId: String?
    public var actualDistanceKm: Double?
    public var movingSeconds: Double?
    public var rpe: Double?
    public init(outcome: ReviewOutcome, notes: String = "", activityId: String? = nil,
                actualDistanceKm: Double? = nil, movingSeconds: Double? = nil, rpe: Double? = nil, now: Date = Date()) {
        score = outcome.rawValue; label = outcome.label; at = ISO8601DateFormatter().string(from: now)
        self.notes = notes; self.activityId = activityId; self.actualDistanceKm = actualDistanceKm
        self.movingSeconds = movingSeconds; self.rpe = rpe
    }

    enum CodingKeys: String, CodingKey { case score, label, at, notes, activityId, actualDistanceKm, movingSeconds, rpe }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        score = try c.decode(Int.self, forKey: .score)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ReviewOutcome(rawValue: score)?.label ?? "Review"
        at = try c.decodeIfPresent(String.self, forKey: .at) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        activityId = try c.decodeIfPresent(String.self, forKey: .activityId)
        actualDistanceKm = try c.decodeIfPresent(Double.self, forKey: .actualDistanceKm)
        movingSeconds = try c.decodeIfPresent(Double.self, forKey: .movingSeconds)
        rpe = try c.decodeIfPresent(Double.self, forKey: .rpe)
    }
}

public struct RunnerProfile: Codable, Equatable, Sendable {
    public var name: String
    public var source: String
    public var onboarded: Bool
    public init(name: String = "Runner", source: String = "manual", onboarded: Bool = false) {
        self.name = name; self.source = source; self.onboarded = onboarded
    }

    enum CodingKeys: String, CodingKey { case name, source, onboarded }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Runner"
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? "manual"
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? true
    }
}

public struct TrainingSnapshot: Codable, Equatable, Sendable {
    public var format = "BUILD_BACKUP"
    public var version = 1
    public var exportedAt: String?
    public var plan: TrainingPlan?
    public var activities: [Activity]
    public var assessments: [String: WorkoutReview]
    public var profile: RunnerProfile
    public init(plan: TrainingPlan? = nil, activities: [Activity] = [], assessments: [String: WorkoutReview] = [:], profile: RunnerProfile = .init()) {
        self.plan = plan; self.activities = activities; self.assessments = assessments; self.profile = profile
    }
    public func validated(requirePlan: Bool = false) throws -> Self {
        guard format == "BUILD_BACKUP", version == 1 else { throw BuildError.invalid("Choose a BUILD version 1 backup.") }
        if requirePlan && plan == nil { throw BuildError.invalid("The backup has no plan.") }
        var copy = self
        copy.plan = try plan?.validated()
        guard activities.count <= 100_000 else { throw BuildError.invalid("The backup has too many activities.") }
        let ids = Set(activities.map(\.id))
        guard ids.count == activities.count else { throw BuildError.invalid("Duplicate activity IDs in backup.") }
        for activity in activities {
            guard !activity.id.isEmpty, activity.distanceKm.isFinite, (0...300).contains(activity.distanceKm),
                  activity.movingSeconds.isFinite, (0...604800).contains(activity.movingSeconds),
                  activity.date.isEmpty || BuildCalendar.date(activity.date) != nil else { throw BuildError.invalid("Invalid activity: \(activity.name).") }
            if let hr = activity.averageHeartrate, !hr.isFinite || !(0...250).contains(hr) { throw BuildError.invalid("Invalid heart rate in \(activity.name).") }
        }
        let sessionIDs = Set(plan?.sessions.map(\.id) ?? [])
        var linked = Set<String>()
        for (key, review) in assessments {
            guard sessionIDs.contains(key), ReviewOutcome(rawValue: review.score) != nil else { throw BuildError.invalid("A review does not match this plan or uses an unsupported score.") }
            if let id = review.activityId {
                guard ids.contains(id), linked.insert(id).inserted, review.score != 15 else { throw BuildError.invalid("Invalid or duplicate activity match in backup.") }
            }
            if let km = review.actualDistanceKm, !km.isFinite || !(0...300).contains(km) { throw BuildError.invalid("Invalid review distance.") }
            if let time = review.movingSeconds, !time.isFinite || !(0...604800).contains(time) { throw BuildError.invalid("Invalid review duration.") }
            if let rpe = review.rpe, !rpe.isFinite || !(1...10).contains(rpe) { throw BuildError.invalid("Effort must be 1–10.") }
        }
        return copy
    }
    public func encoded() throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }
}
