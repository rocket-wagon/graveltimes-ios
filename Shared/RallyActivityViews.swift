// The Live Activity's views (design F from App/DesignGallery.swift), shared by the widget extension, which
// draws them on the Lock Screen and in the Dynamic Island (LiveActivity/RallyLiveActivity.swift), and the
// app, whose debug design gallery renders these exact views with mock states (the headless simulator can't
// screenshot a real Lock Screen). Class position first, then one main element per phase of the rally.
//
// Everything that ticks (stage clock, countdown, progress bar) uses the system's timer views, so it moves
// on the phone with no pushes. iOS cuts the Lock Screen view at 160 pt: the gallery labels card heights.
import SwiftUI

/// the web app's accent (--accent in stage-times css/app.css)
private let accent = Color(red: 0x2a / 255, green: 0x78 / 255, blue: 0xd6 / 255)
private let gained = Color(red: 0.35, green: 0.85, blue: 0.45)
private let lost = Color(red: 1.0, green: 0.42, blue: 0.4)

typealias State = GravelTimesActivityAttributes.ContentState

// MARK: - phase

enum RallyPhase { case preStart, onStage, between, retired, finished }

extension GravelTimesActivityAttributes.ContentState {
    var phase: RallyPhase {
        if retired != nil || overall?.status == "out" { return .retired }
        if onStage != nil { return .onStage }
        if finished == true { return .finished }
        if lastStage == nil { return .preStart }
        return .between
    }
}

extension GravelTimesActivityAttributes {
    /// "Jacobsohn / Chuong": the full crew doesn't fit beside the big position
    var crewShort: String {
        let last = { (n: String) in n.split(separator: " ").last.map(String.init) ?? n }
        return codriver.isEmpty ? driver : "\(last(driver)) / \(last(codriver))"
    }
}

// MARK: - Lock Screen

struct LockScreenView: View {
    let attrs: GravelTimesActivityAttributes
    let state: State
    let stale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Header(attrs: attrs, state: state, stale: stale)
            Hero(attrs: attrs, state: state)
            Footer(attrs: attrs, state: state, stale: stale)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14).padding(.vertical, 11)
    }
}

private struct Header: View {
    let attrs: GravelTimesActivityAttributes
    let state: State
    let stale: Bool
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            CarBadge(number: attrs.carNumber)
            VStack(alignment: .leading, spacing: 0) {
                Text(attrs.crewShort).font(.subheadline.weight(.semibold)).lineLimit(1)
                // on a stage and between stages this line does the footer's job, so those cards fit in 160 pt
                if state.phase == .onStage || state.phase == .between {
                    // on a stage the positions are its standing after its own last stage: say so here
                    let pending = state.overall?.status == "pending"
                    Updated(prefix: pending ? "Standing after SS\(state.overall!.through) · "
                                            : state.stageCount.map { "\(state.stagesDone) of \($0) stages · " } ?? "", state: state, stale: stale)
                }
            }
            Spacer(minLength: 6)
            if state.phase != .preStart { Positions(attrs: attrs, state: state, big: 28) }
        }
    }
}

/// class position big (the class name beside it, so it isn't read as overall), overall small under it
struct Positions: View {
    let attrs: GravelTimesActivityAttributes
    let state: State
    let big: CGFloat
    var body: some View {
        VStack(alignment: .trailing, spacing: -2) {
            if state.phase == .retired {
                Text("OUT").font(.system(size: big, weight: .heavy)).foregroundStyle(lost)
            } else if let o = state.overall {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Delta(n: o.classDelta)
                    if let c = o.classPos {
                        Text(attrs.carClass).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        Text("P\(c)").font(.system(size: big, weight: .heavy)).monospacedDigit()
                    } else {
                        Text("P\(o.pos)").font(.system(size: big, weight: .heavy)).monospacedDigit()
                    }
                }
                if o.classPos != nil {
                    HStack(spacing: 3) {
                        Delta(n: o.delta, font: .caption2.weight(.bold))
                        Text("P\(o.pos) overall").font(.caption.weight(.semibold)).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        }
    }
}

/// the main element: one per phase
struct Hero: View {
    let attrs: GravelTimesActivityAttributes
    let state: State

    var body: some View {
        switch state.phase {
        case .preStart: preStart
        case .onStage: onStage
        case .between: between
        case .retired: retired
        case .finished: finished
        }
    }

    @ViewBuilder var preStart: some View {
        if let n = state.next {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(n.num == 1 ? "First stage" : "Next stage").font(.caption).foregroundStyle(.secondary)
                    Text("SS\(n.num) \(n.name)\(n.length.map { String(format: " · %.1f mi", $0) } ?? "")").font(.headline).lineLimit(1)
                }
                Spacer(minLength: 6)
                Countdown(to: n.firstCar, size: 28)
            }
        } else {
            Text("No times yet").font(.headline)
        }
    }

