import DeviceActivity
import FamilyControls
import SwiftUI

extension DeviceActivityReport.Context {
    static let day = Self("focus.day")
    static let week = Self("focus.week")
    static let month = Self("focus.month")
}

/// Écran « temps passé par application ». Le contenu est dessiné par l'extension FocusReport.
struct UsageSheet: View {
    let language: String
    let selection: FamilyActivitySelection
    @Environment(\.dismiss) private var dismiss
    @State private var days = 1
    @State private var onlyChosen = false

    private func tr(_ values: [String]) -> String {
        values[["en", "fr", "zh", "ru", "es", "pt"].firstIndex(of: language) ?? 0]
    }

    private var context: DeviceActivityReport.Context {
        days == 1 ? .day : days == 7 ? .week : .month
    }

    private var hasChosen: Bool {
        !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty
    }

    private var filter: DeviceActivityFilter {
        let calendar = Calendar.current
        let now = Date()
        // période affichée + période précédente (et au moins 8 jours pour le tableau)
        let start = calendar.date(byAdding: .day, value: -(max(days * 2, 8) - 1), to: calendar.startOfDay(for: now))!
        let segment = DeviceActivityFilter.SegmentInterval.daily(during: DateInterval(start: start, end: now))
        if onlyChosen && hasChosen {
            return DeviceActivityFilter(segment: segment, users: .all, devices: .init([.iPhone]),
                                        applications: selection.applicationTokens,
                                        categories: selection.categoryTokens)
        }
        return DeviceActivityFilter(segment: segment, users: .all, devices: .init([.iPhone]))
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 10) {
                Picker("", selection: $days) {
                    Text(tr(["Today", "Aujourd'hui", "今天", "Сегодня", "Hoy", "Hoje"])).tag(1)
                    Text(tr(["Week", "Semaine", "周", "Неделя", "Semana", "Semana"])).tag(7)
                    Text(tr(["Month", "Mois", "月", "Месяц", "Mes", "Mês"])).tag(30)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                if hasChosen {
                    Toggle(tr(["Only the apps I block", "Seulement les apps que je bloque", "仅我屏蔽的应用", "Только блокируемые", "Solo las apps que bloqueo", "Só os apps que bloqueio"]), isOn: $onlyChosen)
                        .font(.subheadline)
                        .padding(.horizontal, 16)
                }
                DeviceActivityReport(context, filter: filter)
                    .id("\(days)-\(onlyChosen)")
            }
            .navigationTitle(tr(["Screen time", "Temps d'écran", "屏幕时间", "Экранное время", "Tiempo de uso", "Tempo de tela"]))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}
