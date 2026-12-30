import SwiftUI
import UserNotifications

@main
struct PokerTrackerApp: App {
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ZStack {
                Color(red: 0.024, green: 0.016, blue: 0.020).ignoresSafeArea()
                WebContainer().ignoresSafeArea()
            }
            .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                // les rappels déjà affichés n'ont plus de raison de rester une fois l'app ouverte
                UNUserNotificationCenter.current().removeAllDeliveredNotifications()
            }
        }
    }
}
