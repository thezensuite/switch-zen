import AppKit
import Carbon.HIToolbox

struct SwitcherKey: RawRepresentable, Equatable {
    typealias Flags = NSEvent.ModifierFlags
    static let supported: Flags = [.command, .option, .control, .shift]
    static let controlOption = Self(kVK_Tab, [.control, .option])
    static let slash = Self(kVK_ANSI_Slash)
    static let down = Self(kVK_DownArrow)
    static let up = Self(kVK_UpArrow)

    let code: UInt16
    let flags: Flags

    init(_ code: Int, _ flags: Flags = []) {
        self.code = UInt16(code)
        self.flags = flags.intersection(Self.supported)
    }

    // Keep the old picker values readable without rewriting the user's preferences.
    init?(rawValue: String) {
        switch rawValue {
        case "⌃⌥Tab": self = .controlOption
        case "⌥Tab": self.init(kVK_Tab, .option)
        case "⌃Tab": self.init(kVK_Tab, .control)
        case "/": self = .slash
        case ";": self.init(kVK_ANSI_Semicolon)
        case "'": self.init(kVK_ANSI_Quote)
        case "↓": self = .down
        case "↑": self = .up
        default:
            let parts = rawValue.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, let key = UInt16(parts[0]), key < 128,
                  let mask = UInt(parts[1]), mask & ~Self.supported.rawValue == 0 else { return nil }
            self.init(Int(key), Flags(rawValue: mask))
        }
    }

    var rawValue: String { "\(code):\(flags.rawValue)" }

    var modifiers: UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        return result
    }

    var releaseKey: Flags {
        if flags.contains(.option) { return .option }
        return flags.contains(.control) ? .control : .command
    }

    // Never claim an unrelated second global combination if Shift is already in use.
    func register<Key>(_ bind: (UInt32, UInt32) -> Key?) -> [Key]? {
        guard !flags.intersection([.control, .option, .command]).isEmpty,
              let forward = bind(modifiers, 1) else { return nil }
        if flags.contains(.shift) { return [forward] }
        guard let backward = bind(modifiers | UInt32(shiftKey), 2) else { return nil }
        return [forward, backward]
    }

    func overlapsCommandTabAction(_ action: SwitcherKey) -> Bool {
        guard code == action.code else { return false }
        let held = action.flags.union(.command)
        return held == flags || held == flags.union(.shift)
    }

    private static let names: [UInt16: String] = [
        36: "Return", 48: "Tab", 49: "Space", 51: "⌫", 53: "Esc", 76: "Enter",
        114: "Help", 115: "Home", 116: "Page Up", 117: "⌦", 119: "End", 121: "Page Down",
        123: "←", 124: "→", 125: "↓", 126: "↑"
    ]
    private static let functions: [UInt16] = [
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90
    ]

    var keyName: String {
        if let name = Self.names[code] { return name }
        if let i = Self.functions.firstIndex(of: code) { return "F\(i + 1)" }
        guard let cg = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true) else { return "" }
        cg.flags = []
        guard let key = NSEvent(cgEvent: cg) else { return "" }
        return AppLetters.letter(for: key) ?? key.charactersIgnoringModifiers?.uppercased() ?? ""
    }

    var label: String {
        (flags.contains(.control) ? "⌃" : "") + (flags.contains(.option) ? "⌥" : "") +
        (flags.contains(.shift) ? "⇧" : "") + (flags.contains(.command) ? "⌘" : "") + keyName
    }

    var name: String { self == .down ? "Down Arrow" : self == .up ? "Up Arrow" : label }
}

enum ShortcutSlot: String, CaseIterable {
    case alternate = "Alternate switcher"
    case search = "Search"
    case windows = "Show windows during ⌘Tab"

    var initial: SwitcherKey {
        switch self {
        case .alternate: .controlOption
        case .search: .slash
        case .windows: .down
        }
    }

    func capture(_ event: NSEvent) -> SwitcherKey {
        // Command is held already in the system switcher.
        let flags = self == .alternate ? event.modifierFlags : event.modifierFlags.subtracting(.command)
        return SwitcherKey(Int(event.keyCode), flags)
    }

    func conflict(_ key: SwitcherKey, alternate: SwitcherKey, search: SwitcherKey,
                  windows: SwitcherKey, letters: Set<String>) -> String? {
        guard !key.keyName.isEmpty, key.code != kVK_Escape else { return "Choose another key." }
        if self == .alternate {
            guard !key.flags.intersection([.command, .control, .option]).isEmpty else {
                return "Include Command, Option or Control."
            }
            if key.flags.subtracting(.shift) == .command,
               ["Tab", "A", "C", "V", "X", "Z", "Q", "M", ","].contains(key.keyName) {
                return "This shortcut is reserved for macOS or editing."
            }
            if key.code == search.code { return "Already used for search." }
            if key.overlapsCommandTabAction(windows) { return "Already used to show windows." }
        } else {
            if [kVK_Return, kVK_Tab, kVK_LeftArrow, kVK_RightArrow, kVK_ANSI_Comma, kVK_ANSI_M,
                kVK_ANSI_KeypadEnter].contains(Int(key.code)) {
                return "This key is used by the switcher."
            }
            if (self == .search && key.code == alternate.code) || alternate.overlapsCommandTabAction(key) {
                return "Already used to switch apps."
            }
            if (self == .search ? windows : search) == key { return "Already used by another shortcut." }
        }
        if letters.contains(key.keyName) { return "This letter is assigned in App Rules." }
        return nil
    }
}

// A nonactivating panel has no Edit menu to dispatch these key equivalents.
// Only target its own field editor. Held switcher letters belong to the deck.
@MainActor
enum SearchEditing {
    static func focus(in panel: NSPanel, host: NSView) {
        guard panel.contentView === host else { return }
        func searchField(in view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.isEditable { return field }
            return view.subviews.lazy.compactMap(searchField).first
        }
        host.layoutSubtreeIfNeeded()
        guard let field = searchField(in: host), field.window === panel,
              field.currentEditor() == nil else { return }
        panel.makeFirstResponder(field)
    }

    static func handle(_ event: NSEvent, in panel: NSPanel, held: Bool) -> Bool {
        guard !held, event.type == .keyDown, let editor = panel.firstResponder as? NSTextView,
              editor.isFieldEditor, editor.window === panel else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard modifiers == .command || modifiers == [.command, .shift] else { return false }
        let key = AppLetters.letter(for: event)
        if modifiers.contains(.shift) {
            guard key == "Z" else { return false }
            if let undo = editor.undoManager, undo.canRedo {
                undo.redo()
                editor.didChangeText()
            }
            return true
        }
        switch key {
        case "A": editor.selectAll(nil)
        case "C": editor.copy(nil)
        case "X": editor.cut(nil)
        case "V": editor.paste(nil)
        case "Z":
            // Undo updates the field editor but SwiftUI can otherwise retain the old query.
            if let undo = editor.undoManager, undo.canUndo {
                undo.undo()
                editor.didChangeText()
            }
        default: return false
        }
        return true
    }
}
