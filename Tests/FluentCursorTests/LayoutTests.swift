import CoreGraphics
import Foundation

@main
struct LayoutTests {
    static func main() throws {
        let tests = LayoutTests()
        try tests.testClippedAndNativeCrossings()
        try tests.testEveryRowRoundTrips()
        try tests.testNoVerticalOrUnlinkedMovement()
        try tests.testChainAndInvalidConfigs()
        try tests.testMotion()
        try tests.testReconfiguration()
        try tests.testCrossings()
        try tests.testLeftDrag()
        try tests.testArkResize()
        try tests.testSetup()
        try tests.testOverlap()
        try tests.testRepeatedCrossings()
        try tests.testCalibration()
        try tests.testGuideStability()
        try tests.testPyramid()
        try tests.testSideBySidePermissions()
        try tests.testAutomaticProfiles()
        try tests.testPrecisionAndDirection()
        tests.testMouseAccess()
        tests.testMenuSummary()
        print("Passed 20 groups including 3008 round trips")
    }

    func testMenuSummary() {
        let url = URL(fileURLWithPath: "example.json")
        let unnamed = Profiles.Selection(url: url, config: Config(links: [pair]))
        precondition(unnamed.menuTitle == "Fluent Cursor")
        let named = Profiles.Selection(url: url, config: Config(links: [pair], name: "  Home office  "))
        precondition(named.menuTitle == "Fluent Cursor · Home office")
        precondition(Config(links: [], name: "  ").profileName == nil)
    }

    func testMouseAccess() {
        for listen in [false, true] {
            for post in [false, true] {
                let access = MouseAccess(listen: listen, post: post)
                let expected: MouseAccess.Step? = listen ? (post ? nil : .post) : .listen
                precondition(access.missing == expected)
                for step in [MouseAccess.Step.listen, .post] {
                    var requests = [MouseAccess.Step]()
                    access.request(step, listenRequest: { requests.append(.listen); return false },
                                   postRequest: { requests.append(.post); return false })
                    precondition(requests == (step == expected ? [step] : []))
                }
            }
        }
    }

    func rejects(_ config: Config, _ displays: [(String, CGRect)]) {
        precondition((try? Layout(config: config, screens: displays)) == nil)
    }
    let screens = [
        ("Ark", CGRect(x: 0, y: 0, width: 3200, height: 1800)),
        ("ASUS", CGRect(x: 3200, y: -650, width: 1692, height: 3008)),
        ("Third", CGRect(x: -1920, y: 100, width: 1920, height: 1080))
    ]
    let pair = Config.Link(left: "Ark", right: "ASUS")

    func testClippedAndNativeCrossings() throws {
        let layout = try Layout(config: Config(links: [pair]), screens: screens)
        for (y, expected) in [(-650, 0), (854, 900), (2357, 1799)] {
            precondition(layout.destination(from: CGPoint(x: 3210, y: y), to: CGPoint(x: (0..<1800).contains(y) ? 3199 : 3200, y: y)) == CGPoint(x: 3197, y: expected))
        }
        precondition(layout.destination(from: CGPoint(x: 3170, y: 900), to: CGPoint(x: 3230, y: 900)) == CGPoint(x: 3230, y: 854))
        precondition(layout.destination(from: CGPoint(x: 3210, y: 854), to: CGPoint(x: 3180, y: 854)) == CGPoint(x: 3180, y: 900))
    }

    func testEveryRowRoundTrips() throws {
        let layout = try Layout(config: Config(links: [pair]), screens: screens)
        for y in -650..<2358 {
            let left = layout.destination(from: CGPoint(x: 3210, y: y), to: CGPoint(x: (0..<1800).contains(y) ? 3199 : 3200, y: y))!
            precondition(screens[0].1.contains(left))
            let right = layout.destination(from: left, to: CGPoint(x: 3200, y: left.y))!
            precondition(screens[1].1.contains(right))
            precondition(abs(right.y - CGFloat(y)) <= 1)
        }
    }

