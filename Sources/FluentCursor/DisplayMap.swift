import AppKit

private final class MapPanel: NSPanel {
    override func cancelOperation(_ sender: Any?) { NSApp.abortModal() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { NSApp.abortModal() } else { super.keyDown(with: event) }
    }
}

// A panel can draw its default button in gray even with a blue bezel.
private final class CalibrateButton: NSButton {
    override func draw(_ dirtyRect: NSRect) {
        guard isEnabled else { super.draw(dirtyRect); return }
        let pill = bounds.insetBy(dx: 0, dy: 4)
        let blue = NSColor(srgbRed: 0.0, green: 0.39, blue: 0.84, alpha: 1)
        (isHighlighted ? blue.shadow(withLevel: 0.22) ?? blue : blue).setFill()
        NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
        let label = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.white
        ])
        let size = label.size()
        label.draw(at: CGPoint(x: pill.midX - size.width / 2, y: pill.midY - size.height / 2))
    }
}

final class DisplayMap: NSView {
    let screens: [Screen]
    private let savedLinks: [Config.Link]
    private var draft: [Config.Link]
    private let customize = NSButton(checkboxWithTitle: "Customize how the mouse pointer moves between displays", target: nil, action: nil)
    private var editing: Bool { customize.state == .on }
    var links: [Config.Link] { editing ? draft : savedLinks }
    private let diagram = CGRect(x: 26, y: 89, width: 808, height: 328)
    private let next = CalibrateButton()
    private let save = NSButton()
    private var arrows = [NSButton]()
    private var boxes = [String: CGRect]()
    override var isFlipped: Bool { true }

