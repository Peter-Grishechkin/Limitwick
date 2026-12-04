import AppKit
import QuartzCore

/// The Office window: the frame from OfficeScene as Core Animation layers. Each image is a layer that keeps its id, so a frame only
/// moves layers and swaps their pictures; nothing is redrawn as a whole and the GPU puts it together. While someone walks the view
/// steps 30 times a second, otherwise as slowly as the Sessions window; covered or with Reduce Motion it draws only on changes.
final class OfficeWindowView: NSView {
    var scene = OfficeScene() { didSet { render(); schedule() } }
    /// False while other windows cover the whole window.
    var visible = true { didSet { if visible != oldValue { render(); schedule() } } }
    var hour = 12 { didSet { if hour != oldValue { room.contents = OfficeArt.room(hour: hour) } } }
    var busyUntil: TimeInterval = 0
    var open: (Session) -> Void = { _ in }
    var markAllSeen: () -> Void = {}
    var hide: () -> Void = {}

    private let content = CALayer()
    private let room = CALayer()
    private var layers: [String: CALayer] = [:]
    private var pictures: [String: CGImage] = [:]
    private var last = OfficeFrame()
    private var timer: Timer?
    private var hovered: String?
    private var pressed: String?
    private let tagText = NSTextField(labelWithString: "")
    private let tagBox = NSView()
    private let empty = NSTextField(wrappingLabelWithString: "Sessions from the last 24 hours work here. They need the activity hooks from Settings.")

