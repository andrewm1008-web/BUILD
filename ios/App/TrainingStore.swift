import SwiftUI
import Observation
import UniformTypeIdentifiers
import Security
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
    // MARK: Garmin sync
    private(set) var syncing = false
    private(set) var syncMessage: String?
    private(set) var syncFailed = false
    private(set) var lastSync: Date? = UserDefaults.standard.object(forKey: "build.lastGarminSync") as? Date
    private(set) var hasSyncCode = SyncCodeStore.read() != nil
    func saveSyncCode(_ code: String) throws {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw BuildError.invalid("Enter your BUILD sync code.") }
        try SyncCodeStore.save(trimmed); hasSyncCode = true
    }
    func forgetSyncCode() { SyncCodeStore.delete(); hasSyncCode = false; syncMessage = nil; syncFailed = false }
    /// Pulls runs from Garmin through BUILD's server and adds them. Reviews and the plan are never touched.
    func syncGarmin() async {
        guard !syncing, let code = SyncCodeStore.read() else { return }
        syncing = true; defer { syncing = false }
        do {
            let request = GarminSync.request(code: code, since: GarminSync.since(plan))
            let (body, response): (Data, URLResponse)
            do { (body, response) = try await URLSession.shared.data(for: request) }
            catch { throw GarminSync.Failure.offline }
            let reply = try GarminSync.decode(status: (response as? HTTPURLResponse)?.statusCode ?? 0, body: body)
            let merged = GarminSync.merge(reply.activities, into: data)
            if merged.snapshot != data { try commit(merged.snapshot) }
            lastSync = Date(); UserDefaults.standard.set(lastSync, forKey: "build.lastGarminSync")
            syncFailed = false
            syncMessage = merged.added == 0 && merged.updated == 0 ? "Up to date."
                : "\(merged.added) new run\(merged.added == 1 ? "" : "s")\(merged.updated > 0 ? ", \(merged.updated) updated" : "")."
        } catch {
            syncFailed = true
            syncMessage = (error as? LocalizedError)?.errorDescription ?? "Sync could not finish. Your saved training is safe."
        }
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

/// The BUILD sync code lives in the iPhone's Keychain, never in the training file or backups.
enum SyncCodeStore {
    private static var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword,
                                               kSecAttrService as String: "BUILD.garmin", kSecAttrAccount as String: "syncCode"] }
    static func read() -> String? {
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func save(_ code: String) throws {
        delete()
        var q = query; q[kSecValueData as String] = Data(code.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else { throw BuildError.invalid("The sync code could not be saved.") }
    }
    static func delete() { SecItemDelete(query as CFDictionary) }
}
