import Foundation
import CoreGraphics

// Each observation fixes one end of the shared vertical interval.
// The other display is exactly at its top or bottom edge.
struct Calibration {
    struct Mark {
        let left: CGFloat
        let right: CGFloat

        init(onLeft: Bool, bottom: Bool, row: CGFloat, height: CGFloat) {
            let percent = Percentage.measured(row / max(1, height - 1))
            let edge: CGFloat = bottom ? 100 : 0
            left = onLeft ? percent : edge
            right = onLeft ? edge : percent
        }
    }

    let original: Config
    let screens: [Screen]
    private(set) var marks: [Mark] = []
    var pairIndex: Int { marks.count / 2 }
    var bottom: Bool { marks.count % 2 == 1 }
    var enabled: [Config.Link] { original.links.filter { $0.mode != .off } }
    var complete: Bool { pairIndex == enabled.count }
    var pair: Config.Link { enabled[pairIndex] }

    // Screen parameter notifications also occur without a geometry change.
    func matches(_ current: [Screen]) -> Bool {
        screens.count == current.count && screens.allSatisfy { name, rect in
            current.contains { $0.0 == name && $0.1 == rect }
        }
    }

    var adjustLeft: Bool {
        let left = pair.leftPercent ?? [0, 100]
        let right = pair.rightPercent ?? [0, 100]
        return bottom ? left[1] <= right[1] : left[0] >= right[0]
    }

    mutating func record(_ mark: Mark) throws {
        guard !complete else { throw Failure("All pairs are calibrated.") }
        if let top = marks.last, bottom {
            let candidate = measured(pair, top, mark)
            guard (try? Layout(config: Config(links: [candidate]), screens: screens)) != nil
            else { throw Failure(pair.vertical ? "The right edge must be farther right. Try again." : "The bottom must be below the top. Try again.") }
        }
        marks.append(mark)
    }

    mutating func back() { _ = marks.popLast() }

    private func measured(_ link: Config.Link, _ a: Mark, _ b: Mark) -> Config.Link {
        Config.Link(left: link.left, right: link.right,
                    leftPercent: [a.left, b.left], rightPercent: [a.right, b.right],
                    stacked: link.stacked, direction: link.direction)
    }

    func result() throws -> Config {
        guard complete else { throw Failure("Finish all pairs before saving.") }
        var i = 0
        let links = original.links.map { link in
            guard link.mode != .off else { return link }
            defer { i += 2 }
            return measured(link, marks[i], marks[i + 1])
        }
        let config = Config(links: links, name: original.profileName)
        _ = try Layout(config: config, screens: screens)
        return config
    }

    func save(to url: URL, baseline: Data, current: [Screen], transitionsOnly: Bool = false) throws {
        guard matches(current) else {
            throw Failure("Display layout changed. Restart calibration.")
        }
        guard try Data(contentsOf: url) == baseline else {
            throw Failure("Profile changed on disk. Restart calibration.")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let selected = try transitionsOnly ? original : result()
        _ = try Layout(config: selected, screens: screens)
        // Retain settings for displays that are unplugged during setup.
        let saved = try JSONDecoder().decode(Config.self, from: baseline)
        let names = Set(screens.map { $0.0 })
        let offline = saved.links.filter { !names.contains($0.left) || !names.contains($0.right) }
        let data = try encoder.encode(Config(links: selected.links + offline, name: selected.profileName)) + Data([10])
        let backup = url.appendingPathExtension("bak")
        try baseline.write(to: backup, options: .atomic)
        try data.write(to: url, options: .atomic)
    }
}
