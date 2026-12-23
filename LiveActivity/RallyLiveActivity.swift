// How a followed car looks on the Lock Screen and in the Dynamic Island (design F). The views themselves are
// in Shared/RallyActivityViews.swift, so the app's design gallery can render them too. Tapping opens the
// car's team page in the app.
import ActivityKit
import SwiftUI
import WidgetKit

/// the web app's accent (--accent in stage-times css/app.css)
private let accent = Color(red: 0x2a / 255, green: 0x78 / 255, blue: 0xd6 / 255)

struct RallyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GravelTimesActivityAttributes.self) { context in
            ActivityContent(context: context)
                .activityBackgroundTint(Color.black.opacity(0.75))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(context.attributes.teamURL)
        } dynamicIsland: { context in
            let a = context.attributes
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    CarBadge(number: a.carNumber).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(a.crewShort).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if s.phase != .preStart { Positions(attrs: a, state: s, big: 22).padding(.trailing, 4) }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Hero(attrs: a, state: s).padding(.horizontal, 4)
                }
            } compactLeading: {
                ProgressRing(state: s, number: a.carNumber)
            } compactTrailing: {
                CompactTrailing(state: s)
            } minimal: {
                ProgressRing(state: s, number: a.carNumber)
            }
            .widgetURL(a.teamURL)
            .keylineTint(accent)
        }
        // the Apple Watch Smart Stack (and CarPlay) get their own small layout, not one pieced together from
        // the Dynamic Island's compact views
        .supplementalActivityFamilies([.small])
    }
}

/// the Lock Screen view, or the small one where the system asks for it (Apple Watch, CarPlay)
private struct ActivityContent: View {
    let context: ActivityViewContext<GravelTimesActivityAttributes>
    @Environment(\.activityFamily) private var family
    var body: some View {
        switch family {
        case .small: WatchView(attrs: context.attributes, state: context.state)
        default: LockScreenView(attrs: context.attributes, state: context.state, stale: context.isStale)
        }
    }
}

// MARK: - Xcode canvas previews

private extension GravelTimesActivityAttributes {
    static let preview = GravelTimesActivityAttributes(rallyTitle: "2026 Olympus Rally", rallySlug: "olympus_rally_2026", slot: 1,
                                                       carNumber: "69", driver: "Gabe Jacobsohn", codriver: "Ben Chuong", carClass: "L4WD", pool: "Regional")
}

private extension GravelTimesActivityAttributes.ContentState {
    static let onStage = Self(
        lastStage: .init(num: 7, name: "Nahwatzel Meadows", time: "28:13.0", pos: 13, classPos: 3, red: false, gap: "+41.2"),
        overall: .init(pos: 33, classPos: 6, status: "pending", total: "2:07:07.1", gapLeader: nil, through: 8),
        onStage: .init(num: 8, name: "Dayton", length: 11, startedAt: .now.addingTimeInterval(-340), mi: 6,
                       expectedEnd: .now.addingTimeInterval(280), mph: 64, splitMiles: [4.1, 7.9], split: .init(n: 1, pos: 4, gap: "+6.8")),
        next: nil, retired: nil, stagesDone: 7, stageCount: 14, updatedAt: .now.addingTimeInterval(-40))
    static let between = Self(
        lastStage: .init(num: 8, name: "Dayton", time: "11:02.4", pos: 4, classPos: 1, red: false, gap: "+9.1"),
        overall: .init(pos: 28, classPos: 5, status: "ok", total: "2:18:09.5", gapLeader: "+19:42.1", through: 8,
                       delta: 5, classDelta: 1,
                       ahead: .init(pos: 27, classPos: 4, gap: "3.4s"), behind: .init(pos: 29, classPos: 7, gap: "12.0s"),
                       classAhead: .init(pos: 25, classPos: 4, gap: "1.8s"), classBehind: .init(pos: 31, classPos: 6, gap: "26.4s")),
        onStage: nil, next: .init(num: 9, name: "Brooks Creek", length: 8.2, firstCar: .now.addingTimeInterval(3120)),
        retired: nil, stagesDone: 8, stageCount: 14, updatedAt: .now.addingTimeInterval(-90))
}

#Preview("Lock Screen", as: .content, using: GravelTimesActivityAttributes.preview) {
    RallyLiveActivity()
} contentStates: {
    GravelTimesActivityAttributes.ContentState.onStage
    GravelTimesActivityAttributes.ContentState.between
}
