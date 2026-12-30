import Foundation
import SwiftUI
import DeviceActivity
import FamilyControls

/// Blocage d'applications (Temps d'écran) : à la demande, pour une durée, ou chaque jour à heure fixe.
final class FocusBlocker {
    static let shared = FocusBlocker()
    private let center = DeviceActivityCenter()

    private init() { migrate() }

    /// Reprend ce qu'une version précédente gardait dans l'app (avant le partage avec l'extension).
    private func migrate() {
        let old = UserDefaults.standard, new = BlockStore.defaults
        guard new !== old else { return }
        for key in ["focus.selection", "focus.active", "focus.since", "focus.log"] {
            if new.object(forKey: key) == nil, let value = old.object(forKey: key) { new.set(value, forKey: key) }
            old.removeObject(forKey: key)
        }
    }

    var authorized: Bool { AuthorizationCenter.shared.authorizationStatus == .approved }

    var selection: FamilyActivitySelection {
        get { BlockStore.selection }
        set { BlockStore.selection = newValue }
    }

    var hasSelection: Bool {
        let s = selection
        return !s.applicationTokens.isEmpty || !s.categoryTokens.isEmpty || !s.webDomainTokens.isEmpty
    }

    var active: Bool { BlockStore.manualActive }

    /// Vrai pendant un blocage qu'on ne peut pas annuler.
    var locked: Bool { BlockStore.timedLocked || (BlockStore.nightOn && BlockStore.currentNightEnd() != nil) }

    /// minutes = 0 : jusqu'à ce qu'on débloque. Renvoie un code d'erreur le cas échéant.
    func start(minutes: Int) -> String? {
        guard authorized, hasSelection else { return "none" }
        BlockStore.reconcile()
        if minutes > 0 {
            if BlockStore.timedLocked { return "locked" }
            let now = Date(), end = now.addingTimeInterval(Double(minutes) * 60)
            let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
            let schedule = DeviceActivitySchedule(intervalStart: Calendar.current.dateComponents(parts, from: now),
                                                  intervalEnd: Calendar.current.dateComponents(parts, from: end),
                                                  repeats: false)
            center.stopMonitoring([BlockStore.timedActivity])
            // si le réveil automatique échoue, on bloque quand même : la fin sera appliquée à l'ouverture de l'app
            try? center.startMonitoring(BlockStore.timedActivity, during: schedule)
            BlockStore.defaults.set(end.timeIntervalSince1970 * 1000, forKey: "focus.until")
        }
        // on ne dit « bloqué » que si iOS confirme que la protection est bien en place
        guard BlockStore.shield(BlockStore.manual) > 0 else {
            BlockStore.manual.clearAllSettings()
            BlockStore.defaults.removeObject(forKey: "focus.until")
            return "empty"
        }
        BlockStore.defaults.set(true, forKey: "focus.active")
        BlockStore.openPeriod("focus.since")
        return nil
    }

    /// Remet la protection en place (au retour dans l'app, après un redémarrage, après une mise à jour d'iOS…).
    @discardableResult
    func reassert() -> Int {
        BlockStore.reconcile()
        guard authorized else { return 0 }
        var n = 0
        if BlockStore.manualActive {
            n = BlockStore.shield(BlockStore.manual)
            if n == 0 { BlockStore.endManual(at: BlockStore.now) }   // sélection devenue invalide : on ne ment pas
        }
        if BlockStore.nightOn, let end = BlockStore.currentNightEnd() { BlockStore.startNight(until: end); n += BlockStore.shielded(BlockStore.night) }
        return n
    }

    /// Bouton « Réparer » : redemande l'accès si besoin, puis remet la protection. Renvoie « ok:N », « noauth » ou « empty ».
    func repair() async -> String {
        if !authorized { try? await requestAuthorization() }
        guard authorized else { return "noauth" }
        guard hasSelection else { return "empty" }
        let n = reassert()
        return (BlockStore.manualActive || (BlockStore.nightOn && BlockStore.currentNightEnd() != nil)) ? "ok:\(n)" : "idle"
    }

