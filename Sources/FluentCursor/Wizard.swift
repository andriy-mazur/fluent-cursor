import AppKit

private final class GuidePanel: NSPanel {
    // A guide must reach the actual screen edge, including the menu bar area.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { true }
    override var worksWhenModal: Bool { get { true } set {} }
    override func cancelOperation(_ sender: Any?) { NSApp.abortModal() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { NSApp.abortModal() }
        else if event.keyCode == 51 { (contentView as? GuideView)?.wizard.back() }
        else { super.keyDown(with: event) }
    }
}

final class GuideView: NSView {
    unowned let wizard: Wizard
    let left: Bool
    override var isFlipped: Bool { true }
    init(_ wizard: Wizard, left: Bool, size: CGSize) {
        self.wizard = wizard
        self.left = left
        super.init(frame: CGRect(origin: .zero, size: size))
    }
    required init?(coder: NSCoder) { nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    var card: CGRect {
        let width = min(530, bounds.width - 40)
        // Keep the shared edge clear for precise alignment at any height.
        return CGRect(x: left ? bounds.width * 0.10 : bounds.width * 0.90 - width,
                      y: (bounds.height - 260) / 2, width: width, height: 260)
    }
    var cancelRect: CGRect { CGRect(x: card.minX + 24, y: card.maxY - 56, width: 108, height: 34) }
    var backRect: CGRect { CGRect(x: cancelRect.maxX + 10, y: cancelRect.minY, width: 76, height: 34) }

    var swapRect: CGRect { cancelRect.offsetBy(dx: 218, dy: 0).insetBy(dx: -8, dy: 0) }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if cancelRect.contains(point) { NSApp.abortModal(); return }
        if backRect.contains(point) && !wizard.state.marks.isEmpty { wizard.back(); return }
        guard event.clickCount == 1, bounds.contains(point) else { return }
        if swapRect.contains(point) { wizard.swap(); return }
        guard wizard.side == left else { return }
        let vertical = wizard.state.pair.vertical
        wizard.pick(left: left, y: vertical ? point.x : point.y, height: vertical ? bounds.width : bounds.height)
    }
    override func rightMouseDown(with event: NSEvent) { wizard.back() }

