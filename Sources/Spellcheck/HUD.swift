import AppKit
import SwiftUI

/// Where the correction badge appears. Chosen on the 단축키 page of the settings.
enum HUDPlacement: String, CaseIterable, Identifiable {
    case selection, pointer, menuBar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .selection: "선택한 글 아래"
        case .pointer: "마우스 포인터 옆"
        case .menuBar: "메뉴 막대 아이콘 아래"
        }
    }

    var detail: String {
        switch self {
        case .selection: "글 위치를 알려 주지 않는 앱에서는 마우스 포인터 옆에 뜹니다."
        case .pointer: "마우스 포인터의 오른쪽 아래에 뜹니다."
        case .menuBar: "메뉴 막대의 강아지 아이콘 바로 아래에 뜹니다."
        }
    }
}

/// Where the badge goes, from what it sits next to and the screen's free area.
enum HUDLayout {
    enum Anchor: Equatable {
        /// Under the selected text or text field, or above it when there's no room below.
        case text(NSRect)
        /// Below and to the right of the pointer.
        case pointer(NSPoint)
        /// Centered under the menu bar icon.
        case menuBar(NSRect)

        /// Decides which screen the badge goes on.
        var point: NSPoint {
            switch self {
            case .text(let rect): NSPoint(x: rect.minX + 1, y: rect.midY)
            case .pointer(let point): point
            case .menuBar(let rect): NSPoint(x: rect.midX, y: rect.midY)
            }
        }
    }

    static let gap: CGFloat = 6
    static let margin: CGFloat = 8
    /// The dog sits this far into the badge, so the text start lines up a little past it.
    static let leadingInset: CGFloat = 6

    /// The badge's bottom-left corner, kept inside `visible`.
    static func origin(for anchor: Anchor, size: NSSize, visible: NSRect) -> NSPoint {
        var origin: NSPoint
        switch anchor {
        case .text(let rect):
            origin = NSPoint(x: rect.minX - leadingInset, y: rect.minY - gap - size.height)
            if origin.y < visible.minY + margin { origin.y = rect.maxY + gap }
        case .pointer(let point):
            origin = NSPoint(x: point.x + 14, y: point.y - size.height - 14)
        case .menuBar(let rect):
            origin = NSPoint(x: rect.midX - size.width / 2, y: rect.minY - gap - size.height)
        }
        origin.x = min(max(origin.x, visible.minX + margin), visible.maxX - size.width - margin)
        origin.y = min(max(origin.y, visible.minY + margin), visible.maxY - size.height - margin)
        return origin
    }
}

