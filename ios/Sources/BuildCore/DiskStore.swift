import Foundation

public struct DiskStore: Sendable {
    public let directory: URL
    public var file: URL { directory.appendingPathComponent("training.json") }
    public var previous: URL { directory.appendingPathComponent("training.previous.json") }
    public init(directory: URL) { self.directory = directory }
    public func load() throws -> TrainingSnapshot {
        guard FileManager.default.fileExists(atPath: file.path) else { return TrainingSnapshot() }
        return try JSONDecoder().decode(TrainingSnapshot.self, from: Data(contentsOf: file)).validated()
    }
    public func save(_ snapshot: TrainingSnapshot) throws {
        let checked = try snapshot.validated(), bytes = try checked.encoded()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: file.path) {
            let existing = try Data(contentsOf: file)
            // Keep a previous revision before the atomic replacement. Failure leaves the current file alone.
            try write(existing, to: previous)
        }
        try write(bytes, to: file)
    }
    public func previousSnapshot() throws -> TrainingSnapshot {
        try JSONDecoder().decode(TrainingSnapshot.self, from: Data(contentsOf: previous)).validated(requirePlan: true)
    }
    private func write(_ data: Data, to url: URL) throws {
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
        #else
        try data.write(to: url, options: [.atomic])
        #endif
    }
}
