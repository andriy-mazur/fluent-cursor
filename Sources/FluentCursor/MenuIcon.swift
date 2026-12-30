import AppKit

enum MenuIcon: String, CaseIterable {
    case color = "Color"
    case monochrome = "Monochrome"

    static let preference = "MenuBarIcon"
    static let showName = "ShowMenuBarName"

    static var selected: MenuIcon {
        get { UserDefaults.standard.string(forKey: preference).flatMap(MenuIcon.init) ?? .color }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: preference) }
    }

    func image() -> NSImage {
        let image = NSImage(size: NSSize(width: 27, height: 20), flipped: true) { rect in
            let dark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            self.draw(in: rect, dark: dark)
            return true
        }
        image.isTemplate = self == .monochrome
        image.accessibilityDescription = "Fluent Cursor"
        return image
    }

    // Coordinates are measured from the top left, as in the original 32 × 24 mark.
    func draw(in canvas: CGRect, dark: Bool) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: canvas.minX, y: canvas.minY)
        context.scaleBy(x: canvas.width / 32, y: canvas.height / 24)
        func color(_ rgb: Int) -> NSColor {
            NSColor(srgbRed: CGFloat(rgb >> 16) / 255,
                    green: CGFloat((rgb >> 8) & 255) / 255,
                    blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
        func outline(_ rect: CGRect, rgb: Int) {
            context.addPath(CGPath(roundedRect: rect, cornerWidth: 1.85, cornerHeight: 1.85, transform: nil))
            context.setLineWidth(1.95)
            context.setStrokeColor((self == .monochrome ? NSColor.black : color(rgb)).cgColor)
            context.strokePath()
        }
        outline(CGRect(x: 1.25, y: 7.6, width: 22.4, height: 12.6), rgb: dark ? 0x60A0FF : 0x2B63E7)
        outline(CGRect(x: 18.75, y: 1.4, width: 11.925, height: 21.2), rgb: dark ? 0x43E5C4 : 0x03957D)
    }
}
