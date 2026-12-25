import SwiftUI
import AppKit

// Sessions window: a grid of tiles with pixel mascots, one dark style for now (not themed).
// What each tile shows at a given time comes from SessionLook (Sources/Sessions.swift), the drawings from Mascot and MascotMotion.
// SwiftUI lays out the tiles and their texts and is asked again only when a session changes; the mascots move on their own layers,
// so a step swaps one small picture instead of building the whole grid anew.

enum SessionGridLayout {
    static let columns = 4
    static let limits = [4, 8, 16]
    // Wide enough for "done · 11m ago" in 10 pt monospaced type; tall enough for the 64 pt stage of the mascot,
    // a two-line name and the status.
    static let tile = CGSize(width: 100, height: 112)
    static let gap: CGFloat = 8
    static let padding: CGFloat = 12
    /// The window keeps one size per setting (4, 8 or 16 tiles), like the screen of a device.
    static func size(limit: Int) -> CGSize {
        let rows = max(1, (limit + columns - 1) / columns)
        return CGSize(width: padding * 2 + CGFloat(columns) * tile.width + CGFloat(columns - 1) * gap,
                      height: padding * 2 + CGFloat(rows) * tile.height + CGFloat(rows - 1) * gap)
    }
}

extension Color {
    init(rgb: UInt32) { self.init(red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255) }
    static let sessionOrange = Color(rgb: 0xF0702E)
    static let sessionGreen = Color(rgb: 0x5BD16B)
    static let sessionRed = Color(rgb: 0xEF4F4A)
}

/// A still picture of a mascot, for README images and for tiles drawn outside the window.
struct SessionMascotView: View {
    let wearer: MascotWearer
    let pose: MascotPose
    var body: some View {
        Image(decorative: MascotCache.image(wearer, pose), scale: 1 / Mascot.scale).interpolation(.none)
            .frame(width: SessionStage.size.width, height: SessionStage.size.height)
    }
}

/// The stage of a tile: one layer whose picture the shared clock swaps when the animation says so. Nothing else is drawn again,
/// and between two pictures the app does nothing.
final class SessionStage: NSView {
    static let size = CGSize(width: CGFloat(Mascot.width) * Mascot.scale, height: CGFloat(Mascot.height) * Mascot.scale)
    struct Scene: Equatable {
        var session: Session
        var moment: SessionMoment?
        var tool: SessionTool?
        var motion: Bool
        /// The pointer is over the tile: the eyes open and look up.
        var lookUp: Bool
        /// What the tile shows by now: a sleeper gets another z after an hour without any event.
        var act: MascotAct
    }
    private var scene: Scene?
    private var shown: MascotPose?
    private var wearer: MascotWearer?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.magnificationFilter = .nearest
        layer?.minificationFilter = .nearest
        layer?.contentsGravity = .resize
        // Only `step` puts pictures here; AppKit must not ask for them again.
        layerContentsRedrawPolicy = .never
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    /// Clicks belong to the tile's button.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {}

    func show(_ next: Scene) {
        guard next != scene else { return }
        scene = next
        run()
    }
    /// Stops when the window closes and goes on when it opens again.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { MotionClock.shared.stop(self) } else { run() }
    }
    private func run() {
        MotionClock.shared.stop(self)
        guard window != nil, let hold = step() else { return }
        MotionClock.shared.start(self, after: hold) { [weak self] in self?.step() }
    }
    /// Shows the drawing for now and returns how long it stays; nil when nothing moves.
    private func step() -> Int? {
        guard let scene = scene else { return nil }
        let now = Date().timeIntervalSince1970
        let look = SessionLook.of(scene.session, moment: scene.moment, tool: scene.tool, now: now, motion: scene.motion)
        var pose = look.pose(scene.session.provider)
        if scene.lookUp { pose = pose.lookingUp }
        let wearer = MascotWearer(scene.session)
        if pose != shown || wearer != self.wearer {
            shown = pose; self.wearer = wearer
            CATransaction.begin(); CATransaction.setDisableActions(true)
            layer?.contents = MascotCache.image(wearer, pose)
            CATransaction.commit()
        }
        return look.next(scene.session.provider, now: now)
    }
}
private struct SessionStageView: NSViewRepresentable {
    let scene: SessionStage.Scene
    func makeNSView(context: Context) -> SessionStage { SessionStage(frame: CGRect(origin: .zero, size: SessionStage.size)) }
    func updateNSView(_ view: SessionStage, context: Context) { view.show(scene) }
}

