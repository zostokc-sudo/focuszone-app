import AppIntents
import ActivityKit
import Foundation

/// Bouton 1-10 du bandeau d'écran verrouillé : enregistre la note sans ouvrir l'app.
/// La page la récupère à la prochaine ouverture (UserDefaults "pendingRatings").
@available(iOS 17.0, *)
struct RateFocusIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Rate focus"
    @Parameter(title: "Score") var score: Int

    init() {}
    init(score: Int) { self.score = score }

    func perform() async throws -> some IntentResult {
        var arr = UserDefaults.standard.array(forKey: "pendingRatings") as? [[String: Double]] ?? []
        arr.append(["v": Double(score), "t": Date().timeIntervalSince1970 * 1000])
        UserDefaults.standard.set(arr, forKey: "pendingRatings")
        for a in Activity<FocusAttributes>.activities {
            var st = a.content.state
            st.rate = false; st.waiting = false
            st.next = Date().addingTimeInterval(st.interval)
            await a.update(ActivityContent(state: st, staleDate: nil))
        }
        return .result()
    }
}