    func testNoVerticalOrUnlinkedMovement() throws {
        let layout = try Layout(config: Config(links: [pair]), screens: screens)
        let start = CGPoint(x: 3200, y: -320)
        precondition(layout.destination(from: start, to: start) == nil)
        precondition(layout.destination(from: start, to: CGPoint(x: 3200, y: -300)) == nil)
        precondition(layout.destination(from: start, to: CGPoint(x: 3205, y: -320)) == nil)
        precondition(layout.destination(from: CGPoint(x: 10, y: 400), to: CGPoint(x: -5, y: 400)) == nil)
    }

    func testChainAndInvalidConfigs() throws {
        let link = Config.Link(left: "Third", right: "Ark")
        let layout = try Layout(config: Config(links: [link, pair]), screens: screens)
        precondition(layout.destination(from: CGPoint(x: 10, y: 900), to: CGPoint(x: -5, y: 900)) == CGPoint(x: -5, y: 640))
        for links in [[], [pair, pair], [.init(left: "Third", right: "ASUS")], [.init(left: "A", right: "B")]] {
            rejects(Config(links: links), screens)
        }
        rejects(Config(links: [pair]), screens + [screens[0]])
    }
    func testMotion() throws {
        var tracker = Tracker()
        try tracker.configure(Config(links: [pair]), screens: screens)
        let edge = CGPoint(x: 3200, y: -400)
        tracker.reset(at: edge, timestamp: 10)
        let push = CGVector(dx: -1, dy: 0)
        precondition(tracker.sample(edge, motion: nil, timestamp: 11) == nil)
        precondition(tracker.sample(edge, motion: .zero, timestamp: 12) == nil)
        precondition(tracker.sample(edge, motion: CGVector(dx: 1, dy: 0), timestamp: 13) == nil)
        precondition(tracker.sample(CGPoint(x: 3200, y: -399), motion: CGVector(dx: 0, dy: 1), timestamp: 14) == nil)
        precondition(tracker.sample(edge, motion: CGVector(dx: -1, dy: -3), timestamp: 15) == nil)
        precondition(tracker.sample(edge, motion: push, timestamp: 16, type: .rightMouseDragged) == nil)
        let landing = tracker.sample(edge, motion: push, timestamp: 17)!
        precondition(landing == CGPoint(x: 3197, y: 150))
        tracker.reset(at: landing, timestamp: 20)
        precondition(tracker.sample(edge, motion: push, timestamp: 18) == nil)
        precondition(tracker.sample(landing, motion: .zero, timestamp: 21) == nil)
        for x in 3197...3199 {
            precondition(tracker.sample(CGPoint(x: x, y: 150), motion: CGVector(dx: 1, dy: 0),
                                        timestamp: UInt64(x)) == nil)
        }
        let reverse = tracker.sample(CGPoint(x: 3200, y: 150), motion: CGVector(dx: 1, dy: 0), timestamp: 3200)
        precondition(reverse?.x == 3203)
    }

    func testReconfiguration() throws {
        var tracker = Tracker()
        let config = Config(links: [pair])
        try tracker.configure(config, screens: screens)
        let start = CGPoint(x: 3190, y: 900)
        let end = CGPoint(x: 3210, y: 900)
        tracker.reset(at: start, timestamp: 1)
        tracker.suspend()
        precondition(tracker.sample(end, motion: nil, timestamp: 2) == nil)
        do {
            try tracker.configure(config, screens: [screens[0]])
            preconditionFailure("missing display accepted")
        } catch is Failure {}
        precondition(tracker.sample(start, motion: nil, timestamp: 3) == nil)
        precondition(tracker.sample(end, motion: nil, timestamp: 4) == nil)
        let shifted = screens.reversed().map { ($0.0, $0.1.offsetBy(dx: -38, dy: 10)) }
        try tracker.configure(config, screens: shifted)
        precondition(tracker.sample(CGPoint(x: 3150, y: 910), motion: nil, timestamp: 5) == nil)
        let result = tracker.sample(CGPoint(x: 3170, y: 910), motion: nil, timestamp: 6)
        precondition(result == CGPoint(x: 3170, y: 864))
        rejects(config, [screens[0], ("ASUS", screens[1].1.offsetBy(dx: 38, dy: 0))])
    }

