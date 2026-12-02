import Foundation
import Testing
@testable import BuildCore

private func fixture(_ extensionName: String) throws -> Data {
    let url = Bundle.module.url(forResource: "plan", withExtension: extensionName, subdirectory: "Fixtures")!
    return try Data(contentsOf: url)
}

@Test func suppliedPlanPreservesAllSessionsAndUnspecifiedDistances() throws {
    let json = try PlanImporter.parse(fixture("json"), filename: "plan.json")
    let csv = try PlanImporter.parse(fixture("csv"), filename: "plan.csv")
    let plan = try #require(json.snapshot.plan)
    #expect(plan.sessions.count == 84)
    #expect(plan.sessions.filter { $0.distanceKm != nil }.count == 61)
    #expect(csv.snapshot.plan?.sessions == plan.sessions)
    #expect(plan.raceDate == nil)
    #expect(plan.startDate == nil)
    #expect(plan.goal == "2:39:59")
    #expect(ClassificationSuggestion.all(in: plan).count == 5)
    #expect(plan.sessions.first { $0.title == "London Marathon" }?.type == "long")
}

@Test func backupRoundTripsWithoutChangingWorkoutIdentity() throws {
    let draft = try PlanImporter.parse(fixture("json"), filename: "plan.json")
    let encoded = try draft.snapshot.encoded()
    let reloaded = try PlanImporter.parse(encoded, filename: "backup.json")
    #expect(reloaded.isBackup)
    #expect(reloaded.snapshot == draft.snapshot)
}

@Test func quotedCSVAndInvalidRows() throws {
    let rows = try CSV.rows("Week,Day,Title\r\n1,Mon,\"Easy, controlled\"\r\n1,Tue,\"Line one\nLine two\"")
    #expect(rows.count == 3)
    #expect(rows[1][2] == "Easy, controlled")
    #expect(rows[2][2] == "Line one\nLine two")
    #expect(throws: (any Error).self) { try PlanImporter.csv("Week,Day,Title\n1,Bad,Run") }
    #expect(throws: (any Error).self) { try PlanImporter.csv("Week,Day,Title,Distance\n1,Mon,Run,unknown") }
    #expect(throws: (any Error).self) { try CSV.rows("Week,Day,Title\n1,Mon,\"Unclosed") }
}

@Test func dateArithmeticDoesNotShiftAcrossDST() {
    #expect(BuildCalendar.start(raceDate: "2027-04-25", weeks: 12) == "2027-02-01")
    #expect(BuildCalendar.start(raceDate: "2027-04-24", weeks: 12) == "2027-01-31")
    #expect(BuildCalendar.date("2027-02-30") == nil)
    #expect(BuildFormat.goalSeconds("2:39:59") == 9599)
    #expect(BuildFormat.pace(seconds: 9599, km: 42.195) == "3:47/km")
    #expect(BuildFormat.goalSeconds("3:30") == 12600)
}

@Test func executionMatchesExistingRulesAndExcludesRestAndRace() throws {
    let sessions = [Workout(week: 1, day: "Mon", title: "Long", type: "long"), Workout(week: 1, day: "Tue", title: "Intervals", type: "interval"), Workout(week: 1, day: "Wed", title: "Easy"), Workout(week: 1, day: "Thu", title: "Easy 2"), Workout(week: 1, day: "Sat", title: "Rest", type: "rest"), Workout(week: 1, day: "Sun", title: "Race", type: "race")]
    let plan = TrainingPlan(weeks: 1, startDate: "2026-10-12", sessions: sessions)
    var data = TrainingSnapshot(plan: plan)
    #expect(TrainingEngine.assessment(data, today: "2026-10-20").score == nil)
    #expect(TrainingEngine.assessment(data, today: "2026-10-20").due == 4)
    data.assessments[sessions[0].id] = WorkoutReview(outcome: .asPlanned)
    data.assessments[sessions[1].id] = WorkoutReview(outcome: .missed)
    let result = TrainingEngine.assessment(data, today: "2026-10-20")
    let execution = (100 + 15 * 0.86) / 1.86
    #expect(abs((result.execution ?? 0) - execution) < 0.0001)
    #expect(result.missedPenalty == 4)
    #expect(result.score == Int((execution - 4).rounded()))
    #expect(result.outlook == nil)
    #expect(ReviewOutcome.modified.rawValue == 58)
}

