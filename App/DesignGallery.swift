// Debug-only design gallery for the Live Activity: the same car in each phase of a rally, drawn by several
// candidate designs as a Lock Screen card, the compact Dynamic Island and the expanded one. Open with
// graveltimes://gallery (optionally ?v=A|B|C). Each variant is also saved as a PNG in the app's
// Documents/gallery/ folder, for comparing outside the simulator:
//   open "$(xcrun simctl get_app_container booted com.graveltimes.app data)/Documents/gallery"
// The mock state is a superset of ContentState: fields a design may want that the Worker doesn't send yet
// (position change, gaps to the cars around, splits, stage count). Picking a design decides which get added.
#if DEBUG
import SwiftUI

// MARK: - mock data

struct MockState {
    enum Phase: String, CaseIterable { case preStart = "Before the start", onStage = "On a stage", between = "Between stages", retired = "Retired", finished = "Finished" }
    struct Last { var num: Int; var name: String; var time: String; var pos: Int; var classPos: Int; var gapFastest: String? }
    struct On { var num: Int; var name: String; var length: Double; var elapsed: TimeInterval; var mi: Double?; var splitMiles: [Double]; var split: (n: Int, pos: Int, gap: String)? }
    struct Next { var num: Int; var name: String; var length: Double; var startsIn: TimeInterval }

    var phase: Phase
    var pos: Int?
    var classPos: Int?
    /// positions gained (+) or lost (−) on the latest stage
    var delta: Int?
    var classDelta: Int?
    var gapLeader: String?
    var gapAhead: String?
    var gapBehind: String?
    /// gaps to the cars either side in the class (P4 / P6 L4WD)
    var classGapAhead: String?
    var classGapBehind: String?
    var total: String?
    var stagesDone: Int
    var stageCount = 14
    var last: Last?
    var on: On?
    var next: Next?
    var retired: (stage: Int, reason: String)?
    var updatedAgo: TimeInterval = 40

    static let car = (number: "69", crew: "Gabe Jacobsohn / Ben Chuong", cls: "L4WD", rally: "2026 Olympus Rally")

    static let all: [MockState] = [
        MockState(phase: .preStart, stagesDone: 0,
                  next: Next(num: 1, name: "Brooks Creek", length: 8.2, startsIn: 25 * 60), updatedAgo: 120),
        MockState(phase: .onStage, pos: 33, classPos: 6, gapLeader: "+21:08.4", gapAhead: "2.1", gapBehind: "5.0", stagesDone: 7,
                  last: Last(num: 7, name: "Nahwatzel Meadows", time: "28:13.0", pos: 13, classPos: 3, gapFastest: "+41.2"),
                  on: On(num: 8, name: "Dayton", length: 11.0, elapsed: 5 * 60 + 40, mi: 6.0, splitMiles: [4.1, 7.9], split: (1, 4, "+6.8"))),
        MockState(phase: .between, pos: 28, classPos: 5, delta: 5, classDelta: 1, gapLeader: "+19:42.1", gapAhead: "3.4", gapBehind: "12.0", classGapAhead: "1.8", classGapBehind: "26.4",
                  total: "2:18:09.5", stagesDone: 8,
                  last: Last(num: 8, name: "Dayton", time: "11:02.4", pos: 4, classPos: 1, gapFastest: "+9.1"),
                  next: Next(num: 9, name: "Brooks Creek", length: 8.2, startsIn: 52 * 60), updatedAgo: 90),
        MockState(phase: .retired, pos: 41, classPos: 9, stagesDone: 5,
                  last: Last(num: 5, name: "Vance Creek", time: "9:48.2", pos: 22, classPos: 4, gapFastest: nil),
                  retired: (6, "Mechanical"), updatedAgo: 600),
        MockState(phase: .finished, pos: 12, classPos: 2, delta: 1, classDelta: 0, gapLeader: "+14:02.0", total: "2:31:07.4", stagesDone: 14,
                  last: Last(num: 14, name: "Wildcat 2", time: "18:40.9", pos: 9, classPos: 2, gapFastest: "+24.5"), updatedAgo: 300),
    ]
}

// MARK: - real states captured from a replay

/// one phase of a real car, as activity.js produced it during a replay (stage-times: a capture script writes
/// [{label, capturedAt, snapshot}] to the app's Documents/gallery-states.json). Dates are moved forward by
/// (now − capturedAt), so stage clocks and "as of" times read as they did at that moment.
struct CapturedState: Identifiable, Decodable {
    let label: String
    let capturedAt: Date
    let snapshot: ActivitySnapshot
    var id: String { label }

