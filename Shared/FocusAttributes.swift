import ActivityKit
import Foundation

/// Données du bandeau d'écran verrouillé (Live Activity) : partagées entre l'app et l'extension.
struct FocusAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var next: Date?          // prochaine note ; nil = rien de prévu
        var waiting: Bool        // true = une note est à faire maintenant
        var rate: Bool = false   // true = la note de concentration est due : boutons 1-10 affichés
        var interval: Double = 600 // secondes entre deux notes
        var title: String
        var nextLabel: String
        var waitingLabel: String
    }
    var start: Date              // début de la session : le chronomètre tourne tout seul
}