@Test func matchingNeverInventsAReviewOrReusesOneRun() throws {
    let workout = Workout(week: 1, day: "Mon", title: "Easy 8 km", distanceKm: 8)
    let plan = TrainingPlan(weeks: 1, startDate: "2026-10-12", sessions: [workout])
    let run = Activity(id: "strava-1", name: "Run", date: "2026-10-12", distanceKm: 8.1, movingSeconds: 2400, source: "strava-api")
    let data = TrainingSnapshot(plan: plan, activities: [run])
    #expect(TrainingEngine.automaticMatches(data)[run.id] == workout.id)
    #expect(data.assessments.isEmpty)
    var competing = data
    competing.activities.append(Activity(id: "strava-2", name: "Run", date: run.date, distanceKm: 8.1, movingSeconds: 2400, source: "strava-api"))
    #expect(TrainingEngine.automaticMatches(competing).isEmpty)
    var manual = data; manual.activities[0].source = "manual"
    #expect(TrainingEngine.automaticMatches(manual).isEmpty)
}

@Test func duplicateLinksAreRejectedAndAtomicStorageRetainsPreviousRevision() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let disk = DiskStore(directory: root)
    let draft = try PlanImporter.parse(fixture("json"), filename: "plan.json")
    try disk.save(draft.snapshot)
    var next = draft.snapshot; next.profile.name = "Updated"
    try disk.save(next)
    #expect(try disk.load().profile.name == "Updated")
    #expect(try disk.previousSnapshot() == draft.snapshot)
    let workoutIDs = (try #require(next.plan)).sessions.prefix(2).map(\.id)
    let run = Activity(id: "r1", name: "Run", date: "2026-10-12", distanceKm: 8, movingSeconds: 2400)
    next.activities = [run]
    next.assessments[workoutIDs[0]] = WorkoutReview(outcome: .mostly, activityId: run.id)
    next.assessments[workoutIDs[1]] = WorkoutReview(outcome: .mostly, activityId: run.id)
    #expect(throws: (any Error).self) { try next.validated() }
    #expect(try disk.load().profile.name == "Updated")
}

@Test func pickerDatesStayOnTheChosenDayInNegativeTimeZones() throws {
    let zone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    let date = try #require(BuildCalendar.pickerDate("2027-04-25", timeZone: zone))
    #expect(BuildCalendar.today(date, timeZone: zone) == "2027-04-25")
}

@Test func garminRunsMatchAndMergeWithoutDuplicatesOrLosingReviews() throws {
    let garmin = Activity(id: "garmin-1", name: "Run", date: "2026-12-01", distanceKm: 10, movingSeconds: 2900, source: "garmin-api")
    #expect(GarminSync.isSynced(garmin))
    #expect(!GarminSync.isSynced(Activity(id: "m", name: "Run", date: "2026-12-01", distanceKm: 10, movingSeconds: 2900, source: "manual")))
    let first = GarminSync.merge([garmin], into: TrainingSnapshot())
    #expect(first.added == 1 && first.snapshot.profile.source == "garmin-api")
    var edited = garmin; edited.name = "Easy 10k"
    let second = GarminSync.merge([edited, garmin], into: first.snapshot)
    #expect(second.snapshot.activities.count == 1 && second.added == 0)
    #expect(second.snapshot.activities[0].name == "Run") // a later duplicate in the same batch wins; nothing is added twice
    let manual = Activity(id: "garmin-1", name: "Mine", date: "2026-12-01", distanceKm: 5, movingSeconds: 1500, source: "manual")
    #expect(GarminSync.merge([garmin], into: TrainingSnapshot(activities: [manual])).snapshot.activities == [manual])
}

@Test func garminRequestAndErrorsAreReadable() throws {
    let request = GarminSync.request(code: "abc", since: "2026-11-30")
    #expect(request.url?.absoluteString == "https://build-nu-sage.vercel.app/api/garmin/activities?since=2026-11-30")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer abc")
    #expect(throws: GarminSync.Failure.codeRejected) { try GarminSync.decode(status: 401, body: Data()) }
    #expect(throws: GarminSync.Failure.server("rate_limited")) { try GarminSync.decode(status: 429, body: Data(#"{"error":"rate_limited"}"#.utf8)) }
    let ok = try GarminSync.decode(status: 200, body: Data(#"{"activities":[{"id":"garmin-9","name":"Run","date":"2026-12-01","distanceKm":8,"movingSeconds":2400,"source":"garmin-api","averageHeartrate":140}],"truncated":false}"#.utf8))
    #expect(ok.activities.first?.averageHeartrate == 140)
}