    var attrs: GravelTimesActivityAttributes {
        let r = snapshot.rally, c = snapshot.car
        return GravelTimesActivityAttributes(rallyTitle: r?.title ?? "", rallySlug: r?.slug ?? "", slot: 1, carNumber: c?.number ?? "",
                                             driver: c?.driver ?? "", codriver: c?.codriver ?? "", carClass: c?.carClass ?? "", pool: c?.pool ?? "")
    }
    var state: GravelTimesActivityAttributes.ContentState? {
        guard var s = snapshot.state else { return nil }
        let shift = Date.now.timeIntervalSince(capturedAt)
        let move = { (d: Date?) in d.map { $0.addingTimeInterval(shift) } }
        s.updatedAt = s.updatedAt.addingTimeInterval(shift)
        if var on = s.onStage { on.startedAt = move(on.startedAt); on.expectedEnd = move(on.expectedEnd); s.onStage = on }
        if var n = s.next { n.firstCar = move(n.firstCar); s.next = n }
        return s
    }

    static let all: [CapturedState] = {
        guard let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("gallery-states.json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? ActivitySnapshot.decoder.decode([CapturedState].self, from: data)) ?? []
    }()
}

struct CapturedRow: View {
    let c: CapturedState
    /// "lock" / "island": only that part (screenshots to share), else everything
    var only: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: only == nil ? 10 : 6) {
            Text(c.label).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
            if let cs = c.state {
                let a = c.attrs
                if only == "watch" {
                    // roughly an Apple Watch Smart Stack card (the size varies a little by watch)
                    WatchView(attrs: a, state: cs)
                        .frame(width: 184, height: 82, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 20).fill(Color(white: 0.13)))
                        .environment(\.colorScheme, .dark)
                } else if only != "island" { LockFrame(showHeight: only == nil) { LockScreenView(attrs: a, state: cs, stale: false) } }
                if only != "lock" && only != "watch" { CompactIsland { ProgressRing(state: cs, number: a.carNumber) } trailing: { CompactTrailing(state: cs) } }
                if only != "lock" && only != "watch" { ExpandedIsland {
                    HStack {
                        CarBadge(number: a.carNumber)
                        Spacer(minLength: 4)
                        Text(a.crewShort).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 4)
                        if cs.phase != .preStart { Positions(attrs: a, state: cs, big: 22) }
                    }
                    Hero(attrs: a, state: cs)
                } }
            }
        }
    }
}

// MARK: - the mock as a real ContentState (for the production views)

extension MockState {
    static let attributes = GravelTimesActivityAttributes(rallyTitle: car.rally, rallySlug: "olympus_rally_2026", slot: 1, carNumber: car.number,
                                                          driver: "Gabe Jacobsohn", codriver: "Ben Chuong", carClass: car.cls, pool: "Regional")

    var contentState: GravelTimesActivityAttributes.ContentState {
        typealias CS = GravelTimesActivityAttributes.ContentState
        let now = Date.now
        let secs = { (g: String?) in g.map { "\($0)s" } }
        var overall: CS.Overall?
        if let pos {
            overall = CS.Overall(pos: pos, classPos: classPos, status: phase == .retired ? "out" : phase == .onStage ? "pending" : "ok",
                                 total: total, gapLeader: gapLeader, through: stagesDone,
                                 gapClassLeader: phase == .finished ? "3:12.6" : nil, delta: delta, classDelta: classDelta,
                                 ahead: secs(gapAhead).map { .init(pos: pos - 1, classPos: 0, gap: $0) },
                                 behind: secs(gapBehind).map { .init(pos: pos + 1, classPos: 0, gap: $0) },
                                 classAhead: secs(classGapAhead).map { .init(pos: 0, classPos: (classPos ?? 1) - 1, gap: $0) },
                                 classBehind: secs(classGapBehind).map { .init(pos: 0, classPos: (classPos ?? 0) + 1, gap: $0) })
        }
        let onStage = on.map { o -> CS.OnStage in
            let start = now.addingTimeInterval(-o.elapsed)
            return CS.OnStage(num: o.num, name: o.name, length: o.length, startedAt: start, mi: o.mi,
                              expectedEnd: start.addingTimeInterval(o.length / 62 * 3600),
                              mph: o.mi.map { $0 / (o.elapsed / 3600) }, splitMiles: o.splitMiles,
                              split: o.split.map { .init(n: $0.n, pos: $0.pos, gap: $0.gap) })
        }
        return CS(lastStage: last.map { .init(num: $0.num, name: $0.name, time: $0.time, pos: $0.pos, classPos: $0.classPos, red: false, gap: $0.gapFastest) },
                  overall: overall, onStage: onStage,
                  next: next.map { .init(num: $0.num, name: $0.name, length: $0.length, firstCar: now.addingTimeInterval($0.startsIn)) },
                  retired: retired.map { .init(stage: $0.stage, reason: $0.reason) },
                  stagesDone: stagesDone, stageCount: stageCount, finished: phase == .finished,
                  updatedAt: now.addingTimeInterval(-updatedAgo))
    }
}

// MARK: - pieces shared by the variants

