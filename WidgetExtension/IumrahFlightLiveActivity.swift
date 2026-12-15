import ActivityKit
import WidgetKit
import SwiftUI

struct IumrahFlightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: IumrahFlightActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                HStack { Text("iumrah").font(.headline); Spacer(); Text(context.attributes.number).font(.caption) }
                HStack { Text(context.attributes.origin).font(.title2.bold()); Spacer(); Image(systemName: "airplane"); Spacer(); Text(context.attributes.destination).font(.title2.bold()) }
                Text(context.isStale ? "Данные требуют обновления" : context.state.status).font(.subheadline)
                if !context.isStale { details(context.state) }
                Text(Date(timeIntervalSince1970: context.state.observed), style: .time).font(.caption2).foregroundStyle(.secondary)
            }.padding().activityBackgroundTint(.black).activitySystemActionForegroundColor(.white).foregroundStyle(.white)
                .widgetURL(URL(string: "iumrah://widget/flight/\(context.attributes.bookingID)"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text(context.attributes.origin).font(.title2.bold()) }
                DynamicIslandExpandedRegion(.trailing) { Text(context.attributes.destination).font(.title2.bold()) }
                DynamicIslandExpandedRegion(.center) { Image(systemName: "airplane") }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 4) { Text(context.isStale ? "Данные требуют обновления" : context.state.status).font(.caption); if !context.isStale { details(context.state) } }
                }
            } compactLeading: { Image(systemName: "airplane") } compactTrailing: {
                if context.isStale { Image(systemName: "clock.badge.exclamationmark") }
                else if let gate = context.state.gate, !["В полёте", "Вылетел", "На подлёте", "Прибыл"].contains(context.state.status) { Text(gate).font(.caption2).lineLimit(1) }
                else if ["В полёте", "Вылетел", "На подлёте"].contains(context.state.status), let eta = context.state.arrival, eta > Date().timeIntervalSince1970 { countdown(eta).font(.caption2) }
                else { Text(context.attributes.destination).font(.caption2) }
            } minimal: { Image(systemName: "airplane") }
                .widgetURL(URL(string: "iumrah://widget/flight/\(context.attributes.bookingID)"))
        }
    }
    private func countdown(_ end: Double) -> some View {
        let finish = Date(timeIntervalSince1970: end)
        let start = min(Date(), finish)
        return Text(timerInterval: start...finish, countsDown: true).monospacedDigit()
    }
    @ViewBuilder private func details(_ state: IumrahFlightActivityAttributes.ContentState) -> some View {
        let inAir = ["В полёте", "Вылетел", "На подлёте"].contains(state.status)
        if state.status == "Прибыл", let baggage = state.baggage { Text("Багажная лента: " + baggage).font(.caption) }
        else if inAir, let arrival = state.arrival, arrival > Date().timeIntervalSince1970 {
            HStack { Text("До прибытия"); countdown(arrival) }.font(.caption)
        } else if !["Отменён", "Прибыл", "Маршрут изменён"].contains(state.status) {
            HStack { if let terminal = state.terminal { Text("Терминал " + terminal) }; if let gate = state.gate { Text("Гейт " + gate) } }.font(.caption)
            if !inAir, let departure = state.departure, departure > Date().timeIntervalSince1970 { HStack { Text("До вылета"); countdown(departure) }.font(.caption) }
        }
    }
}
