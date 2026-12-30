import DeviceActivity
import FamilyControls
import ManagedSettings
import SwiftUI

// Temps passé par application (Temps d'écran). Apple n'autorise le calcul et l'affichage
// qu'à l'intérieur de cette extension : aucune donnée n'en sort.

extension DeviceActivityReport.Context {
    static let day = Self("focus.day")
    static let week = Self("focus.week")
    static let month = Self("focus.month")
}

@main
struct FocusReportExtension: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        UsageScene(context: .day, days: 1) { UsageView(summary: $0) }
        UsageScene(context: .week, days: 7) { UsageView(summary: $0) }
        UsageScene(context: .month, days: 30) { UsageView(summary: $0) }
    }
}

struct AppRow: Identifiable {
    let id: String
    let name: String
    let token: ApplicationToken?
    let average: TimeInterval
    let previous: TimeInterval?
}

struct DayRow: Identifiable {
    let id: Date
    let total: TimeInterval
    let previous: TimeInterval?
}

struct UsageSummary {
    var days = 1
    var average: TimeInterval = 0
    var previous: TimeInterval?
    var apps: [AppRow] = []
    var table: [DayRow] = []
}

struct UsageScene: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context
    let days: Int
    let content: (UsageSummary) -> UsageView

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> UsageSummary {
        let calendar = Calendar.current
        var totals: [Date: TimeInterval] = [:]
        var perApp: [String: [Date: TimeInterval]] = [:]
        var info: [String: (String, ApplicationToken?)] = [:]

        for await device in data {
            for await segment in device.activitySegments {
                let day = calendar.startOfDay(for: segment.dateInterval.start)
                totals[day, default: 0] += 0
                for await category in segment.categories {
                    for await app in category.applications {
                        let seconds = app.totalActivityDuration
                        guard seconds > 0 else { continue }
                        let name = app.application.localizedDisplayName ?? app.application.bundleIdentifier ?? "App"
                        let key = app.application.bundleIdentifier ?? name
                        totals[day, default: 0] += seconds
                        perApp[key, default: [:]][day, default: 0] += seconds
                        info[key] = (name, app.application.token)
                    }
                }
            }
        }

        let today = calendar.startOfDay(for: Date())
        func date(_ back: Int) -> Date { calendar.date(byAdding: .day, value: -back, to: today)! }
        let current = (0..<days).map(date).filter { totals[$0] != nil }
        let before = (days..<(2 * days)).map(date).filter { (totals[$0] ?? 0) > 0 }
        func average(_ values: [Date: TimeInterval], _ list: [Date]) -> TimeInterval {
            list.isEmpty ? 0 : list.reduce(0) { $0 + (values[$1] ?? 0) } / Double(list.count)
        }

        var summary = UsageSummary()
        summary.days = days
        summary.average = average(totals, current)
        summary.previous = before.isEmpty ? nil : average(totals, before)
        summary.apps = perApp.compactMap { key, values -> AppRow? in
            let now = average(values, current)
            guard now >= 60, let meta = info[key] else { return nil }
            return AppRow(id: key, name: meta.0, token: meta.1, average: now,
                          previous: before.isEmpty ? nil : average(values, before))
        }
        .sorted { $0.average > $1.average }
        .prefix(8).map { $0 }
        summary.table = (0..<max(days, 7)).map(date).compactMap { day in
            guard let total = totals[day] else { return nil }
            let prior = totals[calendar.date(byAdding: .day, value: -1, to: day)!]
            return DayRow(id: day, total: total, previous: prior)
        }
        return summary
    }
}

private func tr(_ values: [String]) -> String {
    let code = String((Locale.preferredLanguages.first ?? "en").prefix(2))
    let index = ["en", "fr", "zh", "ru", "es", "pt"].firstIndex(of: code) ?? 0
    return values[index]
}

struct UsageView: View {
    let summary: UsageSummary

    private let good = Color(red: 0.24, green: 0.80, blue: 0.50)
    private let bad = Color(red: 1.0, green: 0.36, blue: 0.42)
    private let card = Color.white.opacity(0.07)