    func testCrossings() throws {
        let layout = try Layout(config: Config(links: [pair]), screens: screens)
        for (ark, asus) in [(0, -650), (900, 854), (1799, 2357)] {
            for step in [1, 100] {
                let from = CGPoint(x: 3200 - step, y: ark)
                let to = CGPoint(x: 3199 + step, y: ark)
                let right = layout.destination(from: from, to: to, motion: CGVector(dx: step, dy: 0))
                precondition(right == CGPoint(x: max(3203, 3199 + step), y: asus))
                let start = CGPoint(x: 3199 + step, y: asus)
                let stop = CGPoint(x: asus == 854 ? 3200 - step : 3200, y: asus)
                let left = layout.destination(from: start, to: stop, motion: CGVector(dx: -step, dy: 0))
                precondition(left == CGPoint(x: asus == 854 ? min(3197, 3200 - step) : 3197, y: ark))
            }
        }
        precondition(layout.destination(from: CGPoint(x: 3202, y: 600), to: CGPoint(x: 3200, y: 600)) == nil)
        precondition(layout.destination(from: CGPoint(x: 3198, y: 600), to: CGPoint(x: 3199, y: 600)) == nil)
    }

    func testLeftDrag() throws {
        var tracker = Tracker()
        try tracker.configure(Config(links: [pair]), screens: screens)
        let push = CGVector(dx: -1, dy: 0)
        for (y, arkY) in [(-650, 0), (-400, 150), (854, 900), (2200, 1705), (2357, 1799)] {
            let edge = CGPoint(x: 3200, y: y)
            tracker.reset(at: edge, timestamp: 1)
            precondition(tracker.sample(edge, motion: nil, timestamp: 2, type: .leftMouseDragged) == nil)
            precondition(tracker.sample(edge, motion: push, timestamp: 3, type: .otherMouseDragged) == nil)
            precondition(tracker.sample(edge, motion: .zero, timestamp: 4, type: .leftMouseDragged) == nil)
            let end = y == 854 ? CGPoint(x: 3199, y: y) : edge
            let landing = tracker.sample(end, motion: push, timestamp: 5, type: .leftMouseDragged)!
            precondition(landing == CGPoint(x: 3197, y: arkY))
            tracker.reset(at: landing, timestamp: 6)
            let back = tracker.sample(CGPoint(x: 3201, y: arkY), motion: CGVector(dx: 4, dy: 0),
                                      timestamp: 7, type: .leftMouseDragged)!
            precondition(abs(back.y - CGFloat(y)) <= 1 && back.x == 3203)
        }
    }

    func testArkResize() throws {
        var tracker = Tracker()
        let config = Config(links: [pair])
        try tracker.configure(config, screens: screens)
        tracker.reset(at: CGPoint(x: 3199, y: 900), timestamp: 1)
        let resized = [("Ark", CGRect(x: 0, y: 0, width: 3360, height: 1890)),
                       ("ASUS", CGRect(x: 3360, y: -650, width: 1692, height: 3008))]
        for _ in 0..<3 {
            tracker.suspend()
            try tracker.configure(config, screens: resized)
        }
        tracker.reset(at: CGPoint(x: 3199, y: 945), timestamp: 10)
        precondition(tracker.sample(CGPoint(x: 3201, y: 945), motion: nil, timestamp: 11) == nil)
        let center = tracker.sample(CGPoint(x: 3361, y: 945), motion: nil, timestamp: 12)
        precondition(center == CGPoint(x: 3363, y: 854))
        for (y, expected) in [(-650, 0), (2357, 1889)] {
            let edge = CGPoint(x: 3360, y: y)
            tracker.reset(at: edge, timestamp: 15)
            let result = tracker.sample(edge, motion: CGVector(dx: -2, dy: 0),
                                        timestamp: 16, type: .leftMouseDragged)
            precondition(result == CGPoint(x: 3357, y: expected))
        }
    }