    @ViewBuilder var onStage: some View {
        if let on = state.onStage {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("SS\(on.num) \(on.name)").font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 6)
                    if let start = on.startedAt {
                        Text(start, style: .timer).font(.system(size: 28, weight: .bold)).monospacedDigit()
                            .foregroundStyle(accent).multilineTextAlignment(.trailing).frame(maxWidth: 120, alignment: .trailing)
                    }
                }
                StageBar(on: on)
                HStack {
                    Text(trackerLine(on)).lineLimit(1)
                    Spacer(minLength: 4)
                    if let sp = on.split {
                        Text("Split \(sp.n): \(ordinal(sp.pos))\(sp.gap.map { " \($0)" } ?? "")").fontWeight(.semibold)
                    }
                }
                .font(.caption).monospacedDigit()
            }
        }
    }

    func trackerLine(_ on: State.OnStage) -> String {
        var parts: [String] = []
        if let mi = on.mi { parts.append(String(format: "%.1f of %.1f mi", mi, on.length)) } else { parts.append(String(format: "%.1f mi", on.length)) }
        if let mph = on.mph { parts.append("\(Int(mph.rounded())) mph") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder var between: some View {
        if let l = state.lastStage {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    // the stage name gives way first: the time and the ranks matter more
                    Text("SS\(l.num) \(l.name)").font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(l.time).font(.subheadline.weight(.bold)).monospacedDigit()
                        .foregroundStyle(l.red ? lost : .white).layoutPriority(2)
                    Spacer(minLength: 4)
                    Text(l.red ? "DNF on stage" : rankLine(l)).font(.caption).foregroundStyle(l.red ? lost : .secondary).lineLimit(1).layoutPriority(1)
                }
                // the gap table (class row first), and on the right the gap to the class leader
                if let o = state.overall {
                    HStack(alignment: .center, spacing: 8) {
                    Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 2) {
                        GridRow {
                            // a long class name shrinks rather than pushing the gaps onto two lines
                            Text(attrs.carClass).font(.caption.weight(.bold)).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: 58, alignment: .leading)
                            GapCell(n: o.classAhead, classPos: true, color: lost, bold: true)
                            GapCell(n: o.classBehind, classPos: true, color: gained, bold: true)
                        }
                        GridRow {
                            Text("Overall").font(.caption).foregroundStyle(.secondary)
                            GapCell(n: o.ahead, classPos: false, color: lost.opacity(0.75), bold: false)
                            GapCell(n: o.behind, classPos: false, color: gained.opacity(0.75), bold: false)
                        }
                    }
                    Spacer(minLength: 0)
                    ClassLeaderGap(o: o, carClass: attrs.carClass)
                    }
                }
            }
        }
    }

    func rankLine(_ l: State.StageResult) -> String {
        [l.classPos.map { "\(ordinal($0)) \(attrs.carClass)" }, l.pos.map { "\(ordinal($0)) overall" }].compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder var retired: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(state.retired.map { "Retired on SS\($0.stage)" } ?? "Out of the rally").font(.headline).foregroundStyle(lost)
            if let r = state.retired, !r.reason.isEmpty { Text(r.reason).font(.subheadline).lineLimit(1) }
        }
    }

    @ViewBuilder var finished: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Finished · final time").font(.caption).foregroundStyle(.secondary)
                Text(state.overall?.total ?? "").font(.system(size: 26, weight: .bold)).monospacedDigit()
            }
            Spacer(minLength: 6)
            if let o = state.overall {
                VStack(alignment: .trailing, spacing: 0) {
                    if o.classPos == 1 {
                        Text("Class win").font(.subheadline.weight(.semibold)).foregroundStyle(gained)
                    } else if let g = o.gapClassLeader {
                        Text("+\(g)").font(.subheadline.weight(.semibold)).monospacedDigit()
                        Text("to \(attrs.carClass) winner").font(.caption).foregroundStyle(.secondary)
                    }
                    if let g = o.gapLeader { Text("\(g) overall").font(.caption).foregroundStyle(.secondary).monospacedDigit() }
                }
            }
        }
    }
}

