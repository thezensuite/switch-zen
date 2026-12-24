import ZenModule
import ZenCompatibility
import AppKit
import Carbon.HIToolbox
import DeckCore
import SwiftUI
import ZenSystem
import ZenUI

@MainActor
final class Controller: NSObject, ZenSession, NSWindowDelegate {
    let environment: ZenModuleContext?
    let services: ZenServices
    let defaults: UserDefaults
    private var refreshTimer: Timer?
    private var handler: ZenHotKeyHandler?
    private var letterKeys = [UInt32: (key: ZenShortcut, letter: String)]()
    private var active = false
    private var focusGeneration = 0
    private var standalone: Bool { environment?.standalone ?? true }
    var smoke: Bool { standalone && CommandLine.arguments.contains("--smoke") }

    init(context: ZenModuleContext) {
        environment = context
        services = context.services
        defaults = context.defaults
    }

    init(preview: ZenServices, defaults: UserDefaults = .standard) {
        environment = nil
        services = preview
        self.defaults = defaults
    }

    weak var recorder: RecordButton?
    var settingsWindow: NSWindow?
    let deck = Deck()
    let panel = ZenPanel()
    let inventory = Inventory()
    let commandTab = CommandTab()
    var useCommandTab: Bool {
        get { defaults.object(forKey: "useCommandTab") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "useCommandTab") }
    }
    var shortcutsPaused = false
    private var fullscreenPID: pid_t?
    var lastTapAttempt = Date.distantPast
    let queue = DispatchQueue(label: "com.thezensuite.SwitchZen.inventory", qos: .userInitiated)
    var snapshot = [Entry]()
    private var snapshotContext: ScanContext?
    private var pendingSelection: (pid: pid_t?, currentOnly: Bool, backwards: Bool)?
    private var context: ScanContext {
        ScanContext(trusted: ZenPermissions.live.isTrusted,
                    locate: defaults.bool(forKey: "currentScreen"),
                    visibleOnly: defaults.bool(forKey: "visibleSpacesOnly"))
    }
    var scanning = false
    var release: Timer?
    var status: NSStatusItem!
    var keys = [ZenShortcut]()
    var monitor: Any?
    var lastScan = Date.distantPast

    func start() {
        if !services.isPreview { SuiteAction.start() }
        active = true
        panel.acceptsMouseMovedEvents = true
        panel.delegate = self
        deck.choose = { [weak self] in self?.finish($0) }
        deck.resize = { [weak self] frame in
            guard let self, self.panel.isVisible, self.deck.held else { return }
            self.panel.setFrame(frame, display: false)
            self.panel.invalidateShadow()
        }
        deck.permissions = { [weak self] in self?.permissions() }
        deck.beginSearch = { [weak self] in self?.stopHolding() }
        deck.settings = { [weak self] in self?.openSettings() }
        if standalone {
            status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            ZenStatusMenu.configure(status, product: "SwitchZen", fallback: "macwindow.on.rectangle",
                                    target: self, action: #selector(statusClick))
        }
        commandTab.cycle = { [weak self] backwards in
            if let recorder = self?.recorder { recorder.cancel(); return }
            self?.cycle(backwards: backwards, modifier: .command)
        }
        registerKeys()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .mouseMoved]) { [weak self] event in
            guard let self, self.panel.isKeyWindow else { return event }
            if event.type == .mouseMoved {
                if event.window === self.panel { self.deck.hover(at: event.locationInWindow) }
                return event
            }
            if ZenStatusMenu.isSettingsShortcut(event) { self.openSettings(); return nil }
            if SearchEditing.handle(event, in: self.panel, held: self.deck.held) { return nil }
            if !self.deck.held, let editor = self.panel.firstResponder as? NSTextView,
               editor.hasMarkedText() { return event }
            if self.deck.held {
                if self.deck.matches(self.deck.searchShortcut, event) {
                    self.stopHolding()
                    return nil
                }
                if self.deck.commandHeld, self.deck.trusted, self.deck.filters.groupApps,
                   self.deck.windowList == nil, self.deck.matches(self.deck.windowShortcut, event) {
                    guard ZenPermissions.live.isTrusted else { self.refresh(); return nil }
                    self.deck.expandWindows()
                    return nil
                }
            }
            switch event.keyCode {
            case 53: self.dismiss()
            case 36, 76: self.finish(self.deck.selected)
            case 123 where self.deck.held: self.deck.move(-1)
            case 124 where self.deck.held: self.deck.move(1)
            case 125, 126:
                guard !self.deck.trusted || ZenPermissions.live.isTrusted else {
                    self.refresh()
                    return nil
                }
                self.deck.moveVertical(event.keyCode == 125 ? 1 : -1, allowExpansion: false)
            case 48: self.deck.move(event.modifierFlags.contains(.shift) ? -1 : 1)
            case 49 where self.deck.held && !self.deck.commandHeld: self.stopHolding()
            default:
                switch AppLetters.action(for: event, held: self.deck.held) {
                case .minimize:
                    let item = self.deck.selected
                    self.dismiss()
                    if ZenPermissions.live.isTrusted { item?.toggleMinimize() }
                    self.lastScan = .distantPast
                case .select(let letter): self.deck.jump(to: letter)
                case nil: return self.deck.held ? nil : event
                }
            }
            return nil
        }
        refresh()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(changed),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(changed),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        if standalone { offerSetup() }
        if smoke {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                self.cycle(backwards: false)
                self.stopHolding()
                let start = self.deck.index
                self.cycle(backwards: true)
                self.cycle(backwards: false)
                precondition(self.deck.index == start)
                self.deck.query = "SwitchZen_Test_No_Such_Item_9321"
                precondition(self.deck.selected == nil)
                self.deck.query = ""
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    let ok = !self.keys.isEmpty && self.panel.isVisible && self.panel.isKeyWindow
                        && self.deck.selected != nil
                    print("cmdTab=\(self.commandTab.active) hotkeys=\(self.keys.count) visible=\(self.panel.isVisible) key=\(self.panel.isKeyWindow) entries=\(self.deck.results.count) raw=\(self.deck.entries.count) AX=\(self.deck.trusted)")
                    self.dismiss()
                    exit(ok ? 0 : 1)
                }
            }
        }
    }

    @objc func changed() {
        lastScan = .distantPast
        refresh()
    }

    static func shouldInterceptCommandTab(paused: Bool, trusted: Bool, enabled: Bool) -> Bool {
        enabled && !paused && trusted
    }

    private func updateShortcuts(front: NSRunningApplication?, trusted: Bool) {
        let paused = front.flatMap { app in
            appRules[app.deckID]?.pauses(fullscreen: trusted && fullscreenPID == app.processIdentifier)
        } ?? false
        if paused != shortcutsPaused {
            shortcutsPaused = paused
            if paused {
                keys.removeAll()
            } else {
                bindKeys()
                lastTapAttempt = .distantPast
            }
        }
        if !Self.shouldInterceptCommandTab(paused: paused, trusted: trusted, enabled: useCommandTab) {
            commandTab.update(enabled: false)
        } else if !commandTab.active && Date().timeIntervalSince(lastTapAttempt) > 5 {
            lastTapAttempt = Date()
            commandTab.update(enabled: true)
        }
    }

    func refresh() {
        guard active else { return }
        if panel.isVisible && deck.trusted != ZenPermissions.live.isTrusted {
            dismiss()
            snapshot.removeAll()
            snapshotContext = nil
        }
        guard !panel.isVisible || pendingSelection != nil else { return }
        let front = NSWorkspace.shared.frontmostApplication
        let scan = context
        let trusted = scan.trusted
        updateShortcuts(front: front, trusted: trusted)
        guard !scanning else { return }
        let frontPID = front?.processIdentifier
        let full = Date().timeIntervalSince(lastScan) >= 1.5 || snapshotContext?.supports(scan) != true
        if full { lastScan = Date() }
        scanning = true
        let inventory = self.inventory
        let multipleDisplays = NSScreen.screens.count > 1
        queue.async { [self] in
            let focusChanged = frontPID.map { inventory.observe($0, trusted: trusted) } ?? false
            let fullscreen = frontPID != nil && inventory.focusedFullscreen
            DispatchQueue.main.async {
                guard self.active else { return }
                let current = NSWorkspace.shared.frontmostApplication
                if self.context.trusted == trusted, frontPID == current?.processIdentifier {
                    self.fullscreenPID = fullscreen ? frontPID : nil
                    self.updateShortcuts(front: current, trusted: trusted)
                }
            }
            let list = (full || focusChanged)
                ? inventory.scan(trusted: trusted, locate: scan.locate, visibleOnly: scan.visibleOnly,
                                 multipleDisplays: multipleDisplays) : nil
            DispatchQueue.main.async {
                guard self.active else { return }
                self.scanning = false
                guard scan.supports(self.context) else {
                    self.lastScan = .distantPast
                    self.refresh()
                    return
                }
                if let list {
                    self.snapshot = list
                    self.snapshotContext = scan
                    if self.panel.isVisible, let request = self.pendingSelection {
                        self.pendingSelection = nil
                        self.deck.entries = list.filter {
                            !$0.app.isTerminated && (!request.currentOnly || $0.pid == request.pid)
                        }
                        let rows = self.deck.results
                        self.deck.select(self.deck.held ? Selection.start(
                            active: rows.firstIndex { $0.pid == request.pid },
                            backwards: request.backwards, count: rows.count) : 0)
                        self.installPalette()
                        self.bindAlternateLetters()
                    }
                }
                if !self.panel.isVisible { self.deck.trusted = trusted }
            }
        }
    }

    func stop() async {
        SuiteAction.stop()
        active = false
        focusGeneration &+= 1
        refreshTimer?.invalidate()
        refreshTimer = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recorder?.cancel()
        handler = nil
        keys.removeAll()
        commandTab.update(enabled: false)
        commandTab.cycle = { _ in }
        dismiss()
        panel.delegate = nil
        settingsWindow?.close()
        settingsWindow = nil
        if let status { NSStatusBar.system.removeStatusItem(status) }
        status = nil
        // Drain the scan before allowing another activation. Late callbacks also check active.
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume() }
        }
    }

    func presentFeature() { search() }

    func settingsView() -> AnyView {
        let view = SwitcherSettings(owner: self, services: services)
        return environment?.settings(view) ?? AnyView(view)
    }

    func registerKeys() {
        handler = ZenHotKeyHandler(signature: 0x41545A31) { [weak self] id in
            guard let self else { return }
            if id == 1 || id == 2 {
                if let recorder = self.recorder { recorder.cancel(); return }
                self.cycle(backwards: id == 2, modifier: self.alternateShortcut.releaseKey, alternate: true)
            } else if self.panel.isKeyWindow, let binding = self.letterKeys[id] {
                self.deck.jump(to: binding.letter)
            }
        }
        bindKeys()
    }

    // Some modifier chords never reach the nonactivating panel's local
    // key monitor. Register just the visible session's assigned letters.
    private func bindAlternateLetters() {
        letterKeys.removeAll()
        guard handler != nil, panel.isKeyWindow else { return }
        for (id, binding) in AppLetters.alternateKeys(for: deck.alternateLetters) {
            if let key = ZenShortcut(keyCode: binding.code, modifiers: alternateShortcut.modifiers,
                                     signature: 0x41545A31, id: id) {
                letterKeys[id] = (key, binding.letter)
            }
        }
    }

    var alternateShortcut: SwitcherKey {
        SwitcherKey(rawValue: defaults.string(forKey: "alternateShortcut") ?? "") ?? .controlOption
    }

    var searchShortcut: SwitcherKey {
        SwitcherKey(rawValue: defaults.string(forKey: "searchShortcut") ?? "") ?? .slash
    }

    var windowShortcut: SwitcherKey {
        SwitcherKey(rawValue: defaults.string(forKey: "windowShortcut") ?? "") ?? .down
    }

    @discardableResult
    func bindKeys(_ shortcut: SwitcherKey? = nil) -> Bool {
        let candidate = shortcut ?? alternateShortcut
        guard handler != nil, !shortcutsPaused,
              let pair = candidate.register({ mods, id in
                  ZenShortcut(keyCode: Int(candidate.code), modifiers: mods, signature: 0x41545A31, id: id)
              }) else { return false }
        keys = pair
        return true
    }

    @MainActor @objc func statusClick() {
        if ZenStatusMenu.isSecondaryClick(NSApp.currentEvent) {
            dismiss()
            let menu = NSMenu()
            populateStatusMenu(menu)
            ZenStatusMenu.present(menu, on: status)
        } else if panel.isVisible {
            dismiss()
        } else {
            search()
        }
    }

    @MainActor @objc func permissions() {
        dismiss()
        ZenAccessibility.openSettings()
    }
    @objc func search() { show(held: false) }
    @objc func current() { show(held: false, currentOnly: true) }

    func cycle(backwards: Bool, modifier: NSEvent.ModifierFlags = .option, alternate: Bool = false) {
        guard !shortcutsPaused else { return }
        if panel.isVisible { deck.move(backwards ? -1 : 1) }
        else { show(held: true, backwards: backwards, modifier: modifier, alternate: alternate) }
    }

    func show(held: Bool, backwards: Bool = false, currentOnly: Bool = false,
              modifier: NSEvent.ModifierFlags = .option, alternate: Bool = false) {
        focusGeneration &+= 1
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let requested = context
        pendingSelection = nil
        if snapshotContext?.supports(requested) != true {
            if requested.trusted { pendingSelection = (pid, currentOnly, backwards) }
            lastScan = .distantPast
            refresh()
        }
        deck.trusted = requested.trusted
        // An untrusted invocation must never use old window handles, even when
        // an in-flight scan completed while the previous panel was open.
        let candidates: [Entry]
        if !requested.trusted {
            let apps = NSWorkspace.shared.runningApplications.filter {
                $0.activationPolicy == .regular && !$0.isTerminated && $0 != .current
            }
            var seen = Set<pid_t>()
            candidates = (snapshot.map(\.app) + apps).filter {
                apps.contains($0) && seen.insert($0.processIdentifier).inserted
            }.map { Entry(app: $0, window: nil, title: "", minimized: false) }
        } else {
            candidates = pendingSelection == nil ? snapshot : []
        }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        deck.searchShortcut = searchShortcut
        deck.windowShortcut = windowShortcut
        deck.filters = preferences
        deck.displays = requested.trusted ? NSScreen.screens.map {
            WindowDisplay(name: $0.localizedName, frame: $0.accessibilityFrame)
        } : []
        if defaults.bool(forKey: "currentScreen") {
            deck.filters.screen = screen?.accessibilityFrame
        }
        if currentOnly { deck.filters.groupApps = false }
        deck.entries = candidates.filter { !$0.app.isTerminated && (!currentOnly || $0.pid == pid) }
        deck.query = ""
        deck.commandHeld = modifier == .command && !alternate
        deck.cycleFlags = alternate ? alternateShortcut.flags : modifier
        deck.held = held
        let rows = deck.results
        deck.select(held ? Selection.start(active: rows.firstIndex { $0.pid == pid },
                                             backwards: backwards, count: rows.count) : 0)
        deck.displayFrame = screen?.visibleFrame ?? .zero
        installPalette()
        panel.makeKeyAndOrderFront(nil)
        bindAlternateLetters()
        if held {
            release = Timer.scheduledTimer(withTimeInterval: 0.025, repeats: true) { [weak self] _ in
                guard let self, !NSEvent.modifierFlags.contains(modifier) else { return }
                MainActor.assumeIsolated { self.finish(self.deck.selected) }
            }
        }
    }

    private func installPalette() {
        let displayFrame = deck.displayFrame
        let layout = StripLayout(count: deck.results.count, screenWidth: displayFrame.width,
                                 showsSearchBar: showsSearchBar, iconSize: iconSize)
        deck.layout = layout
        let host = NSHostingView(rootView: Palette(deck: deck, layout: layout))
        host.sizingOptions = []
        panel.setFrame(layout.centered(in: displayFrame), display: false)
        panel.contentView = host
        panel.invalidateShadow()
        guard !deck.held else { return }
        // The button that started search can still be tracking a Command-click.
        // Install the editor now, then check it again when AppKit finishes the click.
        SearchEditing.focus(in: panel, host: host)
        DispatchQueue.main.async { [weak self, weak host] in
            guard let self, let host, self.panel.isVisible, !self.deck.held,
                  self.panel.contentView === host else { return }
            if !self.panel.isKeyWindow { self.panel.makeKey() }
            SearchEditing.focus(in: self.panel, host: host)
        }
    }

    func stopHolding() {
        letterKeys.removeAll()
        release?.invalidate()
        release = nil
        deck.held = false
        deck.collapse()
        installPalette()
    }
    func dismiss() {
        letterKeys.removeAll()
        pendingSelection = nil
        release?.invalidate()
        release = nil
        panel.orderOut(nil)
        panel.contentView = nil
        deck.collapse()
        deck.entries = []
        deck.query = ""
    }
    func windowDidResignKey(_ notification: Notification) {
        if panel.isVisible { dismiss() }
    }
    func finish(_ entry: Entry?) {
        let filters = deck.commitFilters
        let query = deck.query
        let entries = deck.entries
        let trusted = deck.trusted && ZenPermissions.live.isTrusted
        dismiss()
        lastScan = .distantPast
        guard let entry else { return }
        // Never redirect to another process, even if it shares a bundle ID.
        let siblings = entries.filter { candidate in
            guard filters.groupApps, candidate.pid == entry.pid,
                  let a = entry.window, let b = candidate.window else { return false }
            return !CFEqual(a, b)
        }
        let visible = trusted && filters.visibleSpacesOnly ? VisibleWindows() : nil
        let target = filters.focusTarget(entry, siblings: siblings, query: query, trusted: trusted) {
            $0.checkedForFocus(filters: filters, query: query, visible: visible)
        }
        guard let target else { return }
        focusGeneration &+= 1
        let token = focusGeneration
        let observe = active && !services.isPreview && SuiteAction.requested
            && target.isFocusedTarget() == false
        target.focus()
        guard observe else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, self.active, self.focusGeneration == token, !self.panel.isVisible else { return }
            SuiteAction.completed(target.isFocusedTarget() == true)
        }
    }
}