    init(screens: [Screen], profile: Config) {
        self.screens = screens
        savedLinks = suggestedLinks(screens).map { pair in
            profile.links.first { $0.left == pair.left && $0.right == pair.right &&
                $0.vertical == pair.vertical } ?? pair
        }
        draft = savedLinks
        super.init(frame: CGRect(x: 0, y: 0, width: 860, height: 559))
        customize.frame = CGRect(x: 26, y: 430, width: 780, height: 24)
        customize.target = self
        customize.action = #selector(toggleEditing)
        addSubview(customize)
        appearance = NSAppearance(named: .darkAqua)
        let union = screens.reduce(CGRect.null) { $0.union($1.1) }
        let scale = min((diagram.width - 34) / union.width, (diagram.height - 28) / union.height)
        for (name, rect) in screens {
            boxes[name] = CGRect(x: diagram.midX + (rect.minX - union.midX) * scale,
                                 y: diagram.midY + (rect.minY - union.midY) * scale,
                                 width: rect.width * scale, height: rect.height * scale)
        }
        for (i, link) in links.enumerated() {
            guard let a = boxes[link.left], let b = boxes[link.right] else { continue }
            let x = link.vertical ? (max(a.minX, b.minX) + min(a.maxX, b.maxX)) / 2 : a.maxX
            let y = link.vertical ? a.maxY : (max(a.minY, b.minY) + min(a.maxY, b.maxY)) / 2
            let button = NSButton(frame: CGRect(x: x - 25, y: y - 18, width: 50, height: 36))
            button.isBordered = false
            button.wantsLayer = true
            button.layer?.cornerRadius = 12
            button.tag = i
            button.target = self
            button.action = #selector(choose(_:))
            arrows.append(button)
            addSubview(button)
        }
        func add(_ button: NSButton, _ name: String, _ x: CGFloat, _ width: CGFloat, _ action: Selector) {
            button.frame = CGRect(x: x, y: 500, width: width, height: 36)
            button.bezelStyle = .rounded
            button.controlSize = .large
            button.title = name
            button.target = self
            button.action = action
            addSubview(button)
        }
        add(NSButton(), "Cancel", 19, 105, #selector(cancelMap))
        add(save, "Save Directions", 501, 163, #selector(saveMap))
        add(next, "Calibrate", 675, 165, #selector(calibrate))
        next.keyEquivalent = "\r"
        refresh()
    }
    required init?(coder: NSCoder) { nil }

    @objc private func toggleEditing() { refresh() }

    private func refresh() {
        save.isHidden = !editing || draft.map(\.mode) == savedLinks.map(\.mode)
        for button in arrows {
            button.isEnabled = editing
            let link = links[button.tag]
            let color: NSColor = link.mode == .off ? .systemRed :
                (link.mode == .both ? .systemMint : .systemYellow)
            let background = NSColor(srgbRed: 0.07, green: 0.10, blue: 0.15, alpha: 1)
            button.layer?.borderWidth = editing ? 2 : 1.25
            button.layer?.borderColor = (editing ? background : NSColor(white: 0.49, alpha: 1)).cgColor
            button.layer?.backgroundColor = (editing ? color : background).cgColor
            button.attributedTitle = NSAttributedString(string: link.symbol, attributes: [
                .font: NSFont.systemFont(ofSize: 24, weight: editing ? .bold : .medium),
                .foregroundColor: editing ? NSColor.black : NSColor(white: 0.84, alpha: 1)])
            button.toolTip = "\(link.left)  \(link.symbol)  \(link.right)"
            button.setAccessibilityLabel(button.toolTip)
        }
        next.isEnabled = links.contains { $0.mode != .off }
        needsDisplay = true
    }

    @objc private func choose(_ sender: NSButton) {
        directionMenu(for: sender.tag).popUp(positioning: nil, at: NSPoint(x: 0, y: -3), in: sender)
    }

    func directionMenu(for index: Int) -> NSMenu {
        let pair = links[index]
        let menu = NSMenu()
        let names = ["Both directions", "Off", "\(pair.left) → \(pair.right)", "\(pair.right) → \(pair.left)"]
        for (i, mode) in Config.Direction.allCases.enumerated() {
            let item = menu.addItem(withTitle: names[i], action: #selector(selectDirection(_:)), keyEquivalent: "")
            item.state = mode == pair.mode ? .on : .off
            item.target = self
            item.tag = index
            item.representedObject = mode.rawValue
        }
        return menu
    }

    @objc func selectDirection(_ sender: NSMenuItem) {
        guard editing, let raw = sender.representedObject as? String,
              let mode = Config.Direction(rawValue: raw), links.indices.contains(sender.tag) else { return }
        draft[sender.tag].direction = mode == .both ? nil : mode
        refresh()
    }

    @objc private func cancelMap() { NSApp.abortModal() }
    @objc private func saveMap() { NSApp.stopModal(withCode: .OK) }
    @objc private func calibrate() { NSApp.stopModal(withCode: .alertFirstButtonReturn) }

    func present() -> NSApplication.ModalResponse {
        let panel = MapPanel(contentRect: bounds, styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "Fluent Cursor"
        panel.contentView = self
        panel.defaultButtonCell = next.cell as? NSButtonCell
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        defer { panel.orderOut(nil) }
        return NSApp.runModal(for: panel)
    }

    private var allReachable: Bool {
        let names = Set(links.flatMap { [$0.left, $0.right] })
        for start in names {
            var reached: Set<String> = [start]
            while reached.count < names.count {
                let old = reached.count
                for pair in links {
                    if pair.mode.allows(true), reached.contains(pair.left) { reached.insert(pair.right) }
                    if pair.mode.allows(false), reached.contains(pair.right) { reached.insert(pair.left) }
                }
                if reached.count == old { return false }
            }
        }
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        let white = NSColor(white: 0.97, alpha: 1)
        let muted = NSColor(white: 0.76, alpha: 1)
        func text(_ string: String, _ rect: CGRect, _ size: CGFloat, _ color: NSColor,
                  _ bold: Bool = false, center: Bool = false) {
            let style = NSMutableParagraphStyle()
            style.alignment = center ? .center : .left
            style.lineBreakMode = .byTruncatingMiddle
            (string as NSString).draw(in: rect, withAttributes: [
                .paragraphStyle: style, .foregroundColor: color,
                .font: NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)])
        }
        NSColor(srgbRed: 0.09, green: 0.11, blue: 0.15, alpha: 1).setFill()
        bounds.fill()
        text("Calibrate displays", CGRect(x: 28, y: 19, width: 770, height: 33), 24, white, true)
        let instruction = editing ? "Click an arrow to change how the pointer moves between those two displays." :
            "Click Calibrate, then line up the green and yellow guides on neighboring displays."
        text(instruction,
             CGRect(x: 29, y: 55, width: 805, height: 24), 15, muted)
        NSColor(srgbRed: 0.045, green: 0.06, blue: 0.09, alpha: 1).setFill()
        NSBezierPath(roundedRect: diagram, xRadius: 15, yRadius: 15).fill()
        for (name, screen) in screens {
            guard let frame = boxes[name] else { continue }
            let rect = frame.insetBy(dx: 4, dy: 4)
            let path = NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9)
            let main = screen.origin == .zero
            NSColor(srgbRed: 0.13, green: main ? 0.24 : 0.19, blue: main ? 0.35 : 0.26, alpha: 1).setFill()
            path.fill()
            (main ? NSColor.systemTeal : NSColor.systemGray).setStroke()
            path.lineWidth = 1.4
            path.stroke()
            if main {
                NSColor.systemTeal.setFill()
                NSBezierPath(roundedRect: CGRect(x: rect.midX - 18, y: rect.minY + 6, width: 36, height: 3),
                             xRadius: 1.5, yRadius: 1.5).fill()
            }
            let title = CGRect(x: rect.minX + 12, y: rect.midY - 19, width: rect.width - 24, height: 23)
            text(name, title, rect.width < 160 ? 13 : 15, white, true, center: true)
            text("\(Int(screen.width)) × \(Int(screen.height))", title.offsetBy(dx: 0, dy: 23),
                 12, muted, center: true)
        }
        let note: (String, String)
        if editing {
            note = ("Each arrow shows which way the mouse pointer can move across the shared edge of two displays.",
                    "A double arrow allows both directions. A single arrow allows one direction. A red × blocks both.")
        } else if savedLinks.contains(where: { $0.mode != .both }) {
            note = ("Your profile limits which way the mouse pointer can move across some display edges.",
                    "Leave this unchecked to keep your settings, or select it to review and change them.")
        } else {
            note = ("By default, the mouse pointer can cross the edge of one display onto the next and move back again.",
                    "This works best for most setups. Select this option only to allow one-way movement or block a shared edge.")
        }
        text(note.0, CGRect(x: 47, y: 455, width: 787, height: 19), 13, muted)
        text(note.1, CGRect(x: 47, y: 474, width: 787, height: 19), 13, muted)
        if !allReachable {
            text(next.isEnabled ? "Some displays may be unreachable. Pause to cross." : (editing ? "Enable a crossing to calibrate." : "Customize directions to enable a crossing." ), CGRect(x: 135, y: 510, width: 370, height: 24),
                 13, .systemYellow, true)
        }
    }
}
