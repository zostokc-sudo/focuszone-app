import Foundation
import DeviceActivity

/// Réveillée par iOS au début et à la fin d'un blocage, même application fermée.
final class FocusMonitor: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        if activity == BlockStore.timedActivity, BlockStore.manualActive { BlockStore.shield(BlockStore.manual) }
        guard activity == BlockStore.nightActivity, BlockStore.nightOn else { return }
        // quelques secondes d'avance sont possibles : on calcule la fin un peu plus tard
        let end = BlockStore.currentNightEnd(Date().addingTimeInterval(90))
        if let end { BlockStore.startNight(until: end) }
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        if activity == BlockStore.nightActivity {
            BlockStore.endNight()
        } else if activity == BlockStore.timedActivity, BlockStore.until > 0, BlockStore.now >= BlockStore.until - 60_000 {
            BlockStore.endManual(at: BlockStore.until)
        }
    }
}
