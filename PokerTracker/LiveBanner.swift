import ActivityKit
import Foundation

/// Bandeau sur l'écran verrouillé : temps écoulé de la session + prochaine note.
enum LiveBanner {
    private static var current: Activity<FocusAttributes>?

    static func handle(_ body: [String: Any]) {
        guard #available(iOS 16.2, *) else { return }
        switch body["action"] as? String {
        case "sync": sync(body)
        default: end()
        }
    }

    @available(iOS 16.2, *)
    private static func sync(_ b: [String: Any]) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let startMs = (b["start"] as? Double) ?? 0
        let nextMs = (b["next"] as? Double) ?? 0
        let state = FocusAttributes.ContentState(
            next: nextMs > 0 ? Date(timeIntervalSince1970: nextMs / 1000) : nil,
            waiting: (b["waiting"] as? Bool) ?? false,
            rate: (b["rate"] as? Bool) ?? false,
            interval: (b["interval"] as? Double) ?? 600,
            title: (b["title"] as? String) ?? "Focus Zone",
            nextLabel: (b["nextLabel"] as? String) ?? "",
            waitingLabel: (b["waitingLabel"] as? String) ?? "")
        let start = Date(timeIntervalSince1970: startMs / 1000)
        if current == nil { current = Activity<FocusAttributes>.activities.first { $0.attributes.start == start } }
        if let a = current, a.attributes.start == start {
            Task { await a.update(ActivityContent(state: state, staleDate: nil)) }
        } else {
            end()
            current = try? Activity.request(attributes: FocusAttributes(start: start),
                                            content: ActivityContent(state: state, staleDate: nil))
        }
    }

    static func end() {
        guard #available(iOS 16.2, *) else { return }
        let all = Activity<FocusAttributes>.activities
        current = nil
        Task { for a in all { await a.end(nil, dismissalPolicy: .immediate) } }
    }
}
