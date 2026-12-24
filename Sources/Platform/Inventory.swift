import ZenCompatibility
import AppKit
import DeckCore

extension NSRunningApplication {
    var deckID: String { bundleIdentifier ?? bundleURL?.path ?? localizedName ?? "pid-\(processIdentifier)" }
}

struct Entry: SwitchTarget {
    var fullscreen = false
    var bounds: CGRect?
    var onVisibleSpace = false
    var appID: String { app.deckID }
    var hasWindow: Bool { window != nil }
    var hidden: Bool { app.isHidden }
    let app: NSRunningApplication
    let window: AXUIElement?
    var title: String
    var minimized: Bool
    var name: String { app.localizedName ?? "App" }
    var pid: pid_t { app.processIdentifier }

    static func duplicateTitles(in rows: [Entry]) -> [[Int]] {
        struct Key: Hashable {
            let appID: String
            let title: String
        }
        let groups = Dictionary(grouping: rows.indices.filter { rows[$0].hasWindow }) { index in
            Key(appID: rows[index].appID, title: rows[index].title)
        }
        return groups.values.filter { $0.count > 1 }
    }

    func checkedForFocus(filters: Filters, query: String, visible: VisibleWindows?) -> Entry? {
        guard !app.isTerminated else { return nil }
        guard let window else { return self }
        var live = self
        if let state = ZenAX.attribute(window, kAXMinimizedAttribute) as? Bool {
            live.minimized = state
        } else if ZenAX.attribute(window, kAXRoleAttribute) == nil {
            // A closed window has no role. Some live windows just lack a minimize button.
            return nil
        }
        let rule = filters.rules[appID]
        if !query.isEmpty || rule?.titleContains.isEmpty == false {
            live.title = ZenAX.attribute(window, kAXTitleAttribute) as? String ?? ""
        }
        if filters.hideFullscreen || rule?.skipFullscreen == true {
            live.fullscreen = ZenAX.attribute(window, "AXFullScreen") as? Bool ?? fullscreen
        }
        if filters.screen != nil || visible != nil {
            live.bounds = ZenAX.frame(window)
            live.onVisibleSpace = visible?.contains(pid, live.bounds) ?? false
        }
        return live
    }

    func isFocusedTarget() -> Bool? {
        guard !app.isTerminated, let front = NSWorkspace.shared.frontmostApplication,
              front != .current else { return nil }
        guard front.processIdentifier == pid else { return false }
        guard let window else { return true }
        guard ZenPermissions.live.isTrusted else { return nil }
        let root = AXUIElementCreateApplication(pid)
        ZenAX.setTimeout(0.04, on: root)
        guard let focused = ZenAX.element(root, kAXFocusedWindowAttribute) else { return nil }
        return CFEqual(window, focused)
    }

    func focus() {
        guard !app.isTerminated else { NSSound.beep(); return }
        app.unhide()
        if let window, minimized {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        app.activate(options: [])
        if let window {
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            if AXUIElementPerformAction(window, kAXRaiseAction as CFString) != .success {
                NSSound.beep()
            }
        }
    }

    func toggleMinimize() {
        guard let window, let current = ZenAX.attribute(window, kAXMinimizedAttribute) as? Bool,
              AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString,
            current ? kCFBooleanFalse : kCFBooleanTrue) == .success else {
            NSSound.beep()
            return
        }
    }
}

// Only accessed on the inventory queue. Keep a bounded history of AX identities,
// so changes to a document title do not reset its position.
final class Inventory {
    private(set) var focusedFullscreen = false
    private var history: [AXUIElement] = []
    private var recentApps: [pid_t] = []

    func observe(_ pid: pid_t, trusted: Bool) -> Bool {
        focusedFullscreen = false
        let changed = recentApps.first != pid
        if changed {
            recentApps.removeAll { $0 == pid }
            recentApps.insert(pid, at: 0)
            recentApps = Array(recentApps.prefix(128))
        }
        guard trusted else {
            history.removeAll()
            return changed
        }
        let root = AXUIElementCreateApplication(pid)
        ZenAX.setTimeout(0.12, on: root)
        guard let focused = ZenAX.element(root, kAXFocusedWindowAttribute) else { return changed }
        ZenAX.setTimeout(0.12, on: focused)
        focusedFullscreen = ZenAX.attribute(focused, "AXFullScreen") as? Bool ?? false
        if let first = history.first, CFEqual(first, focused) { return changed }
        history.removeAll { CFEqual($0, focused) }
        history.insert(focused, at: 0)
        history = Array(history.prefix(128))
        return true
    }

    func scan(trusted: Bool, locate: Bool, visibleOnly: Bool, multipleDisplays: Bool) -> [Entry] {
        // Obtain the live objects on the scan queue only when a scan is needed.
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0 != .current
        }
        let visible = trusted && visibleOnly ? VisibleWindows() : nil
        var rows: [Entry] = []
        for app in apps {
            let root = AXUIElementCreateApplication(app.processIdentifier)
            ZenAX.setTimeout(0.12, on: root)
            let windows = trusted ? ZenAX.attribute(root, kAXWindowsAttribute) as? [AXUIElement] : nil
            let start = rows.count
            for window in windows ?? [] {
                ZenAX.setTimeout(0.12, on: window)
                let role = ZenAX.attribute(window, kAXSubroleAttribute) as? String
                if role == kAXFloatingWindowSubrole { continue }
                let frame = locate || visibleOnly ? ZenAX.frame(window) : nil
                rows.append(Entry(fullscreen: ZenAX.attribute(window, "AXFullScreen") as? Bool ?? false,
                    bounds: frame, onVisibleSpace: visible?.contains(app.processIdentifier, frame) ?? false,
                    app: app, window: window,
                    title: ZenAX.attribute(window, kAXTitleAttribute) as? String ?? "",
                    minimized: ZenAX.attribute(window, kAXMinimizedAttribute) as? Bool ?? false))
            }
            if rows.count == start {
                rows.append(Entry(app: app, window: nil, title: "", minimized: false))
            }
        }
        // Read extra AX geometry only for duplicate titles, off the main thread.
        if trusted && multipleDisplays && !locate && !visibleOnly {
            for group in Entry.duplicateTitles(in: rows) {
                for index in group {
                    if let window = rows[index].window { rows[index].bounds = ZenAX.frame(window) }
                }
            }
        }
        func rank(_ row: Entry) -> Int {
            if let window = row.window, let i = history.firstIndex(where: { CFEqual($0, window) }) {
                return i
            }
            return history.count + (recentApps.firstIndex(of: row.pid) ?? recentApps.count)
        }
        return rows.sorted { rank($0) < rank($1) }
    }
}