    override func draw(_ dirtyRect: NSRect) {
        let state = wizard.state
        guard !state.complete else { return }
        let gold = NSColor(srgbRed: 1, green: 0.83, blue: 0.22, alpha: 1)
        let mint = NSColor(srgbRed: 0.35, green: 0.93, blue: 0.78, alpha: 1)
        let muted = NSColor(white: 0.79, alpha: 1)
        let moving = wizard.side == left
        let color = moving ? mint : gold
        let other = left ? state.pair.right : state.pair.left
        let vertical = state.pair.vertical
        let edge = vertical ? (state.bottom ? "right" : "left") : (state.bottom ? "bottom" : "top")
        let name = left ? state.pair.left : state.pair.right
        let limit = (vertical ? bounds.width : bounds.height) - 1
        let row = moving ? min(limit, max(0, wizard.row)) : (state.bottom ? limit : 0)
        let y = max(0, min(limit - 2, row - 1))
        NSColor(srgbRed: 0.025, green: 0.045, blue: 0.08, alpha: 0.84).setFill()
        dirtyRect.fill()
        func rule(_ y: CGFloat, _ color: NSColor, _ h: CGFloat) {
            color.setFill()
            NSRect(x: 0, y: y, width: vertical ? bounds.height : bounds.width, height: h).oriented(vertical).fill()
        }
        if state.bottom, let first = state.marks.last {
            rule((left ? first.left : first.right) * limit / 100, mint.withAlphaComponent(0.5), 2)
        }
        if moving {
            rule(y - 4, .black, 11)
            rule(y - 1, mint, 5)
        } else {
            // The OUTER boundary of this strip is the physical reference.
            // Extend the top guide below the menu bar without moving its reference edge.
            let topEdge = !vertical && !state.bottom
            let thickness: CGFloat = topEdge ? 48 : 20
            rule(state.bottom ? limit + 1 - thickness - 6 : 0, .black, thickness + 6)
            rule(state.bottom ? limit + 1 - thickness : 0, gold, thickness)
            let badge = CGRect(x: (vertical ? state.bottom : left) ? bounds.width - 360 : 40,
                               y: (vertical ? left : state.bottom) ? bounds.height - 100 : (topEdge ? 68 : 40), width: 320, height: 50)
            gold.setFill()
            NSBezierPath(roundedRect: badge, xRadius: 10, yRadius: 10).fill()
            let title = vertical ? (state.bottom ? "▶   RIGHT EDGE" : "◀   LEFT EDGE")
                                 : (state.bottom ? "▼   BOTTOM EDGE" : "▲   TOP EDGE")
            (title as NSString).draw(at: CGPoint(x: badge.minX + 22, y: badge.minY + 9),
                                     withAttributes: [.font: NSFont.boldSystemFont(ofSize: 24),
                                                       .foregroundColor: NSColor.black])
        }
        color.setFill()
        NSRect(x: left ? (vertical ? bounds.height : bounds.width) - 14 : 0, y: y - 6, width: 14, height: 15).oriented(vertical).fill()

        func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ ink: NSColor,
                   _ weight: NSFont.Weight = .regular, width: CGFloat? = nil, height: CGFloat = 34) {
            let rect = CGRect(x: x, y: y, width: width ?? card.width - 48, height: height)
            (text as NSString).draw(in: rect, withAttributes: [
                .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: ink])
        }
        let box = NSBezierPath(roundedRect: card, xRadius: 18, yRadius: 18)
        NSColor(srgbRed: 0.07, green: 0.10, blue: 0.16, alpha: 1).setFill()
        box.fill()
        NSColor(white: 1, alpha: 0.2).setStroke()
        box.stroke()
        let x = card.minX + 24, top = card.minY
        label("FLUENT CURSOR    /    PAIR \(state.pairIndex+1) OF \(state.enabled.count)    /    STEP \(state.bottom ? 2 : 1) OF 2",
              x, top+22, 13, color, .bold)
        label(name, x, top+49, 24, .white, .semibold)
        label(moving ? "Match the \(edge) of \(other)" : "Reference  ·  \(edge.capitalized) edge",
              x, top+87, 19, color, .semibold)
        let instruction = moving
            ? "Line up the green line with the outer edge of the yellow strip on \(other). Click on this display to confirm."
            : "Move the green line on \(other) to the \(edge) edge of this display. Use Swap sides to switch the guides."
        label(wizard.message ?? instruction, x, top+121, 16, wizard.message == nil ? muted : .systemOrange, height: 75)
        for (rect, title) in [(cancelRect, "Cancel  Esc"), (backRect, "Back"), (swapRect, "Swap sides")] {
            if rect == backRect && state.marks.isEmpty { continue }
            NSColor(white: 1, alpha: 0.1).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8).fill()
            label(title, rect.minX + 14, rect.minY + 8, 14, .white, .medium, width: 98)
        }
        label(String(format: "%.2f%%", 100 * row / limit), card.maxX - 100, top+210, 16, color, .medium, width: 95)
    }
}

final class Wizard {
    var state: Calibration
    let url: URL
    let baseline: Data
    var side = true
    var row: CGFloat = 0
    var message: String?
    private var panels = [GuidePanel]()
    private var stale = false
    private(set) var didSave = false

    init(_ config: Config, _ screens: [Screen], _ url: URL, _ data: Data) {
        state = Calibration(original: config, screens: screens)
        self.url = url
        baseline = data
    }

    func swap() {
        side.toggle()
        report("Swapped guides · yellow on \(side ? state.pair.right : state.pair.left)")
        message = nil
        startRow()
        redraw()
    }

    private func startRow() {
        let limits = (side ? state.pair.leftPercent : state.pair.rightPercent) ?? [0, 100]
        let height = panels[side ? 0 : 1].frame.oriented(state.pair.vertical).height
        row = (height - 1) * limits[state.bottom ? 1 : 0] / 100
    }

    func pick(left: Bool, y: CGFloat, height: CGFloat) {
        do {
            try state.record(.init(onLeft: left, bottom: state.bottom, row: y, height: height))
            message = nil
            NSApp.stopModal()
        } catch {
            message = String(describing: error)
            redraw()
        }
    }
    func back() {
        guard !state.marks.isEmpty else { return }
        state.back()
        message = nil
        NSApp.stopModal()
    }

    private func redraw() {
        for panel in panels {
            panel.contentView?.needsDisplay = true
            panel.displayIfNeeded()
        }
    }

    private func followPointer() {
        let cursor = NSEvent.mouseLocation
        guard panels.count == 2 else { return }
        let panel = panels[side ? 0 : 1]
        guard panel.frame.contains(cursor) else { return }
        let newRow = (state.pair.vertical ? cursor.x - panel.frame.minX : panel.frame.maxY - cursor.y).rounded()
        guard row != newRow else { return }
        row = newRow
        panel.contentView?.needsDisplay = true
    }

