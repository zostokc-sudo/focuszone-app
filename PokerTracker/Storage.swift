import Foundation

/// Copie de secours de l'historique (fichier dans le conteneur de l'app).
enum Storage {
    private static let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("state.json")
    }()

    static func save(_ json: String) {
        try? json.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Renvoie le JSON seulement s'il est valide (il est injecté tel quel dans la page).
    static func load() -> String? {
        guard let text = try? String(contentsOf: url, encoding: .utf8),
              let data = text.data(using: .utf8),
              (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else { return nil }
        return text
    }
}