    func testSetup() throws {
        let sorted = namedScreens(screens)
        let links = suggestedLinks(sorted)
        precondition(links.count == 2 && links[0].left == "Third" && links[1].right == "ASUS")
        let all = try selectedConfig("", links: links, screens: sorted)
        let remaining = all.available(on: Array(screens.prefix(2)))
        precondition(remaining.links.count == 1 && remaining.links[0].left == "Ark")
        precondition(all.available(on: []).links.isEmpty)
        precondition(all.available(on: sorted).links.count == 2)
        let only = try selectedConfig("2", links: links, screens: sorted)
        precondition(only.links.count == 1 && only.links[0].left == "Ark")
        for bad in ["1 1", "0", "3", "abc", ","] {
            precondition((try? selectedConfig(bad, links: links, screens: sorted)) == nil)
        }
        let same = namedScreens([("PA", screens[1].1), ("PA", screens[0].1)])
        precondition(same.map { $0.0 } == ["PA#1", "PA#2"])
        let both = try selectedConfig("", links: suggestedLinks(same), screens: same)
        let data = try JSONEncoder().encode(both)
        let saved = try JSONDecoder().decode(Config.self, from: data)
        _ = try Layout(config: saved, screens: same)
        rejects(saved, namedScreens([("PA", screens[1].1)]))
        precondition(suggestedLinks([screens[1], screens[2]]).isEmpty)
    }

    func testOverlap() throws {
        let displays = [("Dell", CGRect(x: -1920, y: -384, width: 1920, height: 1080)),
                        ("Ark", CGRect(x: 0, y: 0, width: 3360, height: 1890))]
        let link = Config.Link(left: "Dell", right: "Ark", leftPercent: [40, 100], rightPercent: [0, 30])
        let layout = try Layout(config: Config(links: [link]), screens: displays)
        for y in 48...695 {
            let dest = layout.destination(from: CGPoint(x: -8, y: y), to: CGPoint(x: 1, y: y))!
            precondition((0...567).contains(dest.y))
            let back = layout.destination(from: dest, to: CGPoint(x: -2, y: dest.y))!
            precondition(abs(back.y - CGFloat(y)) <= 1)
        }
        for (dell, ark) in [(48, 0), (372, 284), (695, 567)] {
            let dest = layout.destination(from: CGPoint(x: -8, y: dell), to: CGPoint(x: 1, y: dell))
            precondition(dest?.y == CGFloat(ark))
        }
        let low = layout.destination(from: CGPoint(x: 4, y: 1800), to: CGPoint(x: 0, y: 1800))
        let high = layout.destination(from: CGPoint(x: -5, y: -250), to: CGPoint(x: -1, y: -250))
        precondition(low?.y == 695 && high?.y == 0)
        for invalid: [CGFloat] in [[], [60], [100, 0], [-1, 40], [0, 101], [10, 10]] {
            var bad = link
            bad.leftPercent = invalid
            rejects(Config(links: [bad]), displays)
        }
    }

