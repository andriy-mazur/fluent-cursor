import AppKit

final class MenuApp: NSObject, NSApplicationDelegate {
    private let savedProfiles: Profiles
    private var trial: Profiles?
    private var profiles: Profiles { trial ?? savedProfiles }
    private var selected: Profiles.Selection?
    let session = Session()
    private var item: NSStatusItem!
    private let menu = NSMenu()
    private var paused = false
    private var checkingAccess = false
    private var calibrating = false
    private var tap: CFMachPort?
    private var status = "Starting"
    private var active = false
    private var refresh: Timer?

    init(_ url: URL?) { savedProfiles = Profiles(seed: url) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.menu = menu
        session.onRecovery = { [weak self] in self?.refreshSoon() }
        session.onFailure = { [weak self] reason in
            guard let self else { return }
            self.stopListening()
            self.show(reason)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(refreshSoon),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for event in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refreshSoon),
                name: event, object: nil)
        }
        reload()
    }

    private func stopListening() {
        session.tracker.suspend()
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
    }

    private func action(_ title: String, _ selector: Selector? = nil) {
        let entry = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
        entry.target = self
    }

    private func updateIcon() {
        guard let button = item.button else { return }
        if active {
            button.image = MenuIcon.selected.image()
        } else {
            let symbol = paused || status.hasPrefix("Idle") ? "pause.circle" : "exclamationmark.triangle"
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Fluent Cursor")
        }
        let named = UserDefaults.standard.bool(forKey: MenuIcon.showName)
        button.imagePosition = named ? .imageLeading : .imageOnly
        button.title = named ? " Fluent Cursor" : ""
        button.setAccessibilityLabel("Fluent Cursor")
    }

    private func addIconMenu() {
        let root = menu.addItem(withTitle: "Menu Bar Icon", action: nil, keyEquivalent: "")
        let choices = NSMenu(title: root.title)
        for style in MenuIcon.allCases {
            let option = choices.addItem(withTitle: style.rawValue, action: #selector(changeStyle(_:)), keyEquivalent: "")
            option.target = self
            option.image = style.image()
            option.state = style == MenuIcon.selected ? .on : .off
        }
        choices.addItem(.separator())
        let name = choices.addItem(withTitle: "Show App Name", action: #selector(toggleName(_:)), keyEquivalent: "")
        name.target = self
        name.state = UserDefaults.standard.bool(forKey: MenuIcon.showName) ? .on : .off
        root.submenu = choices
    }

    @objc private func changeStyle(_ sender: NSMenuItem) {
        guard let style = MenuIcon(rawValue: sender.title) else { return }
        MenuIcon.selected = style
        for option in sender.menu?.items ?? [] where MenuIcon(rawValue: option.title) != nil {
            option.state = option === sender ? .on : .off
        }
        updateIcon()
    }

    @objc private func toggleName(_ sender: NSMenuItem) {
        let named = !UserDefaults.standard.bool(forKey: MenuIcon.showName)
        UserDefaults.standard.set(named, forKey: MenuIcon.showName)
        sender.state = named ? .on : .off
        updateIcon()
    }

    private func show(_ title: String, active: Bool = false) {
        status = title
        self.active = active
        updateIcon()
        item.button?.toolTip = "Fluent Cursor · " + title
        menu.removeAllItems()
        action(selected?.menuTitle ?? "Fluent Cursor")
        if !active { action(title) }
        menu.addItem(.separator())
        if !calibrating {
            if selected != nil && tap == nil && !paused && !checkingAccess {
                action("Set Up Mouse Access…", #selector(checkAccess))
            }
            if active || paused { action(paused ? "Resume" : "Pause", #selector(toggle)) }
            if selected != nil { action("Calibrate Displays…", #selector(startCalibration)) }
            if trial != nil {
                action("Return to Saved Profile", #selector(endTrial))
            } else if selected != nil {
                action("Try Fresh Setup…", #selector(startTrial))
            }
            action("Reload Profile from File", #selector(reload))
            action(selected == nil ? "Show Profiles Folder" : "Show Profile File in Finder", #selector(reveal))
            menu.addItem(.separator())
            addIconMenu()
            menu.addItem(.separator())
            action("Quit Fluent Cursor", #selector(quit))
        }
        report("Menu: \(title)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let item = self?.item, let window = item.button?.window else { return }
            report("Menu bar item visible=\(item.isVisible), frame=\(window.frame)")
        }
    }

    @objc private func refreshSoon() {
        guard !calibrating else { return }
        session.tracker.suspend()
        refresh?.invalidate()
        refresh = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
            self?.reload()
        }
    }

    @objc private func reload() {
        guard !calibrating else { return }
        refresh?.invalidate()
        session.tracker.suspend()
        selected = nil
        do {
            let arrangement = try currentArrangement()
            let screens = arrangement.screens
            guard let profile = try profiles.select(arrangement) else {
                stopListening()
                show(screens.count == 1 ? "Idle · One display" : "Waiting for neighboring displays")
                return
            }
            selected = profile
            guard !paused else { show("Paused"); return }
            let config = profile.config
            report("Automatic profile: \(profile.url.lastPathComponent)")
            if tap == nil {
                if let step = MouseAccess.current().missing {
                    show(step == .listen ? "Paused · Mouse listening unavailable" : "Paused · Mouse posting unavailable")
                    return
                }
                let port = try session.makeTap()
                guard let source = CFMachPortCreateRunLoopSource(nil, port, 0) else {
                    CFMachPortInvalidate(port)
                    throw Failure("Cannot attach mouse listener")
                }
                CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
                tap = port
            }
            try session.tracker.configure(config, screens: screens)
            session.tracker.reset(at: try position(), timestamp: DispatchTime.now().uptimeNanoseconds)
            show("Active", active: true)
        } catch {
            stopListening()
            show("Paused · \(error.localizedDescription)")
        }
    }

    @objc private func checkAccess() {
        guard !checkingAccess else { return }
        checkingAccess = true
        defer { checkingAccess = false; reload() }
        NSApp.activate(ignoringOtherApps: true)
        while true {
            let access = MouseAccess.current()
            guard let step = access.missing else { return }
            let alert = NSAlert()
            alert.messageText = step.rawValue
            let hint = step == .listen ? "Look for Input Monitoring." : "Look for the event posting control shown by macOS."
            alert.informativeText = """
            \(step.explanation)

            Observe movement  ·  \(access.listen ? "Available" : "Unavailable")
            Move the pointer  ·  \(access.post ? "Available" : "Unavailable")

            If no prompt appears, open Privacy & Security and select Fluent Cursor. \(hint) Leave System & App Protection Override off.

            After making a change, choose Check Again or reopen Fluent Cursor if macOS asks.
            """
            alert.addButton(withTitle: "Check Again")
            alert.addButton(withTitle: "Request Access")
            alert.addButton(withTitle: "Open Privacy & Security")
            alert.addButton(withTitle: "Close").keyEquivalent = "\u{1b}"
            switch alert.runModal() {
            case .alertFirstButtonReturn: continue
            case .alertSecondButtonReturn: MouseAccess.current().request(step)
            case .alertThirdButtonReturn:
                let anchor = step == .listen ? "?Privacy_ListenEvent" : ""
                let pane = "x-apple.systempreferences:com.apple.preference.security"
                if !NSWorkspace.shared.open(URL(string: pane + anchor)!) {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
                }
            default: return
            }
        }
    }

    @objc private func toggle() {
        paused.toggle()
        if paused { stopListening() }
        reload()
    }

    @objc private func endTrial() {
        trial = nil
        reload()
    }

    @objc private func startTrial() { calibrate(fresh: true) }
    @objc private func startCalibration() { calibrate(fresh: false) }

    private func calibrate(fresh: Bool) {
        guard !calibrating else { return }
        calibrating = true
        refresh?.invalidate()
        stopListening()
        show("Calibrating displays")
        defer { calibrating = false; reload() }
        do {
            let arrangement = try currentArrangement()
            let store = fresh ? Profiles.freshSetup() : profiles
            guard let profile = try store.select(arrangement) else { return }
            let url = profile.url
            let data = try Data(contentsOf: url)
            let config = try JSONDecoder().decode(Config.self, from: data)
            let wizard = Wizard(config, arrangement.screens, url, data)
            try wizard.run(temporary: fresh || trial != nil)
            if fresh && wizard.didSave { trial = store }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Calibration could not finish"
            alert.informativeText = String(describing: error)
            alert.runModal()
        }
    }

    @objc private func reveal() {
        if let selected { NSWorkspace.shared.activateFileViewerSelecting([selected.url]) }
        else { NSWorkspace.shared.open(profiles.folder) }
    }
    @objc private func quit() { stopListening(); NSApp.terminate(nil) }

    func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = self
        withExtendedLifetime(self) { app.run() }
    }
}
