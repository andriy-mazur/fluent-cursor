import CoreGraphics
import Foundation

extension CGRect {
    func oriented(_ stacked: Bool) -> CGRect {
        stacked ? CGRect(x: minY, y: minX, width: height, height: width) : self
    }
}
extension CGPoint {
    func oriented(_ stacked: Bool) -> CGPoint { stacked ? CGPoint(x: y, y: x) : self }
}

enum Percentage {
    static func measured(_ fraction: CGFloat) -> CGFloat {
        (max(0, min(1, fraction)) * 100_000).rounded() / 1000
    }

    static func display(_ value: CGFloat) -> String {
        Double(value).formatted(.number.locale(Locale(identifier: "en_US_POSIX"))
            .grouping(.never).precision(.fractionLength(0...3)))
    }
}

struct Config: Codable {
    enum Direction: String, Codable, CaseIterable {
        case both, off, forward, reverse
        func allows(_ forward: Bool) -> Bool {
            self == .both || self == (forward ? .forward : .reverse)
        }
    }
    struct Link: Codable {
        let left: String
        let right: String
        var leftPercent: [CGFloat]? = nil
        var rightPercent: [CGFloat]? = nil

        // For a stacked link the first display is above the second.
        var stacked: Bool? = nil
        var direction: Direction? = nil
        var vertical: Bool { stacked == true }
        var mode: Direction { direction ?? .both }
        var symbol: String {
            switch mode {
            case .both: return vertical ? "↕" : "↔"
            case .off: return "×"
            case .forward: return vertical ? "↓" : "→"
            case .reverse: return vertical ? "↑" : "←"
            }
        }

        func rows(in screen: CGRect, leftSide: Bool) throws -> ClosedRange<CGFloat> {
            let limits = (leftSide ? leftPercent : rightPercent) ?? [0, 100]
            let field = leftSide ? "leftPercent" : "rightPercent"
            guard limits.count == 2, limits.allSatisfy({ $0.isFinite && (0...100).contains($0) }),
                  limits[0] < limits[1] else {
                throw Failure("\(field) must contain two increasing numbers from 0 to 100")
            }
            let rows = limits.map { screen.minY + (($0 / 100) * (screen.height - 1)).rounded() }
            guard rows[1] > rows[0] else { throw Failure("\(field) endpoints round to the same screen coordinate") }
            return rows[0]...rows[1]
        }
    }
    let links: [Link]
    var name: String? = nil

    var profileName: String? {
        guard let name else { return nil }
        let trimmed = name.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // On reconfiguration keep already validated pairs that still share a border.
    func available(on screens: [(String, CGRect)]) -> Config {
        Config(links: links.filter { link in
            (try? Layout(config: Config(links: [link]), screens: screens)) != nil
        }, name: name)
    }
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
}

struct Layout {
    static func adjacent(_ left: CGRect, _ right: CGRect) -> Bool {
        left.maxX == right.minX && max(left.minY, right.minY) < min(left.maxY, right.maxY)
    }

    // Transpose stacked displays once so both axes use the same mapping.
    private struct Route {
        let source: CGRect
        let target: CGRect
        let from: ClosedRange<CGFloat>
        let to: ClosedRange<CGFloat>
        let allowed: Bool

        func distance(_ row: CGFloat) -> CGFloat {
            max(0, from.lowerBound - row, row - from.upperBound)
        }

        func map(_ point: CGPoint, forward: Bool) -> CGPoint {
            let fraction = (point.y - from.lowerBound) / (from.upperBound - from.lowerBound)
            let y = to.lowerBound + fraction * (to.upperBound - to.lowerBound)
            let x = forward ? max(target.minX + 3, point.x) : min(target.maxX - 3, point.x)
            return CGPoint(x: min(target.maxX - 1, max(target.minX, x)),
                           y: min(to.upperBound, max(to.lowerBound, y.rounded())))
        }
    }

    private struct Edge {
        let stacked: Bool
        let forward: Bool
        let source: CGRect
        var routes: [Route] = []