private let accent = Color(red: 0x2a / 255, green: 0x78 / 255, blue: 0xd6 / 255)
private let up = Color(red: 0.35, green: 0.85, blue: 0.45)
private let down = Color(red: 1.0, green: 0.42, blue: 0.4)

private struct Badge: View {
    var number = MockState.car.number
    var body: some View {
        Text(number).font(.headline.weight(.heavy)).monospacedDigit()
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6).fill(.white)).foregroundStyle(.black)
    }
}

private struct Delta: View {
    let n: Int?
    var font: Font = .caption.weight(.bold)
    var body: some View {
        if let n, n != 0 {
            Text(n > 0 ? "▲\(n)" : "▼\(-n)").font(font).monospacedDigit().foregroundStyle(n > 0 ? up : down)
        }
    }
}

private func mmss(_ t: TimeInterval) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }
private func ago(_ t: TimeInterval) -> String { t < 60 ? "just now" : "\(Int(t / 60)) min ago" }
private func ord(_ n: Int) -> String { ordinal(n) }

/// stage progress: the stage as a line, split points as ticks, the car where the tracker last put it
private struct StageBar: View {
    let on: MockState.On
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let x = { (mi: Double) in w * min(max(mi / max(on.length, 0.1), 0), 1) }
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18)).frame(height: 6)
                if let mi = on.mi { Capsule().fill(accent).frame(width: x(mi), height: 6) }
                ForEach(on.splitMiles, id: \.self) { s in
                    Rectangle().fill(.white.opacity(0.7)).frame(width: 2, height: 12).offset(x: x(s) - 1)
                }
                if let mi = on.mi {
                    Circle().fill(.white).frame(width: 14, height: 14).overlay(Circle().stroke(accent, lineWidth: 3)).offset(x: x(mi) - 7)
                }
            }
            .frame(height: 14)
        }
        .frame(height: 14)
    }
}

/// the rally as one segment per stage
private struct RallyBar: View {
    let done: Int, count: Int
    var retiredAt: Int? = nil
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...count, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(i <= done ? accent : (retiredAt == i ? down : .white.opacity(0.18)))
                    .frame(height: 4)
            }
        }
    }
}

// MARK: - variant A: today's design (copied from RallyLiveActivity.swift, fed the mock state)