    func testRepeatedCrossings() throws {
        let displays = [("Left Display", CGRect(x: -1920, y: -384, width: 1920, height: 1080)),
                        ("Main Display", CGRect(x: 0, y: 0, width: 3360, height: 1890)),
                        ("Portrait Display", CGRect(x: 3360, y: -650, width: 1692, height: 3008))]
        let config = Config(links: [
            .init(left: "Left Display", right: "Main Display", leftPercent: [40, 100], rightPercent: [0, 30]),
            .init(left: "Main Display", right: "Portrait Display", rightPercent: [2.813, 98.594])
        ])
        let layout = try Layout(config: config, screens: displays)
        for (index, link) in config.links.enumerated() {
            let left = displays[index].1, right = displays[index + 1].1
            for forward in [true, false] {
                let source = forward ? left : right
                let target = forward ? right : left
                let rows = try link.rows(in: source, leftSide: forward)
                func cross(_ y: CGFloat, _ a: CGRect, _ b: CGRect) -> CGFloat {
                    let sign: CGFloat = a.minX < b.minX ? 1 : -1
                    let blocked = y < b.minY || y >= b.maxY
                    let x = right.minX
                    let end = blocked ? (sign > 0 ? x - 1 : x) : x + sign
                    return layout.destination(from: CGPoint(x: x - 4 * sign, y: y),
                                              to: CGPoint(x: end, y: y))!.y
                }
                for row in Int(source.minY)..<Int(source.maxY) {
                    let y = CGFloat(row)
                    let first = cross(cross(y, source, target), target, source)
                    precondition(abs(first - min(rows.upperBound, max(rows.lowerBound, y))) <= 1)
                    var current = first
                    for _ in 0..<99 {
                        current = cross(cross(current, source, target), target, source)
                        precondition(current == first, "Repeated crossing drift")
                    }
                }
            }
        }
        for type in [CGEventType.mouseMoved, .leftMouseDragged] {
            var tracker = Tracker()
            try tracker.configure(config, screens: displays)
            tracker.reset(at: CGPoint(x: 4, y: 1889), timestamp: 1)
            let bottom = tracker.sample(CGPoint(x: 0, y: 1889), motion: CGVector(dx: -4, dy: 0),
                                        timestamp: 2, type: type)!
            precondition(bottom == CGPoint(x: -3, y: 695))
            tracker.reset(at: bottom, timestamp: 3)
            let back = tracker.sample(CGPoint(x: 1, y: 695), motion: CGVector(dx: 4, dy: 0),
                                      timestamp: 4, type: type)
            precondition(back == CGPoint(x: 3, y: 567))
        }
    }

    func testCalibration() throws {
        let config = Config(links: [.init(left: "Third", right: "Ark"), pair], name: "Home")
        var state = Calibration(original: config, screens: screens)
        state.back()
        precondition((try? state.result()) == nil)
        try state.record(.init(onLeft: true, bottom: false, row: 400, height: 1001))
        do {
            try state.record(.init(onLeft: true, bottom: true, row: 100, height: 1001))
            preconditionFailure("Rejected bottom above top")
        } catch is Failure {}
        precondition(state.bottom)
        try state.record(.init(onLeft: false, bottom: true, row: 300, height: 1001))
        try state.record(.init(onLeft: false, bottom: false, row: 85, height: 3008))
        try state.record(.init(onLeft: false, bottom: true, row: 2900, height: 3008))
        state.back()
        precondition(state.pairIndex == 1 && state.bottom)
        try state.record(.init(onLeft: false, bottom: true, row: 2965, height: 3008))
        let result = try state.result()
        precondition(result.name == "Home")
        precondition(result.links[0].leftPercent == [40,100] && result.links[0].rightPercent == [0,30])
        precondition(result.links[1].leftPercent == [0,100])
        let rows = try result.links[1].rows(in: screens[1].1, leftSide: false)
        precondition(rows == -565...2315)
        let file = URL(fileURLWithPath: ".build/test-calibration.json")
        let baseline = try JSONEncoder().encode(config)
        try baseline.write(to: file)
        do {
            try state.save(to: file, baseline: baseline, current: [screens[0]])
            preconditionFailure("Layout changed")
        } catch is Failure {}
        let unchanged = try Data(contentsOf: file)
        precondition(unchanged == baseline)
        try state.save(to: file, baseline: baseline, current: screens)
        let backup = try Data(contentsOf: file.appendingPathExtension("bak"))
        let saved = try JSONDecoder().decode(Config.self, from: Data(contentsOf: file))
        precondition(backup == baseline && saved.links[0].leftPercent == [40,100])
        do {
            try state.save(to: file, baseline: baseline, current: screens)
            preconditionFailure("Stale file")
        } catch is Failure {}
    }