/// In the top-left corner: how many subagents and nested runs work for the session, also after its own turn is done.
private struct SessionAgentsView: View {
    let count: Int
    private static let icon = [".###.", "#.#.#", "#####", ".#.#."]
    var body: some View {
        HStack(spacing: 2) {
            Canvas { context, _ in
                for (y, row) in Self.icon.enumerated() {
                    for (x, mark) in row.enumerated() where mark == "#" {
                        context.fill(Path(CGRect(x: x * 2, y: y * 2 + 1, width: 2, height: 2)), with: .color(.sessionOrange))
                    }
                }
            }
            .frame(width: 10, height: 10)
            Text("\(count)").font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundColor(.sessionOrange)
        }
        .frame(height: 10)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The tile frame as a gauge of the context window: 20 segments, 5 per side, clockwise from the top-left corner.
/// Each side is a quarter of the window; the rounded corners break the line, so they mark 25, 50, 75 and 100 %.
/// Lit segments are 2 pt, the rest a 1 pt track; without a known context the frame stays a plain 1 pt line.
struct SessionFrame: View {
    let lit: Int?
    let on: Color
    let track: Color
    var body: some View {
        if let lit = lit {
            Canvas { context, size in
                for index in 0..<SessionContext.segmentCount {
                    let isOn = index < lit
                    let ends = Self.segment(index, in: size, inset: isOn ? 1 : 0.5)
                    var path = Path()
                    path.move(to: ends.0); path.addLine(to: ends.1)
                    context.stroke(path, with: .color(isOn ? on : track), lineWidth: isOn ? 2 : 1)
                }
            }
            .allowsHitTesting(false)
        } else {
            RoundedRectangle(cornerRadius: 4).strokeBorder(track, lineWidth: 1)
        }
    }
    static let gap: CGFloat = 2
    /// The straight part of a side starts this far from the corner: the 4 pt radius and a point of air.
    static let corner: CGFloat = 5
    /// Where segment `index` runs, `inset` points in from the edge (the middle of the line): top left to right, right side down,
    /// bottom right to left, left side up, the straight part of each side split into equal segments.
    static func segment(_ index: Int, in size: CGSize, inset: CGFloat) -> (CGPoint, CGPoint) {
        let perSide = SessionContext.segmentCount / 4, i = CGFloat(index % perSide), gaps = CGFloat(perSide - 1) * gap
        let across = (size.width - 2 * corner - gaps) / CGFloat(perSide), down = (size.height - 2 * corner - gaps) / CGFloat(perSide)
        switch index / perSide {
        case 0:
            let x = corner + i * (across + gap)
            return (CGPoint(x: x, y: inset), CGPoint(x: x + across, y: inset))
        case 1:
            let y = corner + i * (down + gap)
            return (CGPoint(x: size.width - inset, y: y), CGPoint(x: size.width - inset, y: y + down))
        case 2:
            let x = size.width - corner - i * (across + gap)
            return (CGPoint(x: x, y: size.height - inset), CGPoint(x: x - across, y: size.height - inset))
        default:
            let y = size.height - corner - i * (down + gap)
            return (CGPoint(x: inset, y: y), CGPoint(x: inset, y: y - down))
        }
    }
}

private struct SessionTileBackground: View {
    let waiting: Bool
    var body: some View {
        if waiting {
            // A warm lamp over a session that waits for you; the light stands still, the mascot does the calling.
            RoundedRectangle(cornerRadius: 4).fill(Color(rgb: 0x24170F))
                .overlay(RoundedRectangle(cornerRadius: 4)
                    .fill(RadialGradient(colors: [Color(rgb: 0x7A3D17), Color(rgb: 0x7A3D17).opacity(0)], center: UnitPoint(x: 0.5, y: 0.28), startRadius: 0, endRadius: 70)))
        } else {
            RoundedRectangle(cornerRadius: 4).fill(Color(rgb: 0x18191C))
        }
    }
}

struct SessionTileView: View {
    let session: Session
    let now: TimeInterval
    var moment: SessionMoment? = nil
    var tool: SessionTool? = nil
    var agents = 0
    var motion = true
    var hovered = false
    var flash = false
    /// In the window the mascot moves by itself; elsewhere the tile is a picture of the time `now`.
    var live = false
    var body: some View {
        let look = SessionLook.of(session, moment: moment, tool: tool, now: now, motion: motion)
        VStack(spacing: 3) {
            Group {
                if live { SessionStageView(scene: SessionStage.Scene(session: session, moment: moment, tool: tool, motion: motion, lookUp: hovered && motion, act: look.act)) }
                else { SessionMascotView(wearer: MascotWearer(session), pose: look.pose(session.provider)) }
            }
            .frame(width: SessionStage.size.width, height: SessionStage.size.height)
            .accessibilityHidden(true)
            // A Claude app title takes two lines: sessions in one folder differ only by it.
            // Every name keeps room for two lines, so mascots in a row stay level.
            Text(session.title ?? session.name)
                .font(.system(size: 11, weight: look.bold ? .semibold : .regular, design: .monospaced))
                .foregroundColor(look.bold ? .white : Color(rgb: 0xC9CCD1))
                .lineLimit(session.title == nil ? 1 : 2).truncationMode(.tail)
                .multilineTextAlignment(.center)
                .frame(height: 28)
                .padding(.horizontal, 4)
            Text(SessionStore.status(session, now: now))
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(session.state == .waiting ? .sessionOrange : Color(rgb: 0x7D828A))
                .lineLimit(1)
                .padding(.horizontal, 4)
        }
        .frame(width: SessionGridLayout.tile.width, height: SessionGridLayout.tile.height)
        .background(SessionTileBackground(waiting: session.state == .waiting))
        .overlay(SessionFrame(lit: look.context, on: lit, track: border(look)))
        .overlay(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 1.5).fill(light(look)).frame(width: 7, height: 7).padding(6)
        }
        .overlay(alignment: .topLeading) {
            if agents > 0 { SessionAgentsView(count: agents).padding(6) }
        }
    }
    /// The frame, or its track when the context is known: white for a moment on click, orange while the session waits for you
    /// (dim under lit segments, so the fill still shows), lighter under the pointer.
    private func border(_ look: SessionLook) -> Color {
        if flash { return Color(rgb: 0xE6E8EB) }
        if session.state == .waiting { return look.context == nil ? .sessionOrange : Color(rgb: 0x6A3417) }
        return hovered ? Color(rgb: 0x4A4E54) : Color(rgb: 0x2A2C30)
    }
    /// Lit segments: orange while the session works or waits, the grey of the status line once it is done, white with the track on click.
    private var lit: Color {
        if flash { return Color(rgb: 0xE6E8EB) }
        return session.state == .idle ? Color(rgb: 0x7D828A) : .sessionOrange
    }
    private func light(_ look: SessionLook) -> Color {
        switch look.light {
        case .waiting: return .sessionOrange
        case .unseen: return .sessionGreen
        case .failed: return .sessionRed
        case .off: return Color(rgb: 0x3A3D42)
        }
    }
}

/// A tile as a button: its frame lights up under the pointer, it sinks a pixel while pressed and flashes once on click.
private struct SessionTileButton: View {
    let session: Session
    let now: TimeInterval
    let moment: SessionMoment?
    let tool: SessionTool?
    let agents: Int
    let motion: Bool
    let open: (Session) -> Void
    // State values without the @State macro: the Command Line Tools that build the app have no SwiftUI macro plugin.
    private let hovered = State(initialValue: false)
    private let flash = State(initialValue: false)
    var body: some View {
        Button {
            // The flash confirms the click while the Claude app or the terminal comes forward.
            flash.wrappedValue = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { flash.wrappedValue = false }
            open(session)
        } label: {
            SessionTileView(session: session, now: now, moment: moment, tool: tool, agents: agents, motion: motion,
                            hovered: hovered.wrappedValue, flash: flash.wrappedValue, live: true)
        }
        .buttonStyle(SessionPressStyle())
        .onHover { hovered.wrappedValue = $0 }
    }
}

private struct SessionPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? 1 : 0)
            .brightness(configuration.isPressed ? -0.05 : 0)
    }
}