private struct LockA: View {
    let s: MockState
    var position: String { s.phase == .retired ? "OUT" : s.pos.map { "P\($0)" } ?? "–" }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Badge()
                VStack(alignment: .leading, spacing: 0) {
                    Text(MockState.car.crew).font(.headline).lineLimit(1)
                    Text("\(MockState.car.rally) · \(MockState.car.cls)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(position).font(.title.weight(.bold)).monospacedDigit()
            }
            Group {
                if let on = s.on {
                    HStack(spacing: 6) {
                        Image(systemName: "flag.checkered").foregroundStyle(accent)
                        Text("On SS\(on.num) \(on.name)").lineLimit(1)
                        if let mi = on.mi { Text("· \(mi, specifier: "%.1f")/\(on.length, specifier: "%.1f") mi").foregroundStyle(.secondary) }
                        Spacer(minLength: 4)
                        Text(mmss(on.elapsed)).monospacedDigit()
                    }
                } else if let l = s.last {
                    Text("SS\(l.num) \(l.name) \(l.time) · \(ord(l.pos))").lineLimit(1)
                } else if let n = s.next {
                    Text("Next: SS\(n.num) \(n.name) · first car in \(Int(n.startsIn / 60)) min").fontWeight(.regular)
                }
            }
            .font(.subheadline.weight(.semibold))
            HStack {
                Text(lineA).font(.subheadline)
                Spacer(minLength: 8)
                if let g = s.gapLeader, s.phase != .retired { Text(g).font(.subheadline).monospacedDigit().foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            Text("Updated \(ago(s.updatedAgo))").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(14)
    }
    var lineA: String {
        switch s.phase {
        case .retired: return "Retired on SS\(s.retired!.stage): \(s.retired!.reason)"
        case .preStart: return "No times yet"
        default:
            var t = "P\(s.pos!) overall · P\(s.classPos!) \(MockState.car.cls)"
            if s.phase == .onStage { t += " · awaiting SS\(s.on!.num)" }
            return t
        }
    }
}

private struct IslandA {
    let s: MockState
    var compact: some View {
        CompactIsland {
            Text("#\(MockState.car.number)").font(.caption.weight(.bold)).foregroundStyle(accent)
        } trailing: {
            Text(s.on.map { mmss($0.elapsed) } ?? (s.phase == .retired ? "OUT" : s.pos.map { "P\($0)" } ?? "–"))
                .font(.caption.weight(.semibold)).monospacedDigit()
        }
    }
    var expanded: some View {
        ExpandedIsland {
            HStack(alignment: .top) {
                Badge()
                Spacer()
                Text(MockState.car.crew).font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer()
                Text(s.phase == .retired ? "OUT" : s.pos.map { "P\($0)" } ?? "–").font(.title2.weight(.bold)).monospacedDigit()
            }
            VStack(alignment: .leading, spacing: 2) {
                if let on = s.on { Text("On SS\(on.num) \(on.name) · \(mmss(on.elapsed))").font(.subheadline.weight(.semibold)) }
                else if let l = s.last { Text("SS\(l.num) \(l.name) \(l.time) · \(ord(l.pos))").font(.subheadline.weight(.semibold)) }
                else if let n = s.next { Text("Next: SS\(n.num) \(n.name)").font(.subheadline) }
                Text(LockA(s: s).lineA).font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - variant B: standings first (position, change, the cars either side)

private struct LockB: View {
    let s: MockState
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 10) {
                Badge()
                VStack(alignment: .leading, spacing: 0) {
                    Text(MockState.car.crew).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(MockState.car.rally).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Delta(n: s.delta)
                        Text(bigPos).font(.system(size: 34, weight: .heavy)).monospacedDigit()
                    }
                    if let c = s.classPos, s.phase != .retired {
                        HStack(spacing: 3) {
                            Delta(n: s.classDelta, font: .caption2.weight(.bold))
                            Text("P\(c) \(MockState.car.cls)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            middle
            RallyBar(done: s.stagesDone, count: s.stageCount, retiredAt: s.retired?.stage)
            HStack {
                Text(progressText).font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text(ago(s.updatedAgo)).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(14)
    }
    var bigPos: String { s.phase == .retired ? "OUT" : s.pos.map { "P\($0)" } ?? "–" }
    var progressText: String {
        if s.phase == .retired { return "Retired on SS\(s.retired!.stage) · \(s.retired!.reason)" }
        return "\(s.stagesDone) of \(s.stageCount) stages" + (s.gapLeader.map { " · \($0) to leader" } ?? "")
    }
    @ViewBuilder var middle: some View {
        switch s.phase {
        case .onStage, .between:
            HStack(spacing: 0) {
                gapCell(label: "P\(s.pos! - 1) ahead", value: s.gapAhead.map { "\($0)s" } ?? "–", color: down)
                Divider().frame(height: 26).overlay(.white.opacity(0.3))
                stageCell
                Divider().frame(height: 26).overlay(.white.opacity(0.3))
                gapCell(label: "P\(s.pos! + 1) behind", value: s.gapBehind.map { "\($0)s" } ?? "–", color: up)
            }
        case .preStart:
            if let n = s.next {
                HStack { Text("SS\(n.num) \(n.name) · \(n.length, specifier: "%.1f") mi"); Spacer(); Text("starts in \(Int(n.startsIn / 60)) min").foregroundStyle(.secondary) }
                    .font(.subheadline.weight(.semibold))
            }
        case .retired, .finished:
            if let l = s.last {
                Text(s.phase == .finished ? "Final · \(s.total ?? "")" : "Last time: SS\(l.num) \(l.time) · \(ord(l.pos))")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
            }
        }
    }
    func gapCell(label: String, value: String, color: Color) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(color)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
    var stageCell: some View {
        VStack(spacing: 1) {
            if let on = s.on {
                Text(mmss(on.elapsed)).font(.subheadline.weight(.bold)).monospacedDigit()
                Text("on SS\(on.num)").font(.caption2).foregroundStyle(.secondary)
            } else if let l = s.last {
                Text(l.time).font(.subheadline.weight(.bold)).monospacedDigit()
                Text("SS\(l.num) · \(ord(l.pos))").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct IslandB {
    let s: MockState
    var compact: some View {
        CompactIsland {
            HStack(spacing: 3) {
                Text(LockB(s: s).bigPos).font(.caption.weight(.heavy)).monospacedDigit()
                Delta(n: s.delta, font: .caption2.weight(.bold))
            }
        } trailing: {
            if let on = s.on { Text(mmss(on.elapsed)).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(accent) }
            else if let g = s.gapAhead { Text("−\(g)").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(down) }
            else { Text("#\(MockState.car.number)").font(.caption.weight(.bold)).foregroundStyle(accent) }
        }
    }
    var expanded: some View {
        ExpandedIsland {
            HStack {
                Badge()
                Text(MockState.car.crew).font(.caption.weight(.semibold)).lineLimit(1)
                Spacer()
                Delta(n: s.delta)
                Text(LockB(s: s).bigPos).font(.title2.weight(.heavy)).monospacedDigit()
            }
            LockB(s: s).middle
            RallyBar(done: s.stagesDone, count: s.stageCount, retiredAt: s.retired?.stage)
        }
    }
}

// MARK: - variant C: the stage first (where the car is, how fast, what's next)

private struct LockC: View {
    let s: MockState
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Badge()
                Text(MockState.car.crew).font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 6)
                if s.phase != .preStart {
                    HStack(spacing: 4) {
                        Delta(n: s.delta)
                        Text(s.phase == .retired ? "OUT" : "P\(s.pos!)").font(.title3.weight(.heavy)).monospacedDigit()
                    }
                }
            }
            hero
            HStack {
                Text(footer).lineLimit(1)
                Spacer(minLength: 6)
                Text(ago(s.updatedAgo))
            }
            .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(14)
    }
    var footer: String {
        switch s.phase {
        case .preStart: return MockState.car.rally
        case .retired: return "Was P\(s.pos!) after SS\(s.stagesDone)"
        default: return "P\(s.classPos!) \(MockState.car.cls) · \(s.stagesDone)/\(s.stageCount) stages" + (s.gapLeader.map { " · \($0)" } ?? "")
        }
    }
    @ViewBuilder var hero: some View {
        switch s.phase {
        case .onStage:
            let on = s.on!
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("SS\(on.num) \(on.name)").font(.headline).lineLimit(1)
                    Spacer()
                    Text(mmss(on.elapsed)).font(.system(size: 28, weight: .bold)).monospacedDigit().foregroundStyle(accent)
                }
                StageBar(on: on)
                HStack {
                    if let mi = on.mi { Text("\(mi, specifier: "%.1f") of \(on.length, specifier: "%.1f") mi · \(mi / (on.elapsed / 3600), specifier: "%.0f") mph") }
                    Spacer()
                    if let sp = on.split { Text("Split \(sp.n): \(ord(sp.pos)) \(sp.gap)").fontWeight(.semibold) }
                }
                .font(.caption).monospacedDigit()
            }
        case .between:
            let l = s.last!, n = s.next!
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("SS\(l.num) \(l.name)").font(.caption).foregroundStyle(.secondary)
                        Text(l.time).font(.system(size: 26, weight: .bold)).monospacedDigit()
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(ord(l.pos)) on stage").font(.subheadline.weight(.semibold))
                        Text("\(l.gapFastest ?? "") · \(ord(l.classPos)) \(MockState.car.cls)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                Text("Next: SS\(n.num) \(n.name) · \(n.length, specifier: "%.1f") mi · in \(mmss(n.startsIn))").font(.caption.weight(.semibold)).monospacedDigit()
            }
        case .preStart:
            let n = s.next!
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("First stage").font(.caption).foregroundStyle(.secondary)
                    Text("SS\(n.num) \(n.name) · \(n.length, specifier: "%.1f") mi").font(.headline)
                }
                Spacer()
                Text(mmss(n.startsIn)).font(.system(size: 28, weight: .bold)).monospacedDigit().foregroundStyle(accent)
            }
        case .retired:
            VStack(alignment: .leading, spacing: 2) {
                Text("Retired on SS\(s.retired!.stage)").font(.headline).foregroundStyle(down)
                Text(s.retired!.reason).font(.subheadline)
            }
        case .finished:
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Finished").font(.caption).foregroundStyle(.secondary)
                    Text("P\(s.pos!) · P\(s.classPos!) \(MockState.car.cls)").font(.title3.weight(.bold))
                }
                Spacer()
                Text(s.total ?? "").font(.title3.weight(.semibold)).monospacedDigit()
            }
        }
    }
}

private struct IslandC {
    let s: MockState
    var compact: some View {
        CompactIsland { compact_leading } trailing: {
            Group {
                switch s.phase {
                case .onStage: Text(mmss(s.on!.elapsed)).foregroundStyle(accent)
                case .preStart: Text(mmss(s.next!.startsIn))
                case .retired: Text("OUT").foregroundStyle(down)
                default: Text("P\(s.pos!)")
                }
            }
            .font(.caption.weight(.semibold)).monospacedDigit()
        }
    }
    /// the car number inside a ring: stage progress on a stage, rally progress otherwise
    var compact_leading: some View {
            ZStack {
                Circle().stroke(.white.opacity(0.2), lineWidth: 3)
                Circle().trim(from: 0, to: progress).stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                Text(MockState.car.number).font(.system(size: 9, weight: .heavy))
            }
            .frame(width: 24, height: 24)
    }
    /// on a stage: how far along it; otherwise: how far through the rally
    var progress: Double {
        if let on = s.on, let mi = on.mi { return mi / on.length }
        return Double(s.stagesDone) / Double(s.stageCount)
    }
    var expanded: some View {
        ExpandedIsland { LockC(s: s).hero }
    }
}

// MARK: - variant D: hybrid -- C's stage-first main element, B's position (with change) and neighbour gaps

private let crewShort = "Jacobsohn / Chuong" // last names: the full crew doesn't fit beside a big position

private struct HeaderD: View {
    let s: MockState
    var big: CGFloat = 30
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Badge()
            // no rally name: one tracked car, the rally is known (it's in the footer before the start). On a stage
            // and between stages the line under the crew takes the footer's job (the big position sets the
            // header's height anyway), so those cards fit the Lock Screen's 160 pt
            VStack(alignment: .leading, spacing: 0) {
                Text(crewShort).font(.subheadline.weight(.semibold)).lineLimit(1)
                if s.phase == .onStage || s.phase == .between {
                    Text("\(s.stagesDone) of \(s.stageCount) stages · \(ago(s.updatedAgo))").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            if s.phase != .preStart {
                // class position is the big one (the class name beside it, so it isn't read as overall);
                // overall is the small line under it
                VStack(alignment: .trailing, spacing: -2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        if s.phase == .retired {
                            Text("OUT").font(.system(size: big, weight: .heavy)).foregroundStyle(down)
                        } else {
                            Delta(n: s.classDelta)
                            Text(MockState.car.cls).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                            Text("P\(s.classPos!)").font(.system(size: big, weight: .heavy)).monospacedDigit()
                        }
                    }
                    if s.phase != .retired, let p = s.pos {
                        HStack(spacing: 3) {
                            Delta(n: s.delta, font: .caption2.weight(.bold))
                            Text("P\(p) overall").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

/// how the between-stages card shows gaps: D = overall neighbours only; E = class gaps with the overall ones
/// under them in the same cells; F = a small table, class row first
enum GapStyle { case overall, cells, table }

private struct HeroD: View {
    let s: MockState
    var gaps: GapStyle = .overall
    var body: some View {
        switch s.phase {
        case .between where gaps == .cells:
            let l = s.last!, n = s.next!
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 0) {
                    gap2(s.classGapAhead, "to P\(s.classPos! - 1) \(MockState.car.cls)", s.gapAhead, "to P\(s.pos! - 1)", down)
                    Divider().frame(height: 40).overlay(.white.opacity(0.3))
                    VStack(spacing: 1) {
                        Text(l.time).font(.title3.weight(.bold)).monospacedDigit()
                        Text("SS\(l.num) · \(ord(l.classPos)) \(MockState.car.cls)").font(.caption2).foregroundStyle(.secondary)
                        Text("\(ord(l.pos)) overall · \(l.gapFastest ?? "")").font(.caption2).foregroundStyle(.white.opacity(0.5)).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                    Divider().frame(height: 40).overlay(.white.opacity(0.3))
                    gap2(s.classGapBehind, "over P\(s.classPos! + 1) \(MockState.car.cls)", s.gapBehind, "over P\(s.pos! + 1)", up)
                }
                Text("Next: SS\(n.num) \(n.name) · \(n.length, specifier: "%.1f") mi · in \(mmss(n.startsIn))")
                    .font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1)
            }
        case .between where gaps == .table:
            let l = s.last!
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text("SS\(l.num) \(l.name)").font(.subheadline.weight(.semibold))
                    Text(l.time).font(.subheadline.weight(.bold)).monospacedDigit()
                    Spacer(minLength: 4)
                    Text("\(ord(l.classPos)) \(MockState.car.cls) · \(ord(l.pos)) overall").font(.caption).foregroundStyle(.secondary)
                }
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 2) {
                    GridRow {
                        Text(MockState.car.cls).font(.caption.weight(.bold))
                        cellT("P\(s.classPos! - 1)", s.classGapAhead, down, bold: true)
                        cellT("P\(s.classPos! + 1)", s.classGapBehind, up, bold: true)
                    }
                    GridRow {
                        Text("Overall").font(.caption).foregroundStyle(.secondary)
                        cellT("P\(s.pos! - 1)", s.gapAhead, down.opacity(0.75), bold: false)
                        cellT("P\(s.pos! + 1)", s.gapBehind, up.opacity(0.75), bold: false)
                    }
                }
            }
        case .between:
            // B's row: the car ahead, this stage's time, the car behind
            let l = s.last!, n = s.next!
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 0) {
                    gap(s.gapAhead.map { "\($0)s" } ?? "–", "to P\(s.pos! - 1)", down)
                    Divider().frame(height: 28).overlay(.white.opacity(0.3))
                    VStack(spacing: 1) {
                        Text(l.time).font(.title3.weight(.bold)).monospacedDigit()
                        Text("SS\(l.num) · \(ord(l.pos)) · \(l.gapFastest ?? "")").font(.caption2).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                    Divider().frame(height: 28).overlay(.white.opacity(0.3))
                    gap(s.gapBehind.map { "\($0)s" } ?? "–", "over P\(s.pos! + 1)", up)
                }
                Text("Next: SS\(n.num) \(n.name) · \(n.length, specifier: "%.1f") mi · in \(mmss(n.startsIn))")
                    .font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1)
            }
        case .finished:
            // the header already has the positions: say something new
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Finished · final time").font(.caption).foregroundStyle(.secondary)
                    Text(s.total ?? "").font(.system(size: 26, weight: .bold)).monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(s.gapLeader ?? "").font(.subheadline.weight(.semibold)).monospacedDigit()
                    Text("to the winner").font(.caption).foregroundStyle(.secondary)
                }
            }
        default:
            LockC(s: s).hero
        }
    }
    /// class gap (bold) over the overall gap (small)
    func gap2(_ cv: String?, _ cl: String, _ ov: String?, _ ol: String, _ c: Color) -> some View {
        VStack(spacing: 1) {
            Text(cv.map { "\($0)s" } ?? "–").font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(c)
            Text(cl).font(.caption2).foregroundStyle(.secondary)
            Text("\(ov.map { "\($0)s" } ?? "–") \(ol)").font(.caption2).foregroundStyle(.white.opacity(0.5)).monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }
    /// table cell: "P4  1.8s"
    func cellT(_ pos: String, _ v: String?, _ c: Color, bold: Bool) -> some View {
        HStack(spacing: 6) {
            Text(pos).font(.caption).foregroundStyle(.secondary)
            Text(v.map { "\($0)s" } ?? "–").font(bold ? .subheadline.weight(.bold) : .caption.weight(.semibold)).monospacedDigit().foregroundStyle(c)
        }
    }
    func gap(_ v: String, _ label: String, _ c: Color) -> some View {
        VStack(spacing: 1) {
            Text(v).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(c)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct LockD: View {
    let s: MockState
    var gaps: GapStyle = .overall
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HeaderD(s: s, big: 28)
            HeroD(s: s, gaps: gaps)
            if s.phase == .between && gaps == .table {
                Text(footer).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1)
            } else if s.phase != .onStage && s.phase != .between {
                HStack {
                    Text(footer).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(ago(s.updatedAgo))
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
    }
    var footer: String {
        switch s.phase {
        case .preStart: return "\(MockState.car.rally) · \(MockState.car.cls) · \(s.stageCount) stages"
        case .retired: return "Was P\(s.classPos!) \(MockState.car.cls), P\(s.pos!) overall after SS\(s.stagesDone)"
        case .finished: return "\(s.stagesDone) of \(s.stageCount) stages"
        case .between where gaps == .table:
            let n = s.next!
            return "Next: SS\(n.num) \(n.name) · \(String(format: "%.1f", n.length)) mi · in \(mmss(n.startsIn))"
        default: return "\(s.stagesDone) of \(s.stageCount) stages" + (s.gapLeader.map { " · \($0) to leader" } ?? "")
        }
    }
}

private struct IslandD {
    let s: MockState
    var gaps: GapStyle = .overall
    var compact: some View {
        CompactIsland {
            IslandC(s: s).compact_leading
        } trailing: {
            Group {
                switch s.phase {
                case .onStage: Text(mmss(s.on!.elapsed)).foregroundStyle(accent)
                case .preStart: Text(mmss(s.next!.startsIn))
                case .retired: Text("OUT").foregroundStyle(down)
                default: // class position, as in the header
                    HStack(spacing: 2) { Text("P\(s.classPos!)"); Delta(n: s.classDelta, font: .system(size: 9, weight: .bold)) }
                }
            }
            .font(.caption.weight(.semibold)).monospacedDigit()
        }
    }
    var expanded: some View {
        ExpandedIsland {
            HeaderD(s: s, big: 24)
            HeroD(s: s, gaps: gaps)
        }
    }
}

// MARK: - frames that imitate where iOS draws these

private struct LockFrame<Content: View>: View {
    var showHeight = true
    @ViewBuilder var content: Content
    var body: some View {
        content
            .foregroundStyle(.white)
            .frame(width: 370, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22).fill(Color.black.opacity(0.75)))
            .overlay(alignment: .bottomTrailing) {
                // iOS limits the Lock Screen card to 160 pt: label each card's height, red when over
                if showHeight { GeometryReader { g in
                    Text("\(Int(g.size.height.rounded())) pt").font(.system(size: 9, weight: .bold)).monospacedDigit()
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(Capsule().fill(g.size.height > 160 ? Color.red : Color.white.opacity(0.25)))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .offset(y: 14)
                } }
            }
            .environment(\.colorScheme, .dark)
    }
}

private struct CompactIsland<L: View, T: View>: View {
    @ViewBuilder var leading: L
    @ViewBuilder var trailing: T
    var body: some View {
        HStack(spacing: 0) {
            leading.frame(width: 62, alignment: .leading)
            Spacer().frame(width: 124) // the camera
            trailing.frame(width: 62, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: 37)
        .background(Capsule().fill(.black))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

private struct ExpandedIsland<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 18)
            .frame(width: 370, alignment: .leading)
            .frame(minHeight: 84, maxHeight: 160)
            .background(RoundedRectangle(cornerRadius: 44).fill(.black))
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
    }
}

// MARK: - the gallery

enum GalleryVariant: String, CaseIterable, Identifiable {
    case A, B, C, D, E, F, live, file
    var id: String { rawValue }
    var title: String {
        switch self {
        case .A: return "A · Today"
        case .B: return "B · Standings first"
        case .C: return "C · Stage first"
        case .D: return "D · Hybrid (C + B)"
        case .E: return "E · D + class & overall gaps (cells)"
        case .F: return "F · D + class & overall gaps (table)"
        case .live: return "Live · the real views (F)"
        case .file: return "Captured · real car (F)"
        }
    }
}

/// one phase in one variant: Lock Screen, compact island, expanded island
struct GalleryRow: View {
    let v: GalleryVariant
    let s: MockState
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(s.phase.rawValue).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
            switch v {
            case .A: LockFrame { LockA(s: s) }; IslandA(s: s).compact; IslandA(s: s).expanded
            case .B: LockFrame { LockB(s: s) }; IslandB(s: s).compact; IslandB(s: s).expanded
            case .C: LockFrame { LockC(s: s) }; IslandC(s: s).compact; IslandC(s: s).expanded
            case .D: LockFrame { LockD(s: s) }; IslandD(s: s).compact; IslandD(s: s).expanded
            case .E: LockFrame { LockD(s: s, gaps: .cells) }; IslandD(s: s, gaps: .cells).compact; IslandD(s: s, gaps: .cells).expanded
            case .F: LockFrame { LockD(s: s, gaps: .table) }; IslandD(s: s, gaps: .table).compact; IslandD(s: s, gaps: .table).expanded
            case .file:
                EmptyView() // drawn by CapturedRow
            case .live:
                // the production views (Shared/RallyActivityViews.swift), fed this phase as a real ContentState
                let a = MockState.attributes, cs = s.contentState
                LockFrame { LockScreenView(attrs: a, state: cs, stale: false) }
                CompactIsland { ProgressRing(state: cs, number: a.carNumber) } trailing: { CompactTrailing(state: cs) }
                ExpandedIsland {
                    HStack {
                        CarBadge(number: a.carNumber)
                        Spacer(minLength: 4)
                        Text(a.crewShort).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 4)
                        if cs.phase != .preStart { Positions(attrs: a, state: cs, big: 22) }
                    }
                    Hero(attrs: a, state: cs)
                }
            }
        }
    }
}

private let wallpaper = LinearGradient(colors: [Color(red: 0.16, green: 0.22, blue: 0.32), Color(red: 0.32, green: 0.24, blue: 0.2)],
                                       startPoint: .top, endPoint: .bottom)

/// every phase of one variant side by side (for the PNG export)
struct GallerySheet: View {
    let v: GalleryVariant
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(v == .file ? (CapturedState.all.first.map { "#\($0.attrs.carNumber) \($0.attrs.crew) · \($0.attrs.rallyTitle)" } ?? v.title) : v.title)
                .font(.title2.weight(.bold)).foregroundStyle(.white)
            HStack(alignment: .top, spacing: 24) {
                if v == .file {
                    ForEach(CapturedState.all) { CapturedRow(c: $0) }
                } else {
                    ForEach(MockState.all, id: \.phase) { GalleryRow(v: v, s: $0) }
                }
            }
        }
        .padding(24)
        .background(wallpaper)
    }
}

