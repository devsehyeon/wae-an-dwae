import AppKit
import SwiftUI

/// Where the correction bubble appears. Chosen in the settings.
enum HUDPlacement: String, CaseIterable, Identifiable {
    case selection, pointer, menuBar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .selection: "선택한 글 아래"
        case .pointer: "마우스 포인터 아래"
        case .menuBar: "메뉴 막대 아이콘 아래"
        }
    }

    var detail: String {
        switch self {
        case .selection: "글 위치를 알려 주지 않는 앱에서는 마우스 포인터 아래에 뜹니다."
        case .pointer: "마우스 포인터 바로 아래에 뜹니다."
        case .menuBar: "메뉴 막대의 강아지 아이콘 바로 아래에 뜹니다."
        }
    }
}

/// Where the bubble goes, from what it points at and the screen's free area.
enum HUDLayout {
    enum Anchor: Equatable {
        /// Under the selected text or text field, or above it when there's no room below.
        case text(NSRect)
        /// Below and to the right of the pointer.
        case pointer(NSPoint)
        /// Centered under the menu bar icon.
        case menuBar(NSRect)

        /// Decides which screen the bubble goes on.
        var point: NSPoint {
            switch self {
            case .text(let rect): NSPoint(x: rect.minX + 1, y: rect.midY)
            case .pointer(let point): point
            case .menuBar(let rect): NSPoint(x: rect.midX, y: rect.midY)
            }
        }
    }

    /// The panel's bottom-left corner and which way its tail points.
    struct Placement: Equatable {
        var origin: NSPoint
        var tail: HUDTail
    }

    /// Between the tail's tip and what it points at.
    static let gap: CGFloat = 3
    static let margin: CGFloat = 8
    /// The tail points this far into the text, past its first letter.
    static let textAim: CGFloat = 10

    /// Puts the bubble next to `anchor`, kept inside `visible`. `size` includes the tail.
    static func place(_ anchor: Anchor, size: NSSize, visible: NSRect) -> Placement {
        var aim: CGFloat
        var edge = HUDTail.Edge.top
        var y: CGFloat
        switch anchor {
        case .text(let rect):
            aim = rect.minX + min(textAim, rect.width / 2)
            y = rect.minY - gap - size.height
            if y < visible.minY + margin {
                edge = .bottom
                y = rect.maxY + gap
            }
        case .pointer(let point):
            // Clear of the arrow, or of the I-beam over text.
            aim = point.x + 8
            y = point.y - 20 - size.height
            if y < visible.minY + margin {
                edge = .bottom
                y = point.y + 12
            }
        case .menuBar(let rect):
            aim = rect.midX
            y = rect.minY - gap - size.height
        }
        var x = aim - HUDTail.inset
        x = min(max(x, visible.minX + margin), visible.maxX - size.width - margin)
        y = min(max(y, visible.minY + margin), visible.maxY - size.height - margin)
        let tail = HUDTail(edge: edge, x: HUDTail.clamped(aim - x, width: size.width))
        return Placement(origin: NSPoint(x: x, y: y), tail: tail)
    }
}

/// The bubble's tail: on the edge facing what it points at.
struct HUDTail: Equatable {
    enum Edge { case top, bottom }
    var edge: Edge = .top
    /// The tip's distance from the bubble's left edge.
    var x: CGFloat = inset

    static let height: CGFloat = 6
    static let halfWidth: CGFloat = 6
    /// Where the tip sits unless the screen's edge pushes the bubble aside.
    static let inset: CGFloat = 22

    /// Keeps the tail on the straight part of the edge, clear of the round corners.
    static func clamped(_ x: CGFloat, width: CGFloat) -> CGFloat {
        let low = HUDView.cornerRadius + halfWidth
        return min(max(x, low), max(low, width - low))
    }
}

/// A small speech bubble that shows what the app is doing: the dog's face bobbing while the
/// text is being corrected, smiling when it's done, worried when something went wrong. It
/// points at the text it's about and never takes focus, so the target app keeps its selection.
@MainActor
final class HUD {
    private let panel: NSPanel
    private let host: NSHostingView<HUDView>
    private var anchor: HUDLayout.Anchor?
    private var hideWork: DispatchWorkItem?