/// Lets the borderless window be dragged by its background; tiles stay clickable.
struct SessionWindowDrag: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// The first click on a tile opens the session even when Limitwick is not the active app.
final class SessionsHostingView: NSHostingView<SessionGridView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct SessionGridView: View {
    var sessions: [Session]
    var moments: [String: SessionMoment] = [:]
    /// The tool call each tile shows, from SessionStore.running.
    var running: [String: SessionTool] = [:]
    /// How many subagents and nested runs work for each tile, from SessionStore.agents.
    var agents: [String: Int] = [:]
    var limit = 16
    /// False while other windows cover the whole window: nothing moves.
    var visible = true
    var open: (Session) -> Void = { _ in }
    var markAllSeen: () -> Void = {}
    var hide: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let wordsStep: TimeInterval = 10
    var body: some View {
        let shown = Array(sessions.prefix(limit))
        let motion = !reduceMotion && visible
        // The clock is only for the words under the mascots, which count minutes.
        TimelineView(.periodic(from: Date(), by: Self.wordsStep)) { context in
            let now = context.date.timeIntervalSince1970
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(SessionGridLayout.tile.width), spacing: SessionGridLayout.gap), count: SessionGridLayout.columns),
                      alignment: .leading, spacing: SessionGridLayout.gap) {
                ForEach(shown, id: \.key) { session in
                    let count = agents[session.key] ?? 0
                    SessionTileButton(session: session, now: now, moment: moments[session.key], tool: running[session.key],
                                      agents: count, motion: motion, open: open)
                        .help(SessionStore.tooltip(session, agents: count))
                        .accessibilityLabel(SessionStore.spokenLabel(session, agents: count, now: now))
                }
                // Empty slots keep the grid the same size, like the screen of a device.
                ForEach(shown.count..<max(shown.count, limit), id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 4).fill(Color(rgb: 0x141518))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color(rgb: 0x1E2023), lineWidth: 1))
                        .frame(width: SessionGridLayout.tile.width, height: SessionGridLayout.tile.height)
                        .accessibilityHidden(true)
                }
            }
            // A tile that changes place slides there, so the eye can follow it.
            .animation(motion ? .easeInOut(duration: 0.25) : nil, value: shown.map(\.key))
            .overlay {
                if shown.isEmpty {
                    Text("Sessions from the last 24 hours appear here. They need the activity hooks from Settings.")
                        .font(.system(size: 11, design: .monospaced)).foregroundColor(Color(rgb: 0x7D828A))
                        .multilineTextAlignment(.center).padding(.horizontal, 24)
                }
            }
            .padding(SessionGridLayout.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(SessionWindowDrag())
            .background(Color(rgb: 0x0F1012))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contextMenu {
                Button("Mark All as Seen", action: markAllSeen).disabled(!sessions.contains { $0.unseen != nil })
                Button("Hide Sessions", action: hide)
            }
        }
    }
}
