import Foundation

public enum BuildCalendar {
    public static let days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    private static var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!; return c }
    public static func date(_ value: String?) -> Date? {
        guard let value, value.count == 10 else { return nil }
        let parts = value.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...9999).contains(parts[0]), (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        guard let result = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])), iso(result) == value else { return nil }
        return result
    }
    // DatePicker uses local civil dates; never display a UTC midnight as the previous local day.
    public static func pickerDate(_ value: String?, timeZone: TimeZone = .current) -> Date? {
        guard let value, date(value) != nil else { return nil }
        let parts = value.split(separator: "-").compactMap { Int($0) }
        var local = Calendar(identifier: .gregorian); local.timeZone = timeZone
        return local.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }
    public static func iso(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    public static func today(_ now: Date = Date(), timeZone: TimeZone = .current) -> String {
        var c = Calendar(identifier: .gregorian); c.timeZone = timeZone
        let parts = c.dateComponents([.year, .month, .day], from: now)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
    public static func adding(days: Int, to date: Date) -> Date { calendar.date(byAdding: .day, value: days, to: date)! }
    public static func currentWeek(_ plan: TrainingPlan, today: String = BuildCalendar.today()) -> Int {
        guard let start = date(plan.startDate), let day = date(today) else { return plan.currentWeek }
        let days = calendar.dateComponents([.day], from: start, to: day).day ?? 0
        return max(1, min(plan.weeks, Int(floor(Double(days) / 7)) + 1))
    }
    public static func scheduled(_ workout: Workout, in plan: TrainingPlan) -> String? {
        guard let start = date(plan.startDate), let day = days.firstIndex(of: workout.day) else { return nil }
        let startWeekday = (calendar.component(.weekday, from: start) + 5) % 7
        return iso(adding(days: (workout.week - 1) * 7 + (day - startWeekday + 7) % 7, to: start))
    }
    public static func start(raceDate: String, weeks: Int) -> String? {
        guard let race = date(raceDate), (1...52).contains(weeks) else { return nil }
        return iso(adding(days: -(weeks * 7 - 1), to: race))
    }
    public static func isDue(_ workout: Workout, in plan: TrainingPlan, today: String = BuildCalendar.today()) -> Bool {
        if let scheduled = scheduled(workout, in: plan) { return scheduled <= today }
        return workout.week < currentWeek(plan, today: today)
    }
    public static func daysUntil(_ target: String?, today: String = BuildCalendar.today()) -> Int? {
        guard let target = date(target), let now = date(today) else { return nil }
        return calendar.dateComponents([.day], from: now, to: target).day
    }
}

public enum BuildFormat {
    public static func distance(_ km: Double) -> String { km.formatted(.number.precision(.fractionLength(0...1))) }
    public static func pace(seconds: Double, km: Double) -> String {
        guard seconds > 0, km > 0 else { return "—" }
        let n = Int((seconds / km).rounded())
        return String(format: "%d:%02d/km", n / 60, n % 60)
    }
    public static func goalSeconds(_ goal: String) -> Double? {
        let parts = goal.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }),
              let hours = Double(parts[0]), let minutes = Double(parts[1]), hours < 24, minutes < 60 else { return nil }
        let seconds = parts.count == 3 ? Double(parts[2]) : 0
        guard let seconds, seconds < 60 else { return nil }
        let total = hours * 3600 + minutes * 60 + seconds
        return total > 0 ? total : nil
    }
    public static func duration(_ seconds: Double) -> String {
        guard seconds > 0 else { return "—" }
        let s = Int(seconds), h = s / 3600, m = (s % 3600) / 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }
    public static func clock(_ seconds: Double) -> String {
        let n = Int(seconds)
        return String(format: "%d:%02d:%02d", n / 3600, (n % 3600) / 60, n % 60)
    }
    public static func seconds(_ text: String) throws -> Double? {
        if text.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }),
              parts.dropFirst().allSatisfy({ (Int($0) ?? 60) < 60 }) else { throw BuildError.invalid("Use m:ss or h:mm:ss for moving time.") }
        let seconds = parts.reduce(0.0) { $0 * 60 + (Double($1) ?? 0) }
        guard (0...604800).contains(seconds) else { throw BuildError.invalid("Moving time is out of range.") }
        return seconds
    }
}