    /// The menu bar icon's frame on screen, for `HUDPlacement.menuBar`.
    var menuBarIconFrame: (() -> NSRect?)?

    init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 120, height: 36),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false

        host = NSHostingView(rootView: HUDView(mood: .working, text: ""))
        // The bubble's own size is what the panel is sized to; without it fittingSize is zero.
        host.sizingOptions = [.intrinsicContentSize]
        panel.contentView = host
    }

    /// Shows the working dog where `placement` says. Returns where it went, for the log.
    @discardableResult
    func begin(_ placement: HUDPlacement, app: NSRunningApplication?) -> String {
        let (anchor, description) = resolve(placement, app: app)
        self.anchor = anchor
        present(.working, "고치는 중…", hideAfter: nil)
        let frame = panel.frame
        return "\(description), \(Int(frame.width))×\(Int(frame.height)) at \(Int(frame.minX)),\(Int(frame.minY))"
    }

    /// The correction worked: the dog smiles for a moment where it was.
    func finish(_ text: String) {
        guard anchor != nil, panel.isVisible else { return }
        present(.happy, text, hideAfter: 1.6)
    }

    /// Something went wrong. Shown where the bubble already is, or placed now if it wasn't up.
    func fail(_ text: String, placement: HUDPlacement, app: NSRunningApplication?) {
        if anchor == nil || !panel.isVisible {
            anchor = resolve(placement, app: app).anchor
        }
        present(.worried, text, hideAfter: 3.5)
    }

    func hide() {
        hideWork?.cancel()
        anchor = nil
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.anchor == nil else { return }
                self.panel.orderOut(nil)
            }
        })
    }

    // MARK: -

    /// Puts a mood and its text in the bubble and returns the bubble's size, tail included.
    /// Which edge the tail is on doesn't change the size.
    func layout(_ mood: HUDMood, _ text: String, tail: HUDTail = HUDTail()) -> NSSize {
        host.rootView = HUDView(mood: mood, text: text, since: Date(), tail: tail)
        return host.fittingSize
    }

    @discardableResult
    private func present(_ mood: HUDMood, _ text: String, hideAfter delay: TimeInterval?) -> NSSize {
        hideWork?.cancel()
        let since = Date()
        let size = layout(mood, text)
        let anchor = anchor ?? .pointer(NSEvent.mouseLocation)
        let screen = NSScreen.screens.first { $0.frame.contains(anchor.point) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(origin: .zero, size: size)
        let placement = HUDLayout.place(anchor, size: size, visible: visible)
        host.rootView = HUDView(mood: mood, text: text, since: since, tail: placement.tail)
        panel.setFrame(NSRect(origin: placement.origin, size: size), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        panel.invalidateShadow()

        if let delay {
            let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.hide() } }
            hideWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
        return size
    }

    private func resolve(_ placement: HUDPlacement, app: NSRunningApplication?) -> (anchor: HUDLayout.Anchor, String) {
        switch placement {
        case .selection:
            switch TextLocator.locate(in: app) {
            case .selection(let rect): return (.text(rect), "below the selection")
            case .field(let rect): return (.text(rect), "below the text field")
            case nil: return (.pointer(NSEvent.mouseLocation), "next to the pointer (no text position)")
            }
        case .menuBar:
            if let rect = menuBarIconFrame?() { return (.menuBar(rect), "below the menu bar icon") }
            return (.pointer(NSEvent.mouseLocation), "next to the pointer (no menu bar icon)")
        case .pointer:
            return (.pointer(NSEvent.mouseLocation), "next to the pointer")
        }
    }
}

// MARK: - The bubble

enum HUDMood { case working, happy, worried }

struct HUDView: View {
    let mood: HUDMood
    let text: String
    /// When this mood began; the animations count from here.
    var since = Date()
    /// A fixed moment of the animation, for snapshots. nil runs the clock.
    var frozenTime: TimeInterval?
    var tail = HUDTail()

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    static let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
    static let maxTextWidth: CGFloat = 280
    /// Half a one-line bubble's height, so one line is a capsule.
    static let cornerRadius: CGFloat = 15