        func destination(_ previous: CGPoint, _ current: CGPoint, _ motion: CGVector?) -> CGPoint? {
            let start = previous.oriented(stacked)
            guard source.contains(start) else { return nil }
            let point = current.oriented(stacked)
            let dx = point.x - start.x
            let push = (stacked ? motion?.dy : motion?.dx) ?? dx
            let direction = dx == 0 ? push : dx
            guard direction != 0, (direction > 0) == forward else { return nil }
            let native = routes.first { $0.target.contains(point) }
            if native == nil {
                let atLimit = forward ? point.x >= source.maxX - 1 : point.x == source.minX
                let tangent = (stacked ? motion?.dx : motion?.dy) ?? (point.y - start.y)
                guard source.contains(point), atLimit, push != 0, (push > 0) == forward,
                      abs(push) >= abs(tangent),
                      !routes.contains(where: { point.y >= $0.target.minY && point.y < $0.target.maxY })
                else { return nil }
            }

            // Prefer the physical overlap. In a gap use the closest enabled
            // endpoint, even when macOS crossed into a different display.
            var best: Route?
            var distance = CGFloat.infinity
            for route in routes where route.allowed {
                let d = route.distance(point.y)
                if d < distance || (d == distance && route.target == native?.target) {
                    best = route
                    distance = d
                }
            }
            if let best { return best.map(point, forward: forward).oriented(stacked) }
            guard native != nil else { return nil }
            // A passive listener can only correct a crossing after macOS made it.
            return CGPoint(x: forward ? source.maxX - 1 : source.minX,
                           y: min(source.maxY - 1, max(source.minY, point.y))).oriented(stacked)
        }
    }

    private let edges: [Edge]

    init(config: Config, screens: [Screen]) throws {
        func frame(_ name: String) throws -> CGRect {
            let matches = screens.filter { $0.0 == name }
            guard matches.count == 1, let rect = matches.first?.1,
                  rect.width > 4, rect.height > 4 else {
                throw Failure("Expected exactly one usable display named \(name)")
            }
            return rect
        }
        guard !config.links.isEmpty else { throw Failure("No links configured") }
        var edges = [Edge]()
        var pairs = Set<[String]>()
        for link in config.links {
            let a = try frame(link.left).oriented(link.vertical)
            let b = try frame(link.right).oriented(link.vertical)
            guard Self.adjacent(a, b), pairs.insert([link.left, link.right]).inserted else {
                throw Failure("Check adjacency, order and duplicate pairs for \(link.left) → \(link.right)")
            }
            let first = try link.rows(in: a, leftSide: true)
            let second = try link.rows(in: b, leftSide: false)
            for forward in [true, false] {
                let route = Route(source: forward ? a : b, target: forward ? b : a,
                                  from: forward ? first : second, to: forward ? second : first,
                                  allowed: link.mode.allows(forward))
                if let i = edges.firstIndex(where: {
                    $0.source == route.source && $0.forward == forward && $0.stacked == link.vertical
                }) {
                    edges[i].routes.append(route)
                } else {
                    edges.append(Edge(stacked: link.vertical, forward: forward,
                                      source: route.source, routes: [route]))
                }
            }
        }
        self.edges = edges
    }

    func destination(from previous: CGPoint, to current: CGPoint, motion: CGVector? = nil) -> CGPoint? {
        for edge in edges {
            if let point = edge.destination(previous, current, motion) { return point }
        }
        return nil
    }
}

// All updates are serialized on the main run loop.
struct Tracker {
    private var layout: Layout?
    private var previous: CGPoint?
    private var ignoreThrough: UInt64 = 0

    mutating func suspend() {
        layout = nil
        previous = nil
    }

    mutating func configure(_ config: Config, screens: [(String, CGRect)]) throws {
        suspend()
        layout = try Layout(config: config, screens: screens)
    }

    mutating func reset(at point: CGPoint, timestamp: UInt64) {
        previous = point
        ignoreThrough = timestamp
    }

    mutating func sample(_ point: CGPoint, motion: CGVector?, timestamp: UInt64,
                         type: CGEventType = .mouseMoved) -> CGPoint? {
        guard let layout, timestamp > ignoreThrough else { return nil }
        let last = previous
        previous = point
        guard let last, type == .mouseMoved || (type == .leftMouseDragged && motion != nil) else { return nil }
        return layout.destination(from: last, to: point, motion: motion)
    }
}
