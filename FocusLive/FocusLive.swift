import ActivityKit
import SwiftUI
import WidgetKit

@main
struct FocusLiveBundle: WidgetBundle {
    var body: some Widget { FocusLiveWidget() }
}

private let red = Color(red: 0.88, green: 0.16, blue: 0.23)

struct FocusLiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusAttributes.self) { ctx in
            VStack(spacing: 10) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ctx.state.title.uppercased()).font(.caption2).tracking(2).foregroundColor(red)
                    Text(timerInterval: ctx.attributes.start...Date.distantFuture, countsDown: false)
                        .font(.system(size: 34, weight: .light).monospacedDigit()).foregroundColor(.white)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    if ctx.state.waiting {
                        Text(ctx.state.waitingLabel).font(.subheadline.bold()).foregroundColor(red)
                    } else if let n = ctx.state.next {
                        Text(ctx.state.nextLabel).font(.caption2).foregroundColor(.gray)
                        Text(timerInterval: Date()...max(n, Date().addingTimeInterval(1)), countsDown: true)
                            .font(.title3.monospacedDigit()).foregroundColor(.white).multilineTextAlignment(.trailing)
                    }
                }
            }
            if ctx.state.rate, #available(iOS 17.0, *) {
                HStack(spacing: 4) {
                    ForEach(1...10, id: \.self) { n in
                        Button(intent: RateFocusIntent(score: n)) {
                            Text("\(n)").font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 30)
                                .background(red.opacity(0.18 + 0.082 * Double(n))).cornerRadius(7).foregroundColor(.white)
                        }.buttonStyle(.plain)
                    }
                }
            }
            }
            .padding(16)
            .activityBackgroundTint(Color(red: 0.05, green: 0.03, blue: 0.04))
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(timerInterval: ctx.attributes.start...Date.distantFuture, countsDown: false)
                        .font(.title3.monospacedDigit()).frame(width: 90)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if ctx.state.waiting { Text(ctx.state.waitingLabel).font(.caption.bold()).foregroundColor(red) }
                    else if let n = ctx.state.next {
                        Text(timerInterval: Date()...max(n, Date().addingTimeInterval(1)), countsDown: true).font(.title3.monospacedDigit()).frame(width: 80)
                    }
                }
            } compactLeading: {
                Text(timerInterval: ctx.attributes.start...Date.distantFuture, countsDown: false).font(.caption.monospacedDigit()).frame(width: 52)
            } compactTrailing: {
                Image(systemName: ctx.state.waiting ? "exclamationmark.circle.fill" : "scope").foregroundColor(red)
            } minimal: {
                Image(systemName: "scope").foregroundColor(red)
            }
        }
    }
}
