import Foundation
import DeviceActivity
import FamilyControls
import ManagedSettings

/// État du blocage, partagé entre l'app et l'extension qui agit même app fermée.
enum BlockStore {
    static let group = "group.com.jetaime.pokertracker"
    static let defaults = UserDefaults(suiteName: group) ?? .standard
    static let manual = ManagedSettingsStore(named: ManagedSettingsStore.Name("focus"))
    static let night = ManagedSettingsStore(named: ManagedSettingsStore.Name("night"))
    static let timedActivity = DeviceActivityName("focus.timed")
    static let nightActivity = DeviceActivityName("focus.night")

    static var now: Double { Date().timeIntervalSince1970 * 1000 }

    static var selection: FamilyActivitySelection {
        get {
            guard let data = defaults.data(forKey: "focus.selection"),
                  let sel = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else { return FamilyActivitySelection() }
            return sel
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "focus.selection") }
    }

    /// Applique la sélection et renvoie ce qui est réellement protégé (relu dans le magasin d'iOS).
    @discardableResult
    static func shield(_ store: ManagedSettingsStore) -> Int {
        let s = selection
        store.shield.applications = s.applicationTokens.isEmpty ? nil : s.applicationTokens
        store.shield.applicationCategories = s.categoryTokens.isEmpty ? nil : .specific(s.categoryTokens)
        store.shield.webDomains = s.webDomainTokens.isEmpty ? nil : s.webDomainTokens
        return shielded(store)
    }

    /// Nombre d'applications, catégories et sites actuellement protégés par ce magasin.
    static func shielded(_ store: ManagedSettingsStore) -> Int {
        var n = store.shield.applications?.count ?? 0
        n += store.shield.webDomains?.count ?? 0
        if case .specific(let c, except: _)? = store.shield.applicationCategories { n += c.count }
        return n
    }

    // Périodes bloquées (millisecondes), pour le temps du jour.
    static var log: [[Double]] { defaults.array(forKey: "focus.log") as? [[Double]] ?? [] }

    static func openPeriod(_ key: String) {
        if defaults.double(forKey: key) == 0 { defaults.set(now, forKey: key) }
    }

    static func closePeriod(_ key: String, at end: Double) {
        let since = defaults.double(forKey: key)
        guard since > 0 else { return }
        let limit = now - 400 * 86_400_000
        let stop = max(since, min(end, now))
        defaults.set(log.filter { $0.count == 2 && $0[1] > limit } + [[since, stop]], forKey: "focus.log")
        defaults.removeObject(forKey: key)
    }

    // Blocage à la demande (avec ou sans durée)
    static var manualActive: Bool { defaults.bool(forKey: "focus.active") }
    static var until: Double { defaults.double(forKey: "focus.until") }
    static var timedLocked: Bool { manualActive && until > now }

    static func endManual(at end: Double) {
        manual.clearAllSettings()
        defaults.set(false, forKey: "focus.active")
        defaults.removeObject(forKey: "focus.until")
        closePeriod("focus.since", at: end)
    }

    // Blocage programmé chaque jour (minutes depuis minuit)
    static var nightOn: Bool { defaults.bool(forKey: "night.on") }
    static var nightStart: Int { defaults.object(forKey: "night.start") as? Int ?? 22 * 60 }
    static var nightEnd: Int { defaults.object(forKey: "night.end") as? Int ?? 7 * 60 }
    static var nightUntil: Double { defaults.double(forKey: "night.until") }

    /// Fin de la plage en cours, ou nil si on est en dehors.
    static func currentNightEnd(_ date: Date = Date()) -> Date? {
        let calendar = Calendar.current
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let start = nightStart, end = nightEnd
        let inside = start < end ? (m >= start && m < end) : (m >= start || m < end)
        guard inside else { return nil }
        let today = calendar.date(bySettingHour: end / 60, minute: end % 60, second: 0, of: date)!
        return today > date ? today : calendar.date(byAdding: .day, value: 1, to: today)!
    }

    static func startNight(until end: Date) {
        shield(night)
        openPeriod("night.since")
        defaults.set(end.timeIntervalSince1970 * 1000, forKey: "night.until")
    }

    static func endNight() {
        night.clearAllSettings()
        closePeriod("night.since", at: nightUntil > 0 ? nightUntil : now)
        defaults.removeObject(forKey: "night.until")
    }

    /// Remet l'état d'accord avec l'heure (au cas où iOS n'aurait pas réveillé l'extension).
    static func reconcile() {
        if manualActive && until > 0 && now >= until { endManual(at: until) }
        if nightOn, let end = currentNightEnd() { startNight(until: end) } else { endNight() }
    }
}
