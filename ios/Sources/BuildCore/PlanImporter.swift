import Foundation

public struct ImportDraft: Identifiable, Sendable {
    public let id = UUID()
    public var snapshot: TrainingSnapshot
    public var isBackup: Bool
    public init(snapshot: TrainingSnapshot, isBackup: Bool) { self.snapshot = snapshot; self.isBackup = isBackup }
}

public enum PlanImporter {
    public static let types: Set<String> = ["easy", "long", "marathon", "interval", "threshold", "steady", "recovery", "strength", "cross", "rest", "race"]
    public static func parse(_ data: Data, filename: String) throws -> ImportDraft {
        guard data.count <= 10_000_000 else { throw BuildError.invalid("Choose a file under 10 MB.") }
        if filename.lowercased().hasSuffix(".csv") {
            guard data.count <= 2_000_000, let text = String(data: data, encoding: .utf8) else { throw BuildError.invalid("Choose a UTF-8 CSV under 2 MB.") }
            return ImportDraft(snapshot: TrainingSnapshot(plan: try csv(text)), isBackup: false)
        }
        let decoder = JSONDecoder()
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw BuildError.invalid("Choose a plan JSON or BUILD backup.") }
        if root["format"] != nil {
            return ImportDraft(snapshot: try decoder.decode(TrainingSnapshot.self, from: data).validated(requirePlan: true), isBackup: true)
        }
        return ImportDraft(snapshot: TrainingSnapshot(plan: try decoder.decode(TrainingPlan.self, from: data).validated()), isBackup: false)
    }
    public static func csv(_ source: String) throws -> TrainingPlan {
        let rows = try CSV.rows(source)
        guard rows.count >= 2 else { throw BuildError.invalid("Include a header and at least one session.") }
        let headers = rows[0].map { $0.replacingOccurrences(of: "\u{FEFF}", with: "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        guard Set(headers).count == headers.count else { throw BuildError.invalid("CSV column names must be unique.") }
        var sessions: [Workout] = []
        for (index, row) in rows.dropFirst().enumerated() {
            guard row.count == headers.count else { throw BuildError.invalid("CSV row \(index + 2) has \(row.count) columns; expected \(headers.count).") }
            let values = Dictionary(uniqueKeysWithValues: zip(headers, row))
            func pick(_ aliases: [String]) -> String {
                for alias in aliases { if let value = values[alias]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty { return value } }
                return ""
            }
            guard let week = Int(pick(["week", "wk"])) else { throw BuildError.invalid("CSV row \(index + 2): enter a whole training week.") }
            let suppliedDay = pick(["day", "weekday"]).prefix(3).lowercased()
            guard let day = BuildCalendar.days.first(where: { $0.lowercased() == suppliedDay }) else { throw BuildError.invalid("CSV row \(index + 2): use Mon–Sun for Day.") }
            let distance = pick(["distancekm", "distance km", "distance_km", "distance", "km"])
            let weekly = pick(["weeklytargetkm", "weekly target km", "weekly_target_km"])
            func optionalNumber(_ value: String, label: String) throws -> Double? {
                if value.isEmpty { return nil }
                guard let number = Double(value), number.isFinite else { throw BuildError.invalid("CSV row \(index + 2): \(label) must be a number or blank.") }
                return number
            }
            let rawType = pick(["type", "session type", "workout type"])
            let type = try normalizedType(rawType.isEmpty ? "easy" : rawType)
            let details = pick(["details", "description"]), pace = pick(["pace"])
            let target = pick(["target"])
            var workout = Workout(week: week, day: day, title: pick(["title", "session", "workout", "workout name"]), type: type,
                                  target: target.isEmpty ? ([details, pace].filter { !$0.isEmpty }.joined(separator: " · ")) : target,
                                  objective: pick(["objective", "purpose", "why it matters"]),
                                  distanceKm: try optionalNumber(distance, label: "distance in kilometres"))
            if workout.target.isEmpty { workout.target = "As prescribed" }
            workout.details = details.isEmpty ? nil : details; workout.pace = pace.isEmpty ? nil : pace
            workout.phase = values["phase"]; workout.weekGoal = values["weekgoal"] ?? values["week goal"] ?? values["week_goal"]
            workout.weekFocus = values["weekfocus"] ?? values["week focus"] ?? values["week_focus"]
            workout.weeklyTargetKm = try optionalNumber(weekly, label: "weekly target")
            sessions.append(workout)
        }
        return try TrainingPlan(weeks: sessions.map(\.week).max() ?? 1, sessions: sessions).validated()
    }
    public static func normalizedType(_ value: String) throws -> String {
        let t = value.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if types.contains(t) { return t }
        for (pattern, result) in [("long", "long"), ("marathon", "marathon"), ("tempo", "threshold"), ("threshold", "threshold"),
                                  ("interval", "interval"), ("speed", "interval"), ("track", "interval"), ("gym", "strength"),
                                  ("cross", "cross"), ("cycle", "cross"), ("swim", "cross"), ("pilates", "cross")] {
            if t.contains(pattern) { return result }
        }
        if t == "mp" { return "marathon" }
        throw BuildError.invalid("Unsupported workout type: \(value).")
    }
}

public enum CSV {
    public static func rows(_ source: String) throws -> [[String]] {
        let chars = Array(source); var rows: [[String]] = [], row: [String] = [], field = "", quoted = false, i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\"" {
                if quoted && i + 1 < chars.count && chars[i + 1] == "\"" { field.append("\""); i += 1 }
                else { quoted.toggle() }
            } else if c == "," && !quoted { row.append(field); field = "" }
            else if (c == "\n" || c == "\r" || c == "\r\n") && !quoted {
                row.append(field)
                if row.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) { rows.append(row) }
                row = []; field = ""
                if c == "\r", i + 1 < chars.count, chars[i + 1] == "\n" { i += 1 }
            } else { field.append(c) }
            i += 1
        }
        guard !quoted else { throw BuildError.invalid("A quoted CSV field is not closed.") }
        row.append(field)
        if row.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) { rows.append(row) }
        return rows
    }
}

public struct ClassificationSuggestion: Identifiable, Sendable {
    public var id: String { workoutID }
    public let workoutID: String
    public let original: String
    public let proposed: String
    public let reason: String
    public static func all(in plan: TrainingPlan) -> [Self] {
        plan.sessions.compactMap { workout in
            guard workout.originalType == nil else { return nil }
            let title = workout.title.lowercased()
            let proposal: (String, String)?
            if workout.type == "easy" && title.contains("steady") { proposal = ("steady", "The title specifies steady work.") }
            else if workout.type == "interval" && title.contains("easy") && title.contains("strides") { proposal = ("easy", "Easy running with strides may not be an interval workout.") }
            else if workout.type != "rest" && title.hasPrefix("rest or") { proposal = ("rest", "Optional rest does not require a review.") }
            else if workout.type == "long" && workout.week == plan.weeks && title.contains("marathon") { proposal = ("race", "Race day is excluded from training execution scoring.") }
            else { proposal = nil }
            guard let proposal else { return nil }
            return Self(workoutID: workout.id, original: workout.type, proposed: proposal.0, reason: proposal.1)
        }
    }
}