    private func duration(_ seconds: TimeInterval) -> String {
        let m = Int(seconds / 60)
        return m < 60 ? "\(m) min" : "\(m / 60) h \(String(format: "%02d", m % 60))"
    }

    private var versus: String {
        switch summary.days {
        case 1: return tr(["vs yesterday", "vs hier", "较昨天", "ко вчера", "vs ayer", "vs ontem"])
        case 7: return tr(["vs previous week", "vs semaine d'avant", "较上周", "к прошлой неделе", "vs semana anterior", "vs semana anterior"])
        default: return tr(["vs previous month", "vs mois d'avant", "较上月", "к прошлому месяцу", "vs mes anterior", "vs mês anterior"])
        }
    }

    /// Moins de temps d'écran = progrès (vert).
    private func change(_ now: TimeInterval, _ before: TimeInterval?) -> (String, Color)? {
        guard let before, before >= 60 else { return nil }
        let p = Int(((now - before) / before * 100).rounded())
        return (p > 0 ? "▲ \(p) %" : "▼ \(-p) %", p > 0 ? bad : good)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if !summary.apps.isEmpty { ranking }
                if summary.days > 1 && !summary.table.isEmpty { table }
            }
            .padding(16)
        }
        .background(Color(red: 0.024, green: 0.016, blue: 0.020))
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text(duration(summary.average))
                .font(.system(size: 46, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            if summary.days > 1 {
                Text(tr(["average per day", "en moyenne par jour", "日均", "в среднем за день", "de media al día", "em média por dia"]))
                    .font(.footnote).foregroundStyle(.white.opacity(0.6))
            }
            if let c = change(summary.average, summary.previous) {
                Text("\(c.0)  \(versus)").font(.headline).foregroundStyle(c.1)
            } else {
                Text(tr(["Not enough history yet", "Pas encore assez d'historique", "历史数据不足", "Пока мало истории", "Aún no hay suficiente historial", "Ainda sem histórico suficiente"]))
                    .font(.footnote).foregroundStyle(.white.opacity(0.5))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .background(card, in: RoundedRectangle(cornerRadius: 18))
    }

    private var ranking: some View {
        let top = max(summary.apps.first?.average ?? 1, 1)
        return VStack(alignment: .leading, spacing: 14) {
            Text(tr(["RANKING", "CLASSEMENT", "排行", "РЕЙТИНГ", "CLASIFICACIÓN", "CLASSIFICAÇÃO"]))
                .font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.6))
            ForEach(Array(summary.apps.enumerated()), id: \.element.id) { index, app in
                HStack(spacing: 10) {
                    Text("\(index + 1)").font(.headline).foregroundStyle(.white.opacity(0.5)).frame(width: 24)
                    if let token = app.token {
                        Label(token).labelStyle(.iconOnly).frame(width: 30, height: 30)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            if let token = app.token {
                                Label(token).labelStyle(.titleOnly).font(.subheadline).foregroundStyle(.white)
                            } else {
                                Text(app.name).font(.subheadline).foregroundStyle(.white)
                            }
                            Spacer()
                            Text(duration(app.average)).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        }
                        GeometryReader { geo in
                            Capsule().fill(bad).frame(width: max(6, geo.size.width * CGFloat(app.average / top)))
                        }
                        .frame(height: 7)
                        if let c = change(app.average, app.previous) {
                            Text(c.0).font(.caption2).foregroundStyle(c.1)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(card, in: RoundedRectangle(cornerRadius: 18))
    }

    private var table: some View {
        VStack(spacing: 0) {
            ForEach(summary.table) { row in
                HStack {
                    Text(row.id.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                        .font(.subheadline).foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Text(duration(row.total)).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    let c = change(row.total, row.previous)
                    Text(c?.0 ?? "–").font(.caption.weight(.semibold)).foregroundStyle(c?.1 ?? .white.opacity(0.4))
                        .frame(width: 72, alignment: .trailing)
                }
                .padding(.vertical, 9)
                Divider().overlay(Color.white.opacity(0.1))
            }
        }
        .padding(.horizontal, 14)
        .background(card, in: RoundedRectangle(cornerRadius: 18))
    }
}