    var body: some View {
        if let frozenTime {
            bubble(at: frozenTime)
        } else {
            TimelineView(.animation(paused: reduceMotion)) { context in
                bubble(at: context.date.timeIntervalSince(since))
            }
        }
    }

    private func bubble(at time: TimeInterval) -> some View {
        let motion = reduceMotion ? .still : HUDMotion(mood: mood, time: time)
        let shape = HUDBubble(tail: tail)
        let dark = colorScheme == .dark
        return HStack(spacing: 5) {
            HUDFace(mood: mood, motion: motion)
            label(motion)
        }
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .padding(.vertical, 4)
        .padding(tail.edge == .top ? .top : .bottom, HUDTail.height)
        .background(shape.fill(dark ? Color(red: 0.17, green: 0.18, blue: 0.20) : Color(red: 0.988, green: 0.992, blue: 1.0)))
        .overlay(shape.stroke(dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10), lineWidth: 0.5))
        .scaleEffect(motion.scale, anchor: UnitPoint(x: 0.15, y: tail.edge == .top ? 0 : 1))
        .fixedSize()
    }

    private func label(_ motion: HUDMotion) -> some View {
        Text(text)
            .font(Font(Self.font))
            .foregroundStyle(.primary)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: textWidth, alignment: .leading)
            .overlay(alignment: .bottomLeading) {
                if mood == .working {
                    // The pen line runs just under the words, in the bubble's padding.
                    Scribble()
                        .trim(from: 0, to: motion.scribble)
                        .stroke(scribbleColor, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                        .frame(height: 4)
                        .offset(y: 4)
                        .opacity(motion.scribbleOpacity)
                }
            }
    }

    /// As wide as the text's longest line once it wraps at the limit, so a long message
    /// doesn't leave a gap on the right.
    private var textWidth: CGFloat {
        // SwiftUI keeps Korean words whole when it wraps; measure the same way.
        let style = NSMutableParagraphStyle()
        style.lineBreakStrategy = .standard
        let bounds = (text as NSString).boundingRect(
            with: NSSize(width: Self.maxTextWidth, height: 1000), options: .usesLineFragmentOrigin,
            attributes: [.font: Self.font, .paragraphStyle: style])
        return min(Self.maxTextWidth, ceil(bounds.width) + 2)
    }

    /// The red of a proofreader's pen, as in the history window.
    private var scribbleColor: Color {
        colorScheme == .dark ? Color(red: 1.0, green: 0.42, blue: 0.44) : Color(red: 0.90, green: 0.28, blue: 0.30)
    }
}

/// A rounded bubble with a small tail on its top or bottom edge, as one outline.
struct HUDBubble: Shape {
    let tail: HUDTail

    func path(in frame: CGRect) -> Path {
        let rect = frame.insetBy(dx: 0.25, dy: 0.25)  // the hairline stays inside the frame
        // Drawn with the tail on top; flipped when it goes on the bottom.
        let body = CGRect(x: rect.minX, y: rect.minY + HUDTail.height, width: rect.width, height: rect.height - HUDTail.height)
        let r = min(HUDView.cornerRadius, body.height / 2)
        let tip = rect.minX + HUDTail.clamped(tail.x, width: rect.width)
        let half = HUDTail.halfWidth
        var path = Path()
        path.move(to: CGPoint(x: body.minX + r, y: body.minY))
        path.addLine(to: CGPoint(x: tip - half, y: body.minY))
        path.addLine(to: CGPoint(x: tip - 1.3, y: rect.minY + 1.1))
        path.addQuadCurve(to: CGPoint(x: tip + 1.3, y: rect.minY + 1.1), control: CGPoint(x: tip, y: rect.minY - 0.2))
        path.addLine(to: CGPoint(x: tip + half, y: body.minY))
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: body.minY), tangent2End: CGPoint(x: body.maxX, y: body.maxY), radius: r)
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: body.maxY), tangent2End: CGPoint(x: body.minX, y: body.maxY), radius: r)
        path.addArc(tangent1End: CGPoint(x: body.minX, y: body.maxY), tangent2End: CGPoint(x: body.minX, y: body.minY), radius: r)
        path.addArc(tangent1End: CGPoint(x: body.minX, y: body.minY), tangent2End: CGPoint(x: body.minX + r, y: body.minY), radius: r)
        path.closeSubpath()
        guard tail.edge == .bottom else { return path }
        return path.applying(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: frame.minY + frame.maxY))
    }
}

