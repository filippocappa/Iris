import Foundation

nonisolated enum HistoryManager {

    struct Entry: Codable, Identifiable {
        let id: UUID
        let date: Date
        let ocrText: String
        let answer: String
        let confidence: Double
        let reasoning: String
    }

    private static let maxEntries = 50

    private static var fileURL: URL {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first!.appendingPathComponent("Iris", isDirectory: true)

        // Ensure directory exists
        try? FileManager.default.createDirectory(
            at: appSupport, withIntermediateDirectories: true
        )

        return appSupport.appendingPathComponent("history.json")
    }

    static func add(_ entry: Entry) {
        var entries = loadAll()
        entries.insert(entry, at: 0) // newest first
        if entries.count > maxEntries {
            entries = Array(entries.prefix(maxEntries))
        }
        save(entries)
    }

    static func loadAll() -> [Entry] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([Entry].self, from: data)
        } catch {
            print("[Iris] HistoryManager: failed to load — \(error)")
            return []
        }
    }

    static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    private static func save(_ entries: [Entry]) {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(entries)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            print("[Iris] HistoryManager: failed to save — \(error)")
        }
    }
}