/// between stages, beside the gap table: "+1:29.0 / to P1 O2WD", or "Leading / O2WD" for the class leader.
/// Two lines, the table's height, so the card doesn't grow
private struct ClassLeaderGap: View {
    let o: State.Overall
    let carClass: String
    var body: some View {
        if o.classPos == 1 || o.gapClassLeader != nil {
            // the full "to P1 O2WD" when it fits, else just "to P1" (a long class name in a big field)
            ViewThatFits(in: .horizontal) {
                lines(label: o.classPos == 1 ? carClass : "to P1 \(carClass)")
                lines(label: o.classPos == 1 ? "" : "to P1")
            }
        }
    }
    func lines(label: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            if o.classPos == 1 {
                Text("Leading").font(.subheadline.weight(.bold)).foregroundStyle(gained)
            } else if let g = o.gapClassLeader {
                Text("+\(g)").font(.subheadline.weight(.bold)).monospacedDigit()
            }
            if !label.isEmpty { Text(label).font(.caption).foregroundStyle(.secondary) }
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// "P4  1.8s" in the gap table ("–" when there's no car there, or it hasn't done the same stages)
private struct GapCell: View {
    let n: State.Neighbour?
    let classPos: Bool
    let color: Color
    let bold: Bool
    var body: some View {
        HStack(spacing: 4) {
            if let n {
                Text("P\(classPos ? n.classPos : n.pos)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                Text(n.gap).font(bold ? .subheadline.weight(.bold) : .caption.weight(.semibold)).monospacedDigit().foregroundStyle(color)
            } else {
                Text("–").font(.caption).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .fixedSize() // never wrap a gap onto two lines
    }
}

private struct Footer: View {
    let attrs: GravelTimesActivityAttributes
    let state: State
    let stale: Bool
    var body: some View {
        switch state.phase {
        case .onStage:
            EmptyView() // the header carries stages + updated
        case .between:
            if let n = state.next {
                HStack(spacing: 0) {
                    Text("Next: SS\(n.num) \(n.name)\(n.length.map { String(format: " · %.1f mi", $0) } ?? "")")
                    if let t = n.firstCar, t > .now { Text(" · in "); Text(timerInterval: Date.now...t, countsDown: true).monospacedDigit() }
                }
                .font(.caption.weight(.semibold)).lineLimit(1)
            }
        case .preStart:
            Updated(prefix: "\(attrs.rallyTitle) · \(attrs.carClass)\(state.stageCount.map { " · \($0) stages" } ?? "") · ", state: state, stale: stale)
        case .retired:
            Updated(prefix: state.overall.map { o in "Was " + (o.classPos.map { "P\($0) \(attrs.carClass), " } ?? "") + "P\(o.pos) overall · " } ?? "", state: state, stale: stale)
        case .finished:
            Updated(prefix: state.stageCount.map { "\($0) of \($0) stages · " } ?? "", state: state, stale: stale)
        }
    }
}

/// "8 of 14 stages · as of 11:12" (the source's last change), or "· not updating" once the activity is
/// stale. A clock time, not "1 min, 30 sec ago": the live relative style is wordy and gets cut off
private struct Updated: View {
    let prefix: String
    let state: State
    let stale: Bool
    var body: some View {
        Group {
            if stale {
                Text(prefix + "not updating").foregroundStyle(.orange)
            } else {
                Text(prefix + "as of ") + Text(state.updatedAt, style: .time)
            }
        }
        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
    }
}

/// a countdown that turns into "starting" once the time has passed
private struct Countdown: View {
    let to: Date?
    let size: CGFloat
    var body: some View {
        if let t = to, t > .now {
            Text(timerInterval: Date.now...t, countsDown: true)
                .font(.system(size: size, weight: .bold)).monospacedDigit().foregroundStyle(accent)
                .multilineTextAlignment(.trailing).frame(maxWidth: 120, alignment: .trailing)
        } else if to != nil {
            Text("Starting").font(.headline).foregroundStyle(accent)
        }
    }
}

/// the stage as a bar with its split points; it fills on its own from the start to the expected finish
/// (the car's pace so far), else it shows the tracker's last mileage
private struct StageBar: View {
    let on: State.OnStage
    var body: some View {
        ZStack(alignment: .leading) {
            if let start = on.startedAt, let end = on.expectedEnd, end > start {
                ProgressView(timerInterval: start...end, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .progressViewStyle(.linear).tint(accent)
            } else {
                ProgressView(value: min(max((on.mi ?? 0) / max(on.length, 0.1), 0), 1)).progressViewStyle(.linear).tint(accent)
            }
            GeometryReader { g in
                ForEach(on.splitMiles ?? [], id: \.self) { mi in
                    Rectangle().fill(.white.opacity(0.7)).frame(width: 2, height: 10)
                        .offset(x: g.size.width * min(max(mi / max(on.length, 0.1), 0), 1) - 1, y: g.size.height / 2 - 5)
                }
            }
        }
        .frame(height: 10)
    }
}

// MARK: - Dynamic Island

/// the car number inside a ring: the stage (tracker's last mileage) while on a stage, the rally otherwise.
/// Not a timer-driven circular ProgressView: outside a widget that draws as a spinner, and the ring is small
/// enough that moving only with pushes is fine
struct ProgressRing: View {
    let state: State
    let number: String
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.2), lineWidth: 3)
            Circle().trim(from: 0, to: progress).stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
            Text(number).font(.system(size: number.count > 2 ? 7 : 9, weight: .heavy)).foregroundStyle(.white)
        }
        .frame(width: 24, height: 24)
    }
    var progress: Double {
        if let on = state.onStage, let mi = on.mi, on.length > 0 { return min(max(mi / on.length, 0), 1) }
        guard let n = state.stageCount, n > 0 else { return 0 }
        return min(Double(state.stagesDone) / Double(n), 1)
    }
}

struct CompactTrailing: View {
    let state: State
    var body: some View {
        Group {
            switch state.phase {
            case .onStage:
                if let start = state.onStage?.startedAt {
                    Text(start, style: .timer).foregroundStyle(accent).frame(maxWidth: 56)
                }
            case .preStart:
                if let t = state.next?.firstCar, t > .now { Text(timerInterval: Date.now...t, countsDown: true).frame(maxWidth: 56) } else { Text("–") }
            case .retired:
                Text("OUT").foregroundStyle(lost)
            default:
                HStack(spacing: 2) {
                    Text("P\(state.overall?.classPos ?? state.overall?.pos ?? 0)")
                    Delta(n: state.overall?.classDelta, font: .system(size: 9, weight: .bold))
                }
            }
        }
        .font(.caption.weight(.semibold)).monospacedDigit().multilineTextAlignment(.trailing)
    }
}

// MARK: - small pieces

private struct Delta: View {
    let n: Int?
    var font: Font = .caption.weight(.bold)
    var body: some View {
        if let n, n != 0 {
            Text(n > 0 ? "▲\(n)" : "▼\(-n)").font(font).monospacedDigit().foregroundStyle(n > 0 ? gained : lost)
        }
    }
}

struct CarBadge: View {
    let number: String
    var body: some View {
        Text(number)
            .font(.headline.weight(.heavy)).monospacedDigit()
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6).fill(.white))
            .foregroundStyle(.black)
    }
}

