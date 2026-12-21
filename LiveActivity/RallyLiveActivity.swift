// How a followed car looks on the Lock Screen and in the Dynamic Island. Tapping opens the car's team
// page in the app.
import ActivityKit
import SwiftUI
import WidgetKit

/// the web app's accent (--accent in stage-times css/app.css)
private let accent = Color(red: 0x2a / 255, green: 0x78 / 255, blue: 0xd6 / 255)

struct RallyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GravelTimesActivityAttributes.self) { context in
            LockScreenView(attrs: context.attributes, state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.75))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(context.attributes.teamURL)
        } dynamicIsland: { context in
            let a = context.attributes
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    CarBadge(number: a.carNumber)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(s.positionShort).font(.title2.weight(.bold)).monospacedDigit()
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(a.crew).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        StageStatus(state: s)
                        Text(s.overallLine(carClass: a.carClass)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Text("#\(a.carNumber)").font(.caption.weight(.bold)).foregroundStyle(accent)
            } compactTrailing: {
                if let start = s.onStage?.startedAt {
                    Text(start, style: .timer).monospacedDigit().frame(maxWidth: 52)
                } else {
                    Text(s.positionShort).font(.caption.weight(.semibold)).monospacedDigit()
                }
            } minimal: {
                Text(s.positionShort).font(.caption2.weight(.bold)).monospacedDigit()
            }
            .widgetURL(a.teamURL)
            .keylineTint(accent)
        }
    }
}

private struct LockScreenView: View {
    let attrs: GravelTimesActivityAttributes
    let state: GravelTimesActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                CarBadge(number: attrs.carNumber)
                VStack(alignment: .leading, spacing: 0) {
                    Text(attrs.crew).font(.headline).lineLimit(1)
                    Text("\(attrs.rallyTitle) · \(attrs.carClass)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(state.positionShort).font(.title.weight(.bold)).monospacedDigit()
            }
            StageStatus(state: state)
            HStack {
                Text(state.overallLine(carClass: attrs.carClass)).font(.subheadline)
                Spacer(minLength: 8)
                if let gap = state.overall?.gapLeader, state.retired == nil { Text(gap).font(.subheadline).monospacedDigit().foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            (Text("Updated ") + Text(state.updatedAt, style: .relative) + Text(" ago"))
                .font(.caption2).foregroundStyle(.secondary)
        }
        .foregroundStyle(.white)
        .padding(14)
    }
}

/// the line that changes most: on stage now (with a running clock), the last stage time, or what's next
private struct StageStatus: View {
    let state: GravelTimesActivityAttributes.ContentState

    var body: some View {
        if let on = state.onStage {
            HStack(spacing: 6) {
                Image(systemName: "flag.checkered").foregroundStyle(accent)
                Text("On SS\(on.num) \(on.name)").lineLimit(1)
                if let mi = on.mi, on.length > 0 { Text("· \(mi, specifier: "%.1f")/\(on.length, specifier: "%.1f") mi").foregroundStyle(.secondary) }
                Spacer(minLength: 4)
                if let start = on.startedAt { Text(start, style: .timer).monospacedDigit().frame(maxWidth: 70, alignment: .trailing) }
            }
            .font(.subheadline.weight(.semibold))
        } else if let line = state.lastStageLine {
            Text(line).font(.subheadline.weight(.semibold)).lineLimit(1)
                .foregroundStyle(state.lastStage?.red == true ? Color.red : Color.primary)
        } else if let next = state.next {
            HStack(spacing: 4) {
                Text("Next: SS\(next.num) \(next.name)").lineLimit(1)
                if let t = next.firstCar { Text("· first car \(t, style: .time)").foregroundStyle(.secondary) }
            }
            .font(.subheadline)
        }
    }
}

private struct CarBadge: View {
    let number: String
    var body: some View {
        Text(number)
            .font(.headline.weight(.heavy)).monospacedDigit()
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6).fill(.white))
            .foregroundStyle(.black)
    }
}

// Xcode canvas previews of the Lock Screen view (also a quick visual check without a device)
private extension GravelTimesActivityAttributes {
    static let preview = GravelTimesActivityAttributes(rallyTitle: "2026 Olympus Rally", rallySlug: "olympus_rally_2026", slot: 1,
                                                       carNumber: "69", driver: "Gabe Jacobsohn", codriver: "Ben Chuong", carClass: "L4WD", pool: "Regional")
}

private extension GravelTimesActivityAttributes.ContentState {
    static let onStage = Self(
        lastStage: .init(num: 7, name: "Nahwatzel Meadows", time: "28:13.0", pos: 13, classPos: 3, red: false),
        overall: .init(pos: 33, classPos: 6, status: "pending", total: "2:07:07.1", gapLeader: nil, through: 8),
        onStage: .init(num: 8, name: "Dayton", length: 11, startedAt: .now.addingTimeInterval(-245), mi: 6),
        next: nil, retired: nil, stagesDone: 7, updatedAt: .now.addingTimeInterval(-40))
    static let finished = Self(
        lastStage: .init(num: 8, name: "Dayton", time: "11:02.4", pos: 4, classPos: 1, red: false),
        overall: .init(pos: 28, classPos: 5, status: "ok", total: "2:18:09.5", gapLeader: "+19:42.1", through: 8),
        onStage: nil, next: .init(num: 9, name: "Brooks Creek", firstCar: .now.addingTimeInterval(3600)),
        retired: nil, stagesDone: 8, updatedAt: .now.addingTimeInterval(-90))
}

#Preview("Lock Screen", as: .content, using: GravelTimesActivityAttributes.preview) {
    RallyLiveActivity()
} contentStates: {
    GravelTimesActivityAttributes.ContentState.onStage
    GravelTimesActivityAttributes.ContentState.finished
}