/// How the face and the pen line move at one moment of a mood.
struct HUDMotion {
    var angle: Double = 0  // degrees, around the chin
    var lift: CGFloat = 0  // points upward
    var blink = false
    var scale: CGFloat = 1
    var scribble: CGFloat = 1  // how much of the pen line is drawn
    var scribbleOpacity: Double = 1

    static let still = HUDMotion()

    /// One stroke of the pen line takes this long, then the dog rests and the line fades.
    static let cycle: TimeInterval = 1.5
    static let drawing: TimeInterval = 1.05

    init() {}

    init(mood: HUDMood, time t: TimeInterval) {
        let appear = min(max(t / 0.16, 0), 1)
        scale = 0.9 + 0.1 * (1 - pow(1 - appear, 3))
        switch mood {
        case .working:
            let phase = t.truncatingRemainder(dividingBy: Self.cycle)
            if phase < Self.drawing {
                // The head bobs along while the line grows under the text.
                let stroke = sin(2 * .pi * phase / 0.35)
                angle = 6 * stroke
                lift = 0.8 * abs(stroke)
                let p = phase / Self.drawing
                scribble = CGFloat(p < 0.5 ? 2 * p * p : 1 - pow(-2 * p + 2, 2) / 2)
            } else {
                // A breath, a blink every other line, and the line fades for the next one.
                scribble = 1
                scribbleOpacity = max(0, min(1, (Self.cycle - phase) / 0.2))
                let cycleIndex = Int(t / Self.cycle)
                blink = cycleIndex % 2 == 1 && phase > 1.12 && phase < 1.26
            }
        case .happy:
            // A hop and a wiggle that settles.
            lift = 2.5 * CGFloat(sin(.pi * min(t / 0.3, 1)))
            angle = 8 * sin(2 * .pi * t / 0.26) * exp(-t * 5)
        case .worried:
            // A quick shake of the head.
            angle = 6 * sin(2 * .pi * t / 0.12) * exp(-t * 7)
        }
    }
}

struct HUDFace: View {
    let mood: HUDMood
    let motion: HUDMotion

    static let height: CGFloat = 22
    private static let images: [String: NSImage] = Dictionary(uniqueKeysWithValues:
        ["hud-face", "hud-face-blink", "hud-face-happy"].compactMap { name in
            Bundle.main.image(forResource: name).map { (name, $0) }
        })

    var body: some View {
        let name = switch mood {
        case .happy: "hud-face-happy"
        case .working, .worried: motion.blink ? "hud-face-blink" : "hud-face"
        }
        let image = Self.images[name]
        let aspect = image.map { $0.size.width / $0.size.height } ?? 1.6
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else {
                // `swift run` has no app bundle resources.
                Image(systemName: "dog.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundStyle(Color(red: 0.93, green: 0.78, blue: 0.58))
            }
        }
        .frame(width: Self.height * aspect, height: Self.height)
        .rotationEffect(.degrees(motion.angle), anchor: UnitPoint(x: 0.45, y: 0.9))
        .offset(y: -motion.lift)
        .overlay(alignment: .topTrailing) {
            if mood == .worried {
                Image(systemName: "drop.fill")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(Color(red: 0.45, green: 0.74, blue: 0.98))
                    .rotationEffect(.degrees(-20))
                    .offset(x: 1, y: -1)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A wavy line, the way a proofreader marks a word.
struct Scribble: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let half: CGFloat = 2.5  // half a wave
        let height = rect.height - 1.6
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        var x = rect.minX
        var up = true
        while x < rect.maxX {
            let next = min(x + half, rect.maxX)
            path.addQuadCurve(to: CGPoint(x: next, y: rect.midY),
                              control: CGPoint(x: (x + next) / 2, y: rect.midY + (up ? -height : height)))
            x = next
            up.toggle()
        }
        return path
    }
}