// MARK: - Apple Watch Smart Stack (and CarPlay): the .small activity family

/// The watch's Smart Stack shows a much smaller card than the Lock Screen (roughly 180 × 80 pt), and only
/// at a glance: the class position with its change, then the one thing that matters in this phase. Without
/// this, watchOS builds its own card from the Dynamic Island's compact pieces (the ring and "P3").
struct WatchView: View {
    let attrs: GravelTimesActivityAttributes
    let state: State

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("#\(attrs.carNumber)").font(.caption.weight(.heavy)).foregroundStyle(accent)
                // the crew gives way first: the class position must never be squeezed
                Text(attrs.crewShort).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 2)
                classPosition.fixedSize().layoutPriority(1)
            }
            main
            detail
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8).padding(.vertical, 6)
    }

    /// "▲1 O2WD P3" (or OUT)
    @ViewBuilder var classPosition: some View {
        if state.phase == .retired {
            Text("OUT").font(.headline.weight(.heavy)).foregroundStyle(lost)
        } else if let o = state.overall {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Delta(n: o.classDelta, font: .caption2.weight(.bold))
                if o.classPos != nil { Text(attrs.carClass).font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary) }
                Text("P\(o.classPos ?? o.pos)").font(.headline.weight(.heavy)).monospacedDigit()
            }
        }
    }

    /// the big line: a clock, a stage time, a countdown or the final time
    @ViewBuilder var main: some View {
        switch state.phase {
        case .onStage:
            if let on = state.onStage {
                HStack(alignment: .firstTextBaseline) {
                    Text("SS\(on.num)").font(.headline)
                    Spacer(minLength: 4)
                    if let start = on.startedAt {
                        Text(start, style: .timer).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(accent)
                            .multilineTextAlignment(.trailing).frame(maxWidth: 90, alignment: .trailing)
                    }
                }
            }
        case .between:
            if let l = state.lastStage {
                HStack(alignment: .firstTextBaseline) {
                    Text("SS\(l.num)").font(.headline)
                    Spacer(minLength: 4)
                    Text(l.red ? "DNF" : l.time).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(l.red ? lost : .white)
                }
            }
        case .preStart:
            HStack(alignment: .firstTextBaseline) {
                Text(state.next.map { "SS\($0.num)" } ?? "Start").font(.headline)
                Spacer(minLength: 4)
                if let t = state.next?.firstCar, t > .now {
                    Text(timerInterval: Date.now...t, countsDown: true).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(accent)
                        .multilineTextAlignment(.trailing).frame(maxWidth: 90, alignment: .trailing)
                }
            }
        case .finished:
            HStack(alignment: .firstTextBaseline) {
                Text("Final").font(.headline)
                Spacer(minLength: 4)
                Text(state.overall?.total ?? "").font(.title3.weight(.bold)).monospacedDigit()
            }
        case .retired:
            Text(state.retired.map { "Retired on SS\($0.stage)" } ?? "Out of the rally").font(.headline).foregroundStyle(lost).lineLimit(1)
        }
    }

    /// one small line: the class gaps between stages, the overall position otherwise
    @ViewBuilder var detail: some View {
        Group {
            switch state.phase {
            case .between:
                if let o = state.overall {
                    HStack(spacing: 6) {
                        if o.classPos == 1 { Text("Leading").foregroundStyle(gained) }
                        else if let a = o.classAhead { Text("\(a.gap) to P\(a.classPos)").foregroundStyle(lost) }
                        if let b = o.classBehind { Text("\(b.gap) on P\(b.classPos)").foregroundStyle(gained) }
                    }
                }
            case .onStage:
                if let o = state.overall { Text(o.status == "pending" ? "After SS\(o.through) · P\(o.pos) overall" : "P\(o.pos) overall") }
                else if let on = state.onStage {
                    // first stage: no standing yet, so the tracker's distance instead
                    Text(on.mi.map { String(format: "%.1f of %.1f mi", $0, on.length) } ?? String(format: "%.1f mi", on.length))
                }
            case .finished:
                if let o = state.overall {
                    Text(o.classPos == 1 ? "Class win · P\(o.pos) overall" : "\(o.gapClassLeader.map { "+\($0) to P1 · " } ?? "")P\(o.pos) overall")
                }
            case .preStart:
                Text(attrs.rallyTitle)
            case .retired:
                if let r = state.retired, !r.reason.isEmpty { Text(r.reason) }
            }
        }
        .font(.caption2.weight(.semibold)).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
    }
}