/// A small floating card that shows what the app is doing: the dog scribbling while the text
/// is being corrected, smiling when it's done, worried when something went wrong. It never
/// takes focus, so the target app keeps its selection.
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
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 52),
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
        // The card's own size is what the panel is sized to; without it fittingSize is zero.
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

    /// Something went wrong. Shown where the badge already is, or placed now if it wasn't up.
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

    /// Puts a mood and its text in the card and returns the card's size.
    func layout(_ mood: HUDMood, _ text: String) -> NSSize {
        host.rootView = HUDView(mood: mood, text: text, since: Date())
        return host.fittingSize
    }

    @discardableResult
    private func present(_ mood: HUDMood, _ text: String, hideAfter delay: TimeInterval?) -> NSSize {
        hideWork?.cancel()
        let size = layout(mood, text)
        let anchor = anchor ?? .pointer(NSEvent.mouseLocation)
        let screen = NSScreen.screens.first { $0.frame.contains(anchor.point) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(origin: .zero, size: size)
        let origin = HUDLayout.origin(for: anchor, size: size, visible: visible)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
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

// MARK: - The card

enum HUDMood { case working, happy, worried }

struct HUDView: View {
    let mood: HUDMood
    let text: String
    /// When this mood began; the animations count from here.
    var since = Date()
    /// A fixed moment of the animation, for snapshots. nil runs the clock.
    var frozenTime: TimeInterval?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    static let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
    static let maxTextWidth: CGFloat = 300

    var body: some View {
        if let frozenTime {
            card(at: frozenTime)
        } else {
            TimelineView(.animation(paused: reduceMotion)) { context in
                card(at: context.date.timeIntervalSince(since))
            }
        }
    }

    private func card(at time: TimeInterval) -> some View {
        let motion = reduceMotion ? .still : HUDMotion(mood: mood, time: time)
        return HStack(spacing: 7) {
            HUDDog(mood: mood, motion: motion)
            label(motion)
        }
        .padding(.leading, HUDLayout.leadingInset)
        .padding(.trailing, 14)
        .padding(.vertical, 6)
        .background(GraphPaper())
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.09), lineWidth: 0.5)
        )
        .scaleEffect(motion.scale)
        .fixedSize()
    }

    private func label(_ motion: HUDMotion) -> some View {
        Text(text)
            .font(Font(Self.font))
            .foregroundStyle(.primary)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: textWidth, alignment: .leading)
            .padding(.bottom, mood == .working ? 7 : 0)
            .overlay(alignment: .bottomLeading) {
                if mood == .working {
                    Scribble()
                        .trim(from: 0, to: motion.scribble)
                        .stroke(scribbleColor, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                        .frame(height: 5)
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

/// How the dog and the pen line move at one moment of a mood.
struct HUDMotion {
    var angle: Double = 0  // degrees, around the dog's feet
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
                // Busy little strokes while the line grows under the text.
                let stroke = sin(2 * .pi * phase / 0.35)
                angle = 4.5 * stroke
                lift = 1.2 * abs(stroke)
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
            lift = 4 * CGFloat(sin(.pi * min(t / 0.32, 1)))
            angle = 6 * sin(2 * .pi * t / 0.26) * exp(-t * 5)
        case .worried:
            // A quick shake of the head.
            angle = 5 * sin(2 * .pi * t / 0.12) * exp(-t * 7)
        }
    }
}

struct HUDDog: View {
    let mood: HUDMood
    let motion: HUDMotion

    static let height: CGFloat = 38
    private static let images: [String: NSImage] = Dictionary(uniqueKeysWithValues:
        ["hud-dog", "hud-dog-blink", "hud-dog-happy"].compactMap { name in
            Bundle.main.image(forResource: name).map { (name, $0) }
        })

    var body: some View {
        let name = switch mood {
        case .happy: "hud-dog-happy"
        case .working, .worried: motion.blink ? "hud-dog-blink" : "hud-dog"
        }
        Group {
            if let image = Self.images[name] {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else {
                // `swift run` has no app bundle resources.
                Image(systemName: "dog.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundStyle(Color(red: 0.93, green: 0.78, blue: 0.58))
            }
        }
        .frame(width: Self.height * 0.95, height: Self.height)
        .rotationEffect(.degrees(motion.angle), anchor: .bottom)
        .offset(y: -motion.lift)
        .overlay(alignment: .topTrailing) {
            if mood == .worried {
                Image(systemName: "drop.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color(red: 0.45, green: 0.74, blue: 0.98))
                    .rotationEffect(.degrees(-20))
                    .offset(x: 3, y: 1)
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

/// The app icon's graph paper, as the card's background.
struct GraphPaper: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let dark = colorScheme == .dark
            context.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .color(dark ? Color(red: 0.13, green: 0.16, blue: 0.20) : Color(red: 0.984, green: 0.992, blue: 1.0)))
            var lines = Path()
            let step: CGFloat = 8
            for x in stride(from: step / 2, to: size.width, by: step) {
                lines.move(to: CGPoint(x: x, y: 0))
                lines.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: step / 2, to: size.height, by: step) {
                lines.move(to: CGPoint(x: 0, y: y))
                lines.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(lines, with: .color(dark ? Color.white.opacity(0.07) : Color(red: 0.78, green: 0.87, blue: 0.96).opacity(0.75)),
                           lineWidth: 0.5)
        }
    }
}
