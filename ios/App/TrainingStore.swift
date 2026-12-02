import SwiftUI
import Observation
import UniformTypeIdentifiers
import BuildCore

@Observable @MainActor
final class TrainingStore {
    private(set) var data = TrainingSnapshot()
    private(set) var revision = 0
    var loadingIssue: String?
    private let disk: DiskStore
    init(directory: URL? = nil) {
        let root = directory ?? URL.applicationSupportDirectory.appendingPathComponent("BUILD", isDirectory: true)
        disk = DiskStore(directory: root)
        do { data = try disk.load() }
        catch { loadingIssue = "Saved training could not be read. Restore a backup to recover it. The original file has been kept." }
    }
    var plan: TrainingPlan? { data.plan }
    var assessment: ProgressAssessment { TrainingEngine.assessment(data) }
    var matches: [String: String] { TrainingEngine.automaticMatches(data) }
    var pending: [Activity] {
        let ids = Set(data.assessments.values.compactMap(\.activityId))
        return data.activities.filter { !ids.contains($0.id) }.sorted { $0.date > $1.date }
    }
    func commit(_ candidate: TrainingSnapshot) throws {
        let checked = try candidate.validated()
        try disk.save(checked)
        data = checked; loadingIssue = nil; revision += 1
    }
    func importDraft(_ draft: ImportDraft) throws {
        if draft.isBackup { try commit(draft.snapshot.validated(requirePlan: true)) }
        else {
            var next = data
            next.plan = try draft.snapshot.plan?.validated(); next.assessments = [:]; next.profile.onboarded = true
            try commit(next)
        }
    }
    func savePlan(_ plan: TrainingPlan) throws { var next = data; next.plan = try plan.validated(); try commit(next) }
    func saveReview(_ review: WorkoutReview, for workout: Workout) throws {
        guard plan?.sessions.contains(where: { $0.id == workout.id }) == true else { throw BuildError.invalid("This session is no longer in the plan.") }
        var next = data
        if let activityID = review.activityId {
            if let current = next.assessments[workout.id]?.activityId, current != activityID { throw BuildError.invalid("This session already has another run. Remove its review before changing the match.") }
            next.assessments = next.assessments.filter { $0.value.activityId != activityID || $0.key == workout.id }
        }
        next.assessments[workout.id] = review
        try commit(next)
    }
    func removeReview(for workout: Workout) throws { var next = data; next.assessments.removeValue(forKey: workout.id); try commit(next) }
    func addActivity(_ activity: Activity) throws {
        var next = data
        guard !next.activities.contains(where: { $0.id == activity.id }) else { throw BuildError.invalid("This run is already saved.") }
        next.activities.append(activity); try commit(next)
    }
    func recoveryDraft() throws -> ImportDraft { ImportDraft(snapshot: try disk.previousSnapshot(), isBackup: true) }
    func backupData() throws -> Data {
        var copy = try data.validated(requirePlan: true)
        copy.exportedAt = ISO8601DateFormatter().string(from: Date())
        return try copy.encoded()
    }
    func run(for workout: Workout) -> Activity? {
        if let id = data.assessments[workout.id]?.activityId { return data.activities.first { $0.id == id } }
        return data.activities.first { matches[$0.id] == workout.id }
    }
    func status(_ workout: Workout) -> String {
        if workout.type == "rest" { return "Optional" }
        if let review = data.assessments[workout.id] { return ReviewOutcome(rawValue: review.score)?.label ?? "Reviewed" }
        if run(for: workout) != nil { return "Ready to review" }
        return plan.map { BuildCalendar.isDue(workout, in: $0) ? "Awaiting review" : "Planned" } ?? "Planned"
    }
}

struct BackupFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw BuildError.invalid("The backup could not be read.") }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