    private func measure() throws -> Bool {
        defer {
            for panel in panels { panel.orderOut(nil) }
            panels.removeAll()
        }
        side = state.adjustLeft
        for name in [state.pair.left, state.pair.right] {
            guard let bounds = state.screens.first(where: { $0.0 == name })?.1,
                  let screen = NSScreen.screens.first(where: {
                      guard let id = $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 else { return false }
                      return CGDisplayBounds(id) == bounds
                  }) else { throw Failure("Display not available") }
            let panel = GuidePanel(contentRect: screen.frame, styleMask: .borderless,
                                   backing: .buffered, defer: false)
            panel.setFrame(screen.frame, display: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.contentView = GuideView(self, left: panels.isEmpty, size: screen.frame.size)
            panels.append(panel)
            panel.orderFrontRegardless()
        }
        startRow()
        followPointer()
        redraw()
        let edge = state.pair.vertical ? (state.bottom ? "right" : "left") : (state.bottom ? "bottom" : "top")
        report("Calibration \(edge) · green on \(side ? state.pair.left : state.pair.right) · yellow on \(side ? state.pair.right : state.pair.left)")
        let timer = Timer(timeInterval: 1.0/60, repeats: true) { [weak self] _ in self?.followPointer() }
        RunLoop.main.add(timer, forMode: .modalPanel)
        defer { timer.invalidate() }
        return NSApp.runModal(for: panels[side ? 0 : 1]) != .abort
    }

    func run(temporary: Bool = false) throws {
        let app = NSApplication.shared
        if !app.isRunning {
            app.setActivationPolicy(.accessory)
            app.finishLaunching()
        }
        app.activate(ignoringOtherApps: true)
        let editor = DisplayMap(screens: state.screens, profile: state.original)
        guard !editor.links.isEmpty else { throw Failure("No neighboring displays found.") }
        let choice = editor.present()
        guard choice == .OK || choice == .alertFirstButtonReturn else { return }
        state = Calibration(original: Config(links: editor.links, name: state.original.profileName), screens: state.screens)
        _ = try Layout(config: state.original, screens: state.screens)
        if choice == .OK {
            try state.save(to: url, baseline: baseline, current: displays(), transitionsOnly: true)
            didSave = true
            return
        }
        guard state.matches(displays()) else { throw Failure("Displays changed. Restart calibration.") }
        var pending: Timer?
        let observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            pending?.invalidate()
            guard let self, !self.state.matches(displays()) else { return }
            let timer = Timer(timeInterval: 0.5, repeats: false) { [weak self] _ in
                guard let self, !self.state.matches(displays()) else { return }
                self.stale = true
                NSApp.abortModal()
            }
            pending = timer
            RunLoop.main.add(timer, forMode: .modalPanel)
        }
        defer { pending?.invalidate(); NotificationCenter.default.removeObserver(observer) }
        while !stale {
            if !state.complete {
                guard try measure() else { break }
                continue
            }
            let result = try state.result()
            let review = NSAlert()
            review.messageText = "Save calibration?"
            func range(_ values: [CGFloat]?) -> String {
                guard let v = values else { return "" }
                return "\(Percentage.display(v[0]))–\(Percentage.display(v[1]))%"
            }
            let note = temporary ? "Your saved profile will stay unchanged. Use Return to Saved Profile or restart Fluent Cursor to switch back." :
                "Profile: \(result.profileName ?? url.lastPathComponent)\nThe previous profile will be backed up."
            review.informativeText = result.links.map { link -> String in
                if link.mode == .off { return "\(link.left) × \(link.right)   ·   Off" }
                return "\(link.left)  \(range(link.leftPercent))   \(link.symbol)   \(link.right)  \(range(link.rightPercent))"
            }.joined(separator: "\n\n") + "\n\n" + note
            review.addButton(withTitle: "Save calibration")
            review.addButton(withTitle: "Back")
            review.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
            switch review.runModal() {
            case .alertFirstButtonReturn:
                try state.save(to: url, baseline: baseline, current: displays())
                didSave = true
                report("Calibration saved to \(url.path)")
                return
            case .alertSecondButtonReturn: state.back(); continue
            default: break
            }
            break
        }
        if stale { throw Failure("The display layout changed. No settings were saved. Restart calibration.") }
        report("Calibration cancelled.")
    }
}
