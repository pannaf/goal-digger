import Foundation

/// A one-line summary of a recorded game, persisted for the Stats tab.
struct SessionStat: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let duration: Double        // seconds
    let shots: Int
    let goals: Int
    let maxThrowMph: Double     // fastest shot (0 if no cage was visible to calibrate)
}

/// Tiny JSON-file store for per-session stats (sits next to the clips).
enum SessionStore {
    private static var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("sessions.json")
    }

    /// All sessions, newest first.
    static func load() -> [SessionStat] {
        guard let data = try? Data(contentsOf: url),
              let stats = try? JSONDecoder().decode([SessionStat].self, from: data) else { return [] }
        return stats.sorted { $0.date > $1.date }
    }

    static func add(_ stat: SessionStat) {
        var all = load()
        all.append(stat)
        if let data = try? JSONEncoder().encode(all) { try? data.write(to: url) }
    }

    static func clear() { try? FileManager.default.removeItem(at: url) }
}