struct DesignGallery: View {
    @State var variant: GalleryVariant
    /// "lock" / "island" (captured states only): just those, without the picker, to fit one screenshot
    var only: String? = nil
    @State private var saved: String?

    var body: some View {
        VStack(spacing: 0) {
            if only == nil {
                Picker("Design", selection: $variant) {
                    ForEach(GalleryVariant.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: only == nil ? 28 : 14) {
                    if variant == .file {
                        if CapturedState.all.isEmpty { Text("No Documents/gallery-states.json").foregroundStyle(.white) }
                        ForEach(CapturedState.all) { CapturedRow(c: $0, only: only) }
                    } else {
                        ForEach(MockState.all, id: \.phase) { GalleryRow(v: variant, s: $0) }
                    }
                    if let saved, only == nil { Text(saved).font(.caption2).foregroundStyle(.white.opacity(0.6)) }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical)
            }
        }
        .background(wallpaper.ignoresSafeArea())
        .task { exportAll() }
    }

    @MainActor private func exportAll() {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let dir = docs.appendingPathComponent("gallery")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for v in GalleryVariant.allCases {
            let r = ImageRenderer(content: GallerySheet(v: v))
            r.scale = 2
            if let img = r.uiImage, let png = img.pngData() { try? png.write(to: dir.appendingPathComponent("variant-\(v.rawValue).png")) }
        }
        saved = "PNGs saved to \(dir.path)"
    }
}
#endif
