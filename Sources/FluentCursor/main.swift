import AppKit

func displays() -> [(String, CGRect)] {
    namedScreens(NSScreen.screens.compactMap { screen in
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
        else { return nil }
        return (screen.localizedName, CGDisplayBounds(id))
    })
}

func currentArrangement() throws -> Arrangement {
    let screens = displays()
    let devices = try screens.map { name, bounds -> Arrangement.Device in
        guard let id = NSScreen.screens.compactMap({
            $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
        }).first(where: { CGDisplayBounds($0) == bounds }) else {
            throw Failure("Display layout is changing")
        }
        let identity = CGDisplayCreateUUIDFromDisplayID(id).map {
            CFUUIDCreateString(nil, $0.takeRetainedValue()) as String
        } ?? name
        return Arrangement.Device(name: name, identity: identity, rotation: Int(CGDisplayRotation(id)))
    }
    return Arrangement(screens: screens, devices: devices)
}

func report(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

func position() throws -> CGPoint {
    guard let point = CGEvent(source: nil)?.location else { throw Failure("Cannot read pointer") }
    return point
}

func check(_ config: Config, _ screens: [(String, CGRect)]) throws {
    let layout = try Layout(config: config, screens: screens)
    for link in config.links {
        for forward in [true, false] {
            let from = forward ? link.left : link.right
            let to = forward ? link.right : link.left
            guard let first = screens.first(where: { $0.0 == from })?.1,
                  let second = screens.first(where: { $0.0 == to })?.1 else {
                throw Failure("Missing display")
            }
            let source = first.oriented(link.vertical)
            let target = second.oriented(link.vertical)
            let rows = try link.rows(in: source, leftSide: forward)
            let points: Set<CGFloat> = [source.minY, rows.lowerBound,
                                        ((rows.lowerBound + rows.upperBound) / 2).rounded(),
                                        rows.upperBound, source.maxY - 1]
            print("\(from) → \(to) · \(link.mode.allows(forward) ? "allowed" : "blocked")")
            for y in points.sorted() {
                let blocked = y < target.minY || y >= target.maxY
                let start = CGPoint(x: forward ? source.maxX - 5 : source.minX + 5, y: y)
                let end = CGPoint(x: forward ? source.maxX - (blocked ? 1 : 0)
                                            : source.minX - (blocked ? 0 : 1), y: y)
                let actual = layout.destination(from: start.oriented(link.vertical), to: end.oriented(link.vertical))
                let dest = actual ?? end.oriented(link.vertical)
                guard let name = screens.first(where: { $0.1.contains(dest) })?.0 else {
                    throw Failure("Invalid mapping")
                }
                let axis = link.vertical ? "x" : "y"
                print("\(from) \(axis)=\(y) → \(name) \(axis)=\(dest.oriented(link.vertical).y)")
            }
        }
    }
}

final class Session {
    var tracker = Tracker()
    var refresh: Timer?
    private var listener: CFMachPort?
    private var timeouts: [TimeInterval] = []
    var onFailure: ((String) -> Void)?
    func stop(_ reason: String) {
        if let onFailure { onFailure(reason) }
        else { report("Stopped: " + reason); exit(1) }
    }
    var onRecovery: (() -> Void)?

    func recoverTimeout() throws {
        let now = ProcessInfo.processInfo.systemUptime
        timeouts.removeAll { now - $0 >= 30 }
        guard timeouts.count < 3, let listener, CFMachPortIsValid(listener) else {
            throw Failure("Repeated timeouts or invalid listener")
        }
        timeouts.append(now)
        tracker.suspend()
        lastTransfer = nil
        CGEvent.tapEnable(tap: listener, enable: true)
        guard CGEvent.tapIsEnabled(tap: listener) else {
            throw Failure("Could not re-enable passive listener")
        }
        onRecovery?()
    }
    private var source: CGEventSource?
    private let marker = Int64.random(in: 1...Int64.max)
    private var lastTransfer: UInt64?
    private var samples = 0

    private func movement(to point: CGPoint, drag: CGEvent? = nil) throws -> CGEvent {
        guard let source, let event = CGEvent(mouseEventSource: source, mouseType: drag == nil ? .mouseMoved : .leftMouseDragged,
                                              mouseCursorPosition: point, mouseButton: .left) else {
            throw Failure("Cannot create cursor movement")
        }
        if let drag {
            event.flags = drag.flags
            for field in [CGEventField.mouseEventNumber, .mouseEventClickState] {
                event.setIntegerValueField(field, value: drag.getIntegerValueField(field))
            }
        }
        event.setIntegerValueField(.eventSourceUserData, value: marker)
        event.setIntegerValueField(.mouseEventDeltaX, value: 0)
        event.setIntegerValueField(.mouseEventDeltaY, value: 0)
        return event
    }

    func update(_ point: CGPoint, motion: CGVector?, timestamp: UInt64, type: CGEventType, original: CGEvent? = nil) throws {
        if let lastTransfer, timestamp > lastTransfer, let motion, motion != .zero {
            self.lastTransfer = nil
            samples += 1
            report(String(format: "Next motion after transfer: %.1f ms",
                          Double(timestamp - lastTransfer) / 1_000_000))
        }
        guard let destination = tracker.sample(point, motion: motion, timestamp: timestamp,
                                               type: type) else { return }
        if motion != nil {
            // A warp cannot take a source. Post one absolute move with suppression
            // disabled so hardware motion can continue immediately.
            let dragging = type == .leftMouseDragged
            // Never restart a drag if the physical button has already been released.
            if dragging && !CGEventSource.buttonState(.combinedSessionState, button: .left) { return }
            let event = try movement(to: destination, drag: dragging ? original : nil)
            event.post(tap: .cghidEventTap)
        } else {
            let status = CGWarpMouseCursorPosition(destination)
            guard status == .success else { throw Failure("Warp failed: \(status)") }
        }
        let now = DispatchTime.now().uptimeNanoseconds
        if motion != nil && samples < 12 { lastTransfer = now }
        tracker.reset(at: destination, timestamp: now)
    }

    func activate(_ config: Config, mode: String) {
        do {
            let screens = displays()
            let active = config.available(on: screens)
            try tracker.configure(active, screens: screens)
            tracker.reset(at: try position(), timestamp: DispatchTime.now().uptimeNanoseconds)
            report("Active (\(mode), \(active.links.count)/\(config.links.count) links). Ctrl+C to stop.")
        } catch {
            tracker.suspend()
            report("Paused: \(error). Waiting for display changes. Ctrl+C to stop.")
        }
    }

    func makeTap() throws -> CFMachPort {
        guard CGPreflightListenEventAccess() else {
            throw Failure("Listen access unavailable. No permissions requested. Try make poll.")
        }
        guard CGPreflightPostEventAccess(), let source = CGEventSource(stateID: .combinedSessionState)
        else { throw Failure("Mouse posting unavailable. No permissions requested. Try make poll.") }
        source.localEventsSuppressionInterval = 0
        let state = CGEventSuppressionState.eventSuppressionStateRemoteMouseDrag
        let filter = source.getLocalEventsFilterDuringSuppressionState(state)
        source.setLocalEventsFilterDuringSuppressionState(filter.union(.permitLocalMouseEvents), state: state)
        self.source = source
        let test = try movement(to: .zero)
        guard CGEventSource(event: test)?.localEventsSuppressionInterval == 0,
              test.getIntegerValueField(.eventSourceUserData) == marker else {
            throw Failure("Cannot prepare zero-suppression movement")
        }
        // Exercise the drag factory without posting anything.
        test.setIntegerValueField(.mouseEventNumber, value: 42)
        let drag = try movement(to: CGPoint(x: 10, y: 20), drag: test)
        guard test.type == .mouseMoved, drag.type == .leftMouseDragged,
              drag.location == CGPoint(x: 10, y: 20),
              drag.getIntegerValueField(.mouseEventNumber) == 42,
              drag.getIntegerValueField(.eventSourceUserData) == marker,
              CGEventSource(event: drag)?.localEventsSuppressionInterval == 0 else {
            throw Failure("Cannot prepare left drag")
        }
        // Never replace or consume the original input event.
        let mask = [CGEventType.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
            .reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
            eventsOfInterest: mask, callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let session = Unmanaged<Session>.fromOpaque(context).takeUnretainedValue()
                if type == .tapDisabledByUserInput {
                    session.stop("Listener disabled by user input")
                    return Unmanaged.passUnretained(event)
                }
                if type == .tapDisabledByTimeout {
                    do { try session.recoverTimeout() }
                    catch {
                        session.stop(String(describing: error))
                    }
                    return Unmanaged.passUnretained(event)
                }
                if event.getIntegerValueField(.eventSourceUserData) == session.marker {
                    return Unmanaged.passUnretained(event)
                }
                let vector = CGVector(dx: event.getDoubleValueField(.mouseEventDeltaX),
                                      dy: event.getDoubleValueField(.mouseEventDeltaY))
                do {
                    try session.update(event.location, motion: vector, timestamp: event.timestamp,
                                       type: type, original: event)
                } catch {
                    session.stop(String(describing: error))
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { throw Failure("Passive mouse listener unavailable. Try make poll.") }
        listener = tap
        return tap
    }
}

func run() throws {
    let args = Array(CommandLine.arguments.dropFirst())
    if args.isEmpty, Bundle.main.bundleURL.pathExtension == "app" {
        return MenuApp(nil).run()
    }
    let usage = "Usage: fluent-cursor list | menu [file] | calibrate [file] | setup [file] | check [file] | run [file] [--probe|--poll]"
    let screens = displays()
    describe(screens)
    if args == ["list"] { return }
    let flags = args.filter { $0.hasPrefix("--") }
    let positional = args.filter { !$0.hasPrefix("--") }
    guard positional.count <= 2,
          (["check", "setup", "calibrate", "menu"].contains(positional.first ?? "") && flags.isEmpty) ||
          (positional.first == "run" && [[], ["--probe"], ["--poll"]].contains(flags))
    else { throw Failure(usage) }
    let url = URL(fileURLWithPath: positional.dropFirst().first ?? "cursor.json")
    if positional.first == "menu" { return MenuApp(positional.count == 2 ? url : nil).run() }
    if positional.first == "setup" { return try setup(screens, url: url, current: displays) }
    let baseline = try Data(contentsOf: url)
    let config = try JSONDecoder().decode(Config.self, from: baseline)
    if positional.first == "calibrate" {
        return try Wizard(config, screens, url, baseline).run()
    }
    try check(config, screens)
    if positional.first == "check" { return }

    let session = Session()
    let polling = flags.contains("--poll")
    let mode = polling ? "poll 120 Hz" : "passive listener, left drag, 0 ms suppression"
    let tap = polling ? nil : try session.makeTap()
    defer { if let tap { CFMachPortInvalidate(tap) } }
    if flags.contains("--probe") {
        guard let tap else { throw Failure("Missing listener") }
        CGEvent.tapEnable(tap: tap, enable: false)
        guard !CGEvent.tapIsEnabled(tap: tap) else { throw Failure("Cannot simulate disabled listener") }
        try session.recoverTimeout()
        report("Passive listener, timeout recovery, move and left drag verified (0 ms). No events posted. Stopped.")
        return
    }

    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    app.finishLaunching()
    func refreshLayout(_ reason: String) {
        session.tracker.suspend()
        report("Paused: \(reason).")
        session.refresh?.invalidate()
        session.refresh = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { _ in
            session.activate(config, mode: mode)
        }
    }
    session.onRecovery = { refreshLayout("listener re-enabled after timeout, refreshing displays") }
    defer { session.onRecovery = nil }
    let observer = NotificationCenter.default.addObserver(
        forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
    ) { _ in
        refreshLayout("display configuration changed")
    }
    defer { NotificationCenter.default.removeObserver(observer) }

    if let tap {
        guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
            throw Failure("Cannot attach passive listener")
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    } else {
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { _ in
            do {
                let dragging = [CGMouseButton.left, .right, .center].contains {
                    CGEventSource.buttonState(.combinedSessionState, button: $0)
                }
                try session.update(position(), motion: nil,
                                   timestamp: DispatchTime.now().uptimeNanoseconds, type: dragging ? .otherMouseDragged : .mouseMoved)
            } catch {
                report("Stopped: \(error)")
                exit(1)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
    }
    session.activate(config, mode: mode)
    app.run()
}

do { try run() } catch {
    report("Stopped: \(error)")
    exit(1)
}