    /// Informations techniques à joindre à un message au support (aucun contenu personnel).
    func diagnostic() -> String {
        let d = BlockStore.defaults, s = selection
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] ?? "?") (\(info?["CFBundleVersion"] ?? "?"))"
        let activities = center.activities.map { $0.rawValue }.joined(separator: ",")
        return """
        Focus Zone \(version) · iOS \(UIDevice.current.systemVersion) · \(Locale.preferredLanguages.first ?? "?")
        Accès Temps d'écran : \(AuthorizationCenter.shared.authorizationStatus.rawValue) (2 = accordé)
        Sélection : \(s.applicationTokens.count) apps, \(s.categoryTokens.count) catégories, \(s.webDomainTokens.count) sites
        Blocage manuel : \(BlockStore.manualActive) · fin : \(BlockStore.until) · protégés : \(BlockStore.shielded(BlockStore.manual))
        Programmé : \(BlockStore.nightOn) \(BlockStore.nightStart)-\(BlockStore.nightEnd) · protégés : \(BlockStore.shielded(BlockStore.night))
        Surveillances : \(activities.isEmpty ? "aucune" : activities)
        Périodes enregistrées : \(d.array(forKey: "focus.log")?.count ?? 0)
        """
    }

    func stop() {
        guard !BlockStore.timedLocked else { return }
        center.stopMonitoring([BlockStore.timedActivity])
        BlockStore.endManual(at: BlockStore.now)
    }

    func setNight(on: Bool, start: Int, end: Int) -> String? {
        if BlockStore.nightOn && BlockStore.currentNightEnd() != nil { return "locked" }
        let d = BlockStore.defaults
        if !on {
            d.set(false, forKey: "night.on")
            center.stopMonitoring([BlockStore.nightActivity])
            BlockStore.endNight()
            return nil
        }
        guard authorized, hasSelection else { return "none" }
        guard (end - start + 1440) % 1440 >= 15 else { return "schedule" }
        let schedule = DeviceActivitySchedule(intervalStart: DateComponents(hour: start / 60, minute: start % 60),
                                              intervalEnd: DateComponents(hour: end / 60, minute: end % 60),
                                              repeats: true)
        center.stopMonitoring([BlockStore.nightActivity])
        do { try center.startMonitoring(BlockStore.nightActivity, during: schedule) } catch { return "schedule" }
        d.set(start, forKey: "night.start")
        d.set(end, forKey: "night.end")
        d.set(true, forKey: "night.on")
        BlockStore.reconcile()
        return nil
    }

    /// Réapplique la sélection actuelle (si un blocage est en cours).
    func apply() { reassert() }

    func requestAuthorization() async throws {
        if authorized { return }
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            // le service d'Apple rate parfois le premier appel : un second essai, sauf si la personne a refusé
            if let e = error as? FamilyControlsError, e != .unavailable, e != .authorizationConflict { throw e }
            // un ancien accès de cette app peut rester accroché : on le rend avant de redemander
            if (error as? FamilyControlsError) == .authorizationConflict {
                await withCheckedContinuation { done in AuthorizationCenter.shared.revokeAuthorization { _ in done.resume() } }
            }
            try await Task.sleep(nanoseconds: 1_000_000_000)
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        }
    }

    /// Cause d'un refus, pour dire quoi faire.
    static func reason(_ error: Error) -> String {
        if let e = error as? FamilyControlsError {
            switch e {
            case .authorizationCanceled: return "canceled"
            case .networkError: return "network"
            case .authenticationMethodUnavailable: return "passcode"
            case .invalidAccountType: return "child"
            case .authorizationConflict: return "conflict"
            case .restricted: return "restricted"
            default: break
            }
        }
        let e = error as NSError
        return "\(e.domain.split(separator: ".").last ?? "?") \(e.code)"
    }

    /// État envoyé à la page.
    func status(error: String? = nil, why: String? = nil) -> [String: Any] {
        reassert()
        if active { BlockStore.openPeriod("focus.since") }
        let d = BlockStore.defaults
        func clock(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }
        var s: [String: Any] = [
            "supported": true, "authorized": authorized, "hasSelection": hasSelection, "active": active,
            "protected": BlockStore.shielded(BlockStore.manual) + BlockStore.shielded(BlockStore.night),
            "authLost": !authorized && (BlockStore.manualActive || BlockStore.nightOn),
            "since": d.double(forKey: "focus.since"), "until": BlockStore.until, "log": BlockStore.log,
            "night": ["on": BlockStore.nightOn, "start": clock(BlockStore.nightStart), "end": clock(BlockStore.nightEnd),
                      "active": BlockStore.nightOn && BlockStore.currentNightEnd() != nil,
                      "since": d.double(forKey: "night.since"), "until": BlockStore.nightUntil]
        ]
        if let e = error { s["error"] = e }
        if let w = why { s["why"] = w }
        return s
    }
}

/// Sélecteur d'applications d'Apple (les applications restent anonymes pour nous : on ne reçoit que des jetons).
struct BlockPickerView: View {
    @State var selection: FamilyActivitySelection
    let onDone: (FamilyActivitySelection) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            FamilyActivityPicker(selection: $selection)
                .navigationTitle("Applications à bloquer")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
                }
        }
        .preferredColorScheme(.dark)
        .onDisappear { onDone(selection) }
    }
}
