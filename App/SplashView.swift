// The launch splash: the app icon's scene (Design/AppIcon.svg) on the whole screen, the grid flowing toward the
// viewer and the stopwatch hand sweeping clockwise. Shown from a fresh launch until the web page has drawn its
// first screen (it posts {action: 'ready'}), at most ContentView.splashLimit. Same numbers as the design page,
// Design/splash.html: a 1024 x 2218 scene, scaled to fill the screen (centred, edges cropped).
import SwiftUI

struct SplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // the scene's coordinates (the icon's 1024-wide composition moved down so its horizon sits at y = 1400)
    private static let w: CGFloat = 1024, h: CGFloat = 2218, horizon: CGFloat = 1400
    private static let dy: CGFloat = horizon - 740                  // the icon's horizon was at 740
    private static let center = CGPoint(x: 512, y: 470 + dy)        // stopwatch centre
    // perspective: a grid row at depth z is drawn at y = vanish + k / z; the vanishing point sits a little above
    // the horizon, as in the icon, so the grid ends before it rather than in a solid band of lines
    private static let vanish = horizon - 110, zMin: CGFloat = 3
    private static let k = (h - vanish) * zMin
    private static let lane: CGFloat = 0.62, lanes = 14
    private static let gridSpeed = 2.4                              // rows per second
    private static let turnSeconds = 2.0                            // one turn of the hand
    private static let startAngle = 42.0                            // the icon's hand, about half past one

    private static let cyan = Color(red: 0x4f / 255, green: 0xf3 / 255, blue: 1)
    private static let pink = Color(red: 1, green: 0x4f / 255, blue: 0xd8 / 255)
    private static let yellow = Color(red: 1, green: 0xe4 / 255, blue: 0x5c / 255)
    private static let night = Color(red: 0x1b / 255, green: 0x0b / 255, blue: 0x3a / 255)
    private static let floor = Color(red: 0x12 / 255, green: 0x05 / 255, blue: 0x26 / 255)

    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { tl in
            Canvas { ctx, size in
                let t = reduceMotion ? 0 : tl.date.timeIntervalSince(start)
                draw(&ctx, size: size, t: t)
            }
        }
        .background(Self.night)
        .ignoresSafeArea()
        .accessibilityLabel("Gravel Times is loading")
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, t: Double) {
        typealias S = SplashView
        // fill the screen like preserveAspectRatio="xMidYMid slice"
        let scale = max(size.width / S.w, size.height / S.h)
        ctx.translateBy(x: (size.width - S.w * scale) / 2, y: (size.height - S.h * scale) / 2)
        ctx.scaleBy(x: scale, y: scale)
        let c = S.center

        // sky
        ctx.fill(Path(CGRect(x: 0, y: 0, width: S.w, height: S.horizon)), with: .linearGradient(
            Gradient(stops: [.init(color: S.night, location: 0), .init(color: Color(red: 0x5a / 255, green: 0x1a / 255, blue: 0x7a / 255), location: 0.6),
                             .init(color: Color(red: 0xd1 / 255, green: 0x3f / 255, blue: 0x8f / 255), location: 1)]),
            startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: S.horizon)))

        // sun, with the icon's stripes cut out of it
        let sunCenter = CGPoint(x: 512, y: 690 + S.dy)
        ctx.drawLayer { l in
            let sun = Path(ellipseIn: CGRect(x: sunCenter.x - 250, y: sunCenter.y - 250, width: 500, height: 500))
            l.fill(sun, with: .linearGradient(
                Gradient(stops: [.init(color: S.yellow, location: 0), .init(color: Color(red: 1, green: 0x8f / 255, blue: 0x3c / 255), location: 0.55),
                                 .init(color: Color(red: 1, green: 0x3d / 255, blue: 0x8b / 255), location: 1)]),
                startPoint: CGPoint(x: 0, y: sunCenter.y - 250), endPoint: CGPoint(x: 0, y: sunCenter.y + 250)))
            l.blendMode = .destinationOut
            for i in 0..<6 {
                l.fill(Path(CGRect(x: 262, y: 710 + S.dy + CGFloat(i) * 42.5, width: 500, height: 6 + CGFloat(i) * 5)), with: .color(.black))
            }
        }

        // floor and grid
        let floorRect = CGRect(x: 0, y: S.horizon, width: S.w, height: S.h - S.horizon)
        ctx.fill(Path(floorRect), with: .color(S.floor))
        ctx.drawLayer { g in
            g.clip(to: Path(floorRect))
            var lanes = Path()
            for i in -S.lanes...S.lanes {
                lanes.move(to: CGPoint(x: c.x, y: S.vanish))
                lanes.addLine(to: CGPoint(x: c.x + S.k * CGFloat(i) * S.lane / S.zMin, y: S.h))
            }
            g.stroke(lanes, with: .color(S.cyan.opacity(0.8)), lineWidth: 4)
            // rows: travelled `shift` of a row spacing toward the viewer; fade in out of the haze at the horizon
            let shift = CGFloat((t * S.gridSpeed).truncatingRemainder(dividingBy: 1))
            let zMax = S.k / (S.horizon - S.vanish)
            var n: CGFloat = 0
            while S.zMin + n - shift <= zMax + 1 {
                let y = S.vanish + S.k / (S.zMin + n - shift)
                let fade = pow(min(1, max(0, (y - S.horizon) / 260)), 1.5)
                if fade > 0 {
                    var row = Path(); row.move(to: CGPoint(x: 0, y: y)); row.addLine(to: CGPoint(x: S.w, y: y))
                    g.stroke(row, with: .color(S.cyan.opacity(0.8 * fade)), lineWidth: 4)
                }
                n += 1
            }
        }
        ctx.fill(Path(CGRect(x: 0, y: S.horizon, width: S.w, height: 120)), with: .linearGradient(
            Gradient(colors: [S.floor, S.floor.opacity(0)]), startPoint: CGPoint(x: 0, y: S.horizon), endPoint: CGPoint(x: 0, y: S.horizon + 120)))

        // stopwatch body (glowing): crown, button, case
        let body = { (l: inout GraphicsContext) in
            l.fill(Path(roundedRect: CGRect(x: 478, y: 182 + S.dy, width: 68, height: 62), cornerRadius: 12), with: .color(S.pink))
            l.fill(Path(roundedRect: CGRect(x: 442, y: 162 + S.dy, width: 140, height: 34), cornerRadius: 17), with: .color(S.pink))
            let button = Path(roundedRect: CGRect(x: -27, y: -20, width: 54, height: 40), cornerRadius: 10)
                .applying(CGAffineTransform(rotationAngle: 42 * .pi / 180).concatenating(CGAffineTransform(translationX: 669.2, y: 290.5 + S.dy)))
            l.fill(button, with: .color(S.pink))
            let face = Path(ellipseIn: CGRect(x: c.x - 210, y: c.y - 210, width: 420, height: 420))
            l.fill(face, with: .color(S.night.opacity(0.92)))
            l.stroke(face, with: .color(S.pink), lineWidth: 24)
        }
        ctx.drawLayer { l in l.addFilter(.blur(radius: 10)); body(&l) }
        ctx.drawLayer { l in body(&l) }

        // tick marks
        for i in 0..<12 {
            let a = Double(i) * .pi / 6, big = i % 3 == 0
            let r1: CGFloat = 180, r2: CGFloat = big ? 134 : 154
            var tick = Path()
            tick.move(to: CGPoint(x: c.x + r1 * sin(a), y: c.y - r1 * cos(a)))
            tick.addLine(to: CGPoint(x: c.x + r2 * sin(a), y: c.y - r2 * cos(a)))
            ctx.stroke(tick, with: .color(S.cyan), style: StrokeStyle(lineWidth: big ? 14 : 8, lineCap: .round))
        }

        // hand, sweeping clockwise
        let angle = (S.startAngle + t / S.turnSeconds * 360) * .pi / 180
        var hand = Path()
        hand.move(to: c)
        hand.addLine(to: CGPoint(x: c.x + 146 * sin(angle), y: c.y - 146 * cos(angle)))
        ctx.stroke(hand, with: .color(S.yellow), style: StrokeStyle(lineWidth: 18, lineCap: .round))
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 22, y: c.y - 22, width: 44, height: 44)), with: .color(S.yellow))
    }
}

#Preview { SplashView() }
