import Foundation

/// Garmin sync through BUILD's server (`/api/garmin/activities`). The Garmin key stays on the server;
/// the app only holds the owner's BUILD sync code.
public enum GarminSync {
    public static let defaultServer = URL(string: "https://build-nu-sage.vercel.app")!

    /// Runs from Garmin, or Strava runs saved by earlier versions, count for automatic matching.
    public static func isSynced(_ activity: Activity) -> Bool { ["garmin-api", "strava-api"].contains(activity.source) }

    public struct Response: Decodable, Sendable {
        public var activities: [Activity]
        public var truncated: Bool?
    }

    public struct Merge: Equatable, Sendable {
        public var snapshot: TrainingSnapshot
        public var added: Int
        public var updated: Int
    }

    /// Adds new runs and refreshes edited Garmin runs in place. Ids never change, so reviews stay attached.
    public static func merge(_ incoming: [Activity], into data: TrainingSnapshot) -> Merge {
        var next = data, added = 0, updated = 0
        var index = Dictionary(uniqueKeysWithValues: next.activities.enumerated().map { ($1.id, $0) })
        for run in incoming where run.source == "garmin-api" {
            if let i = index[run.id] {
                if next.activities[i].source == "garmin-api" && next.activities[i] != run { next.activities[i] = run; updated += 1 }
            } else {
                index[run.id] = next.activities.count; next.activities.append(run); added += 1
            }
        }
        if added + updated > 0 || incoming.contains(where: { $0.source == "garmin-api" }) { next.profile.source = "garmin-api" }
        return Merge(snapshot: next, added: added, updated: updated)
    }

    /// The first day to ask Garmin for: the plan start, or 120 days back, whichever is earlier.
    public static func since(_ plan: TrainingPlan?, today: Date = Date()) -> String {
        let fallback = BuildCalendar.today(today.addingTimeInterval(-120 * 86_400)), now = BuildCalendar.today(today)
        if let start = plan?.startDate, BuildCalendar.date(start) != nil, start < fallback, start <= now { return start }
        return fallback
    }

    public static func request(server: URL = defaultServer, code: String, since: String) -> URLRequest {
        var components = URLComponents(url: server.appendingPathComponent("api/garmin/activities"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "since", value: since)]
        var request = URLRequest(url: components.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !code.isEmpty { request.setValue("Bearer \(code)", forHTTPHeaderField: "Authorization") }
        return request
    }

    public enum Failure: LocalizedError, Equatable, Sendable {
        case codeRejected, server(String), offline
        public var errorDescription: String? {
            switch self {
            case .codeRejected: "That sync code was not accepted."
            case .offline: "Garmin sync needs a connection. Your saved training is safe."
            case .server(let code): [
                "rate_limited": "Garmin is busy. Try again in a few minutes.",
                "key_rejected": "Garmin rejected the server's API key. Update it in Vercel.",
                "sync_timeout": "Garmin took too long to answer. Try again.",
                "not_configured": "Garmin sync is not set up on the server.",
                "token_failed": "Garmin would not issue an access token. Try again later.",
                "garmin_request_failed": "Garmin refused the activity request.",
                "invalid_response": "Garmin sent an unexpected reply."
            ][code] ?? "Sync could not finish. Your saved training is safe."
            }
        }
    }

    /// Interprets the server's reply. Kept separate from networking so it can be tested.
    public static func decode(status: Int, body: Data) throws -> Response {
        if status == 401 { throw Failure.codeRejected }
        guard (200..<300).contains(status) else {
            let code = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["error"] as? String ?? ""
            throw Failure.server(code)
        }
        return try JSONDecoder().decode(Response.self, from: body)
    }
}