    private var motion: Bool { visible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.backgroundColor = PixelCanvas.color(OfficeArt.void)
        // The view is flipped, so AppKit gives its layer top-left coordinates, like the drawing; images stay upright.
        content.frame = bounds
        layer?.addSublayer(content)
        room.frame = CGRect(origin: .zero, size: OfficeLayout.size)
        room.magnificationFilter = .nearest
        room.contents = OfficeArt.room(hour: hour)
        content.addSublayer(room)

        tagBox.wantsLayer = true
        tagBox.layer?.backgroundColor = PixelCanvas.color(0x15161A, 0.92)
        tagBox.layer?.cornerRadius = 3
        tagBox.layer?.borderColor = PixelCanvas.color(0x3A3D42)
        tagBox.layer?.borderWidth = 1
        tagText.font = .monospacedSystemFont(ofSize: 9, weight: .regular)
        tagText.textColor = NSColor(cgColor: PixelCanvas.color(0xE6E8EB))
        tagText.alignment = .center
        tagText.maximumNumberOfLines = 3
        tagBox.addSubview(tagText)
        tagBox.isHidden = true
        addSubview(tagBox)

        empty.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        empty.textColor = NSColor(cgColor: PixelCanvas.color(0x9AA0A8))
        empty.alignment = .center
        empty.wantsLayer = true
        empty.drawsBackground = true
        empty.backgroundColor = NSColor(cgColor: PixelCanvas.color(0x15161A, 0.85))
        empty.frame = NSRect(x: (OfficeLayout.size.width - 300) / 2, y: 152 * OfficeLayout.scale - 20, width: 300, height: 40)
        addSubview(empty)

        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        setAccessibilityRole(.group)
        setAccessibilityLabel("Office")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        content.frame = bounds
        CATransaction.commit()
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        render()
    }
    /// Stops stepping when the window closes, so a hidden office costs nothing.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { timer?.invalidate(); timer = nil } else { render(); schedule() }
    }

    // MARK: Frames

    /// Puts the frame for now on the layers: new ids get a layer, gone ids lose theirs, pictures change only when they differ.
    func render() {
        let now = Date().timeIntervalSince1970
        let frame = scene.frame(at: now, motion: motion)
        let scale = window?.backingScaleFactor ?? 2
        func snap(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        var seen = Set<String>()
        for (index, draw) in frame.draws.enumerated() {
            let layer: CALayer
            if let existing = layers[draw.id] { layer = existing } else {
                layer = CALayer()
                layer.magnificationFilter = .nearest
                layer.minificationFilter = .nearest
                content.addSublayer(layer)
                layers[draw.id] = layer
            }
            if pictures[draw.id] !== draw.image { layer.contents = draw.image; pictures[draw.id] = draw.image }
            let rect = CGRect(x: snap(draw.rect.minX), y: snap(draw.rect.minY), width: draw.rect.width, height: draw.rect.height)
            if layer.frame != rect { layer.frame = rect }
            if layer.opacity != Float(draw.alpha) { layer.opacity = Float(draw.alpha) }
            layer.zPosition = CGFloat(index + 1)
            seen.insert(draw.id)
        }
        for (id, layer) in layers where !seen.contains(id) {
            layer.removeFromSuperlayer(); layers[id] = nil; pictures[id] = nil
        }
        CATransaction.commit()
        last = frame
        empty.isHidden = !scene.sessions.isEmpty
        updateTag(now: now)
    }
    /// The next frame: soon while someone walks or a moment plays, then at the step of the slowest thing that still moves.
    private func schedule() {
        timer?.invalidate(); timer = nil
        // A hidden window keeps its view (orderOut), so check that it is on screen.
        guard window?.isVisible == true, motion else { return }
        let now = Date().timeIntervalSince1970
        let clock = scene.clock(busyUntil: busyUntil, motion: true, now: now)
        let delay = now < clock.fastUntil ? 1.0 / 30 : clock.step
        let next = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.render(); self?.schedule() }
        // Common modes: people keep walking while a menu is open or the window is dragged.
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    // MARK: Pointer

    private func figure(at point: CGPoint) -> OfficeFigure? {
        // The figure in front wins: the one lower in the room.
        last.figures.filter { $0.hitRect.contains(point) }.max { $0.center.y < $1.center.y }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let figure = figure(at: point) { pressed = figure.id } else { window?.performDrag(with: event) }
    }
    override func mouseUp(with event: NSEvent) {
        guard let id = pressed else { return }
        pressed = nil
        let point = convert(event.locationInWindow, from: nil)
        guard let figure = figure(at: point), figure.id == id else { return }
        flash(figure)
        open(figure.session)
    }
    override func mouseMoved(with event: NSEvent) {
        let id = figure(at: convert(event.locationInWindow, from: nil))?.id
        guard id != hovered else { return }
        hovered = id
        updateTag(now: Date().timeIntervalSince1970)
    }
    override func mouseExited(with event: NSEvent) {
        hovered = nil
        updateTag(now: Date().timeIntervalSince1970)
    }
    /// A white frame for a moment confirms the click while the Claude app or the terminal comes forward.
    private func flash(_ figure: OfficeFigure) {
        let ring = CALayer()
        ring.frame = figure.hitRect
        ring.borderColor = PixelCanvas.color(0xE6E8EB)
        ring.borderWidth = 1.5
        ring.cornerRadius = 3
        ring.zPosition = 100_000
        CATransaction.begin(); CATransaction.setDisableActions(true)
        content.addSublayer(ring)
        CATransaction.commit()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { ring.removeFromSuperlayer() }
    }
    /// The name tag over the person under the pointer; it follows a walking person and stays inside the window.
    private func updateTag(now: TimeInterval) {
        guard let id = hovered, let figure = last.figures.first(where: { $0.id == id && !$0.helper }) else { tagBox.isHidden = true; return }
        tagText.stringValue = scene.tag(figure, now: now)
        let size = tagText.fittingSize
        let box = CGSize(width: ceil(size.width) + 10, height: ceil(size.height) + 6)
        var x = figure.center.x - box.width / 2
        x = min(max(x, 4), bounds.width - box.width - 4)
        var y = figure.hitRect.minY - box.height - 2
        if y < 4 { y = figure.hitRect.maxY + 2 }
        tagBox.frame = NSRect(x: x, y: y, width: box.width, height: box.height)
        tagText.frame = NSRect(x: 5, y: 3, width: ceil(size.width), height: ceil(size.height))
        tagBox.isHidden = false
    }

    // MARK: Menu and VoiceOver

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let seen = NSMenuItem(title: "Mark All as Seen", action: #selector(menuMarkAllSeen), keyEquivalent: "")
        seen.target = self
        seen.isEnabled = scene.sessions.contains { $0.unseen != nil }
        menu.autoenablesItems = false
        menu.addItem(seen)
        let hideItem = NSMenuItem(title: "Hide Office", action: #selector(menuHide), keyEquivalent: "")
        hideItem.target = self
        menu.addItem(hideItem)
        return menu
    }
    @objc private func menuMarkAllSeen() { markAllSeen() }
    @objc private func menuHide() { hide() }

    /// One button per employee, with what the Sessions tile says and where the person is; pressing it opens the session.
    override func accessibilityChildren() -> [Any]? {
        let now = Date().timeIntervalSince1970
        var children: [Any] = last.figures.filter { !$0.helper }.map { figure in
            let element = OfficeFigureElement()
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(scene.spoken(figure, now: now))
            element.setAccessibilityParent(self)
            element.setAccessibilityFrame(NSAccessibility.screenRect(fromView: self, rect: figure.hitRect))
            let session = figure.session
            element.press = { [weak self] in self?.open(session) }
            return element
        }
        if !empty.isHidden { children.append(empty) }
        return children
    }
}

/// A person for VoiceOver.
final class OfficeFigureElement: NSAccessibilityElement {
    var press: () -> Void = {}
    override func accessibilityPerformPress() -> Bool { press(); return true }
}