    func testGuideStability() throws {
        let config = Config(links: [
            .init(left: "Third", right: "Ark", leftPercent: [40, 100], rightPercent: [0, 30]),
            .init(left: "Ark", right: "ASUS", rightPercent: [2.813, 98.594])
        ])
        var state = Calibration(original: config, screens: screens)
        for (index, row) in [400, 300, 28, 986].enumerated() {
            precondition(state.adjustLeft == (index == 0))
            for _ in 0..<100 {
                precondition(state.matches(screens))
                precondition(state.matches(Array(screens.reversed())))
            }
            precondition(!state.matches(Array(screens.dropLast())))
            var moved = screens
            moved[0].1.origin.y += 1
            precondition(!state.matches(moved))
            try state.record(.init(onLeft: state.adjustLeft, bottom: state.bottom,
                                   row: CGFloat(row), height: 1001))
        }
        precondition(state.complete)
    }
    func testPyramid() throws {
        let screens: [Screen] = [
            ("Dell", CGRect(x: 500, y: -800, width: 1000, height: 800)),
            ("Ark", CGRect(x: 0, y: 0, width: 1000, height: 800)),
            ("ASUS", CGRect(x: 1000, y: 0, width: 1000, height: 800))
        ]
        var links = suggestedLinks(screens)
        precondition(links.count == 3)
        let index = links.firstIndex { $0.left == "Dell" && $0.right == "ASUS" }!
        let other = links.firstIndex { $0.left == "Dell" && $0.right == "Ark" }!
        precondition(links[index].vertical && links[index].leftPercent == [50, 100])
        for mode in Config.Direction.allCases {
            links[index].direction = mode
            let config = Config(links: links)
            let layout = try Layout(config: config, screens: screens)
            let down = layout.destination(from: CGPoint(x: 1300, y: -9), to: CGPoint(x: 1300, y: 17))!
            let up = layout.destination(from: CGPoint(x: 1300, y: 8), to: CGPoint(x: 1300, y: -12))!
            if mode.allows(true) {
                precondition(abs(down.x - 1300) <= 1 && down.y == 17)
            } else {
                precondition(down == CGPoint(x: 999, y: 17))
            }
            if mode.allows(false) {
                precondition(abs(up.x - 1300) <= 1 && up.y == -12)
            } else {
                precondition(up == CGPoint(x: 1300, y: 0))
            }
            precondition(layout.destination(from: CGPoint(x: 600, y: 0), to: CGPoint(x: 600, y: 0)) == nil)
            let clipped = layout.destination(from: CGPoint(x: 100, y: 0), to: CGPoint(x: 100, y: 0),
                                             motion: CGVector(dx: 0, dy: -5))
            precondition(clipped == CGPoint(x: 500, y: -3))
        }
        links[index].direction = .off
        let selected = Config(links: links)
        var calibration = Calibration(original: selected, screens: screens)
        precondition(calibration.enabled.count == 2)
        for _ in 0..<2 {
            try calibration.record(.init(onLeft: false, bottom: false, row: 0, height: 1000))
            try calibration.record(.init(onLeft: true, bottom: true, row: 800, height: 1000))
        }
        let measured = try calibration.result()
        precondition(measured.links[index].mode == .off && measured.links[index].leftPercent == [50,100])
        precondition(measured.links[other].vertical)
        let url = URL(fileURLWithPath: ".build/test-transitions.json")
        let baseline = try JSONEncoder().encode(Config(links: links + [.init(left: "Missing", right: "Ark")]))
        try baseline.write(to: url)
        try calibration.save(to: url, baseline: baseline, current: screens, transitionsOnly: true)
        let loaded = try JSONDecoder().decode(Config.self, from: Data(contentsOf: url))
        precondition(loaded.links.count == 4 && loaded.links[index].mode == .off)
        precondition(loaded.links[other].leftPercent == links[other].leftPercent)
        links[other].direction = .off
        let blocked = try Layout(config: Config(links: links), screens: screens)
        precondition(blocked.destination(from: CGPoint(x: 900, y: -2), to: CGPoint(x: 900, y: 50))
                     == CGPoint(x: 900, y: -1))
    }

    func testSideBySidePermissions() throws {
        var link = pair
        link.direction = .reverse
        var tracker = Tracker()
        try tracker.configure(Config(links: [link]), screens: screens)
        tracker.reset(at: CGPoint(x: 3180, y: 900), timestamp: 1)
        let held = tracker.sample(CGPoint(x: 3210, y: 900), motion: CGVector(dx: 30, dy: 0),
                                  timestamp: 2, type: .leftMouseDragged)
        precondition(held == CGPoint(x: 3199, y: 900))
        tracker.reset(at: CGPoint(x: 3200, y: -650), timestamp: 3)
        let allowed = tracker.sample(CGPoint(x: 3200, y: -650), motion: CGVector(dx: -1, dy: 0), timestamp: 4)
        precondition(allowed == CGPoint(x: 3197, y: 0))
        link.direction = .off
        let disabled = Calibration(original: Config(links: [link]), screens: screens)
        precondition(disabled.complete)
        let blocked = try Layout(config: disabled.result(), screens: screens)
        precondition(blocked.destination(from: CGPoint(x: 3200, y: -450), to: CGPoint(x: 3200, y: -450),
                                         motion: CGVector(dx: -4, dy: 0)) == nil)
    }
    func testAutomaticProfiles() throws {
        let root = URL(fileURLWithPath: ".build/profile-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let seed = root.appendingPathComponent("seed.json")
        let original = Config(links: [
            .init(left: "Third", right: "Ark", leftPercent: [40, 100], rightPercent: [0, 30]),
            .init(left: "Ark", right: "ASUS", rightPercent: [2, 98], direction: .reverse)
        ])
        let initial = try JSONEncoder().encode(original)
        try initial.write(to: seed)
        let folder = root.appendingPathComponent("profiles")
        func snapshot(_ frames: [Screen], rotation: Int = 0, suffix: String = "") -> Arrangement {
            Arrangement(screens: frames, devices: frames.map {
                .init(name: $0.0, identity: $0.0 + suffix, rotation: rotation)
            })
        }
        let store = Profiles(seed: seed, folder: folder)
        let open = snapshot(screens)
        let two = Array(screens.prefix(2))
        let closed = snapshot(two)
        let three = try store.select(open)!
        let threeData = try Data(contentsOf: three.url)
        precondition(three.config.links.count == 2)
        let trial = Profiles.freshSetup()
        let fresh = try trial.select(open)!
        precondition(fresh.url != three.url && fresh.config.profileName == nil)
        precondition(fresh.config.links.allSatisfy { $0.mode == .both && $0.leftPercent == nil && $0.rightPercent == nil })
        var testConfig = fresh.config
        testConfig.name = "Trial"
        let test = Calibration(original: testConfig, screens: screens)
        try test.save(to: fresh.url, baseline: Data(contentsOf: fresh.url), current: screens, transitionsOnly: true)
        let trialReload = try trial.select(open)!
        precondition(trialReload.config.name == "Trial")
        let afterTrial = try Data(contentsOf: three.url)
        precondition(afterTrial == threeData)
        let external = try store.select(closed)!
        precondition(external.url != three.url && external.config.links.count == 1)
        precondition(external.config.links[0].mode == .reverse)
        precondition(external.config.links[0].rightPercent == [2,98])

        // Save different measurements and a different transition in clamshell mode.
        let changed = Config(links: [.init(left: "Ark", right: "ASUS", direction: .forward)])
        var calibration = Calibration(original: changed, screens: two)
        try calibration.record(.init(onLeft: false, bottom: false, row: 75, height: 1001))
        try calibration.record(.init(onLeft: false, bottom: true, row: 925, height: 1001))
        try calibration.save(to: external.url, baseline: Data(contentsOf: external.url), current: two)
        for _ in 0..<5 {
            let restored = try store.select(open)!
            let baseline = try Data(contentsOf: restored.url)
            precondition(restored.url == three.url && baseline == threeData)
            let idle = try store.select(snapshot([screens[0]]))
            let sleeping = try store.select(snapshot([]))
            precondition(idle == nil && sleeping == nil)
            let clamshell = try store.select(closed)!
            precondition(clamshell.config.links[0].mode == .forward)
            precondition(clamshell.config.links[0].rightPercent == [7.5,92.5])
        }
        let restarted = Profiles(seed: seed, folder: folder)
        let shifted = two.reversed().map { ($0.0, $0.1.offsetBy(dx: -3200, dy: 650)) }
        let again = try restarted.select(snapshot(shifted))!
        precondition(again.url == external.url && again.config.links[0].mode == .forward)
        let resized = [("Ark", CGRect(x: 0, y: 0, width: 3360, height: 1890)),
                       ("ASUS", CGRect(x: 3360, y: -650, width: 1692, height: 3008))]
        let scaled = try restarted.select(snapshot(resized))!
        precondition(scaled.url == external.url)
        let rotated = try snapshot(two, rotation: 90).filename()
        let different = try snapshot(two, suffix: "-other").filename()
        let stacked = try snapshot([two[0], ("ASUS", CGRect(x: 0, y: 1800, width: 1692, height: 3008))]).filename()
        for other in [rotated, different, stacked] { precondition(other != external.url.lastPathComponent) }
        let untouched = try Data(contentsOf: seed)
        precondition(untouched == initial)
        let bad = Data("incomplete".utf8)
        try bad.write(to: external.url)
        do {
            _ = try restarted.select(closed)
            preconditionFailure("An unreadable profile must not be reset")
        } catch is DecodingError {}
        let stillBad = try Data(contentsOf: external.url)
        precondition(stillBad == bad)
    }

    func testPrecisionAndDirection() throws {
        let file = URL(fileURLWithPath: ".build/precision.json")
        let data = Data(#"{"links":[{"left":"Ark","right":"ASUS","leftPercent":[0,31.45312],"rightPercent":[1.45123456,100],"direction":"forward"}]}"#.utf8)
        try data.write(to: file)
        let config = try JSONDecoder().decode(Config.self, from: data)
        var link = config.links[0]
        precondition(link.mode.allows(true) && !link.mode.allows(false))
        link.direction = .reverse
        let state = Calibration(original: Config(links: [link]), screens: screens)
        try state.save(to: file, baseline: data, current: screens, transitionsOnly: true)
        let saved = try JSONDecoder().decode(Config.self, from: Data(contentsOf: file)).links[0]
        precondition(saved.leftPercent == [0,31.45312] && saved.rightPercent == [1.45123456,100])
        precondition(!saved.mode.allows(true) && saved.mode.allows(false))
        precondition(Percentage.display(100) == "100" && Percentage.display(31.45312) == "31.453")
        let mark = Calibration.Mark(onLeft: true, bottom: false, row: 1, height: 4)
        precondition(mark.left == 33.333)
        for limits: [CGFloat] in [[.nan,100],[0,.infinity],[-0.00001,100],[0,100.00001],[5,5.00001]] {
            link.leftPercent = limits
            rejects(Config(links: [link]), screens)
        }
    }
}
