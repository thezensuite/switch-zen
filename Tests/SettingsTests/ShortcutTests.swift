import AppKit
import Carbon.HIToolbox
import DeckCore
import SwiftUI
import XCTest
import ZenUI
import ZenSystem
@testable import SwitchZenModule

final class ShortcutTests: XCTestCase {
    @MainActor func testLeavingHeldModeAcceptsTheFirstCharacterWithoutAnotherClick() throws {
        _ = NSApplication.shared
        let services = ZenServices(previewLogin: .off, trusted: true, updates: .unavailable)
        let owner = Controller(preview: services)
        defer { owner.dismiss() }
        owner.deck.trusted = true
        owner.deck.commandHeld = true
        owner.deck.held = true
        owner.deck.displayFrame = CGRect(x: 0, y: 0, width: 1280, height: 800)
        owner.stopHolding()
        let host = try XCTUnwrap(owner.panel.contentView)
        let editor = try XCTUnwrap(owner.panel.firstResponder as? NSTextView)
        XCTAssertTrue(editor.isFieldEditor)
        editor.insertText("z", replacementRange: editor.selectedRange())
        XCTAssertEqual(owner.deck.query, "z")
        SearchEditing.focus(in: owner.panel, host: host)
        XCTAssertEqual(editor.selectedRange(), NSRange(location: 1, length: 0))
        editor.insertText("t", replacementRange: editor.selectedRange())
        XCTAssertEqual(owner.deck.query, "zt")

        // Finishing an earlier click must never refocus a replaced or dismissed palette.
        owner.dismiss()
        SearchEditing.focus(in: owner.panel, host: host)
        XCTAssertFalse(owner.panel.firstResponder === editor)
        XCTAssertNil(owner.panel.contentView)
    }

    @MainActor func testSearchSelectAllUsesOnlyTheFocusedEditor() throws {
        _ = NSApplication.shared
        let panel = ZenPanel()
        panel.isReleasedWhenClosed = false
        defer { panel.close() }
        let deck = Deck()
        let layout = StripLayout(count: 0, screenWidth: 1280, showsSearchBar: true)
        let query = "Switch \u{D55C}\u{AE00} 👩‍💻"
        deck.query = query
        let host = NSHostingView(rootView: Palette(deck: deck, layout: layout))
        panel.setContentSize(host.fittingSize)
        panel.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        try focusSearchField(in: host, panel: panel)
        let editor = try XCTUnwrap(panel.firstResponder as? NSTextView)
        XCTAssertEqual(editor.string, deck.query)
        let wholeText = NSRange(location: 0, length: deck.query.utf16.count)
        for letter in ["a", "\u{3141}"] {
            let event = try key(letter, flags: .command)
            editor.setSelectedRange(NSRange(location: 1, length: 0))
            XCTAssertFalse(SearchEditing.handle(event, in: panel, held: true))
            XCTAssertEqual(editor.selectedRange().length, 0)
            XCTAssertTrue(SearchEditing.handle(event, in: panel, held: false))
            XCTAssertEqual(editor.selectedRange(), wholeText)
        }
        XCTAssertEqual(deck.query, editor.string)
        editor.undoManager?.beginUndoGrouping()
        editor.insertText("replacement", replacementRange: editor.selectedRange())
        editor.undoManager?.endUndoGrouping()
        XCTAssertEqual(editor.string, "replacement")
        XCTAssertEqual(deck.query, "replacement")
        XCTAssertTrue(SearchEditing.handle(try key("z", flags: .command), in: panel, held: false))
        XCTAssertEqual(deck.query, query)
        XCTAssertTrue(SearchEditing.handle(try key("Z", flags: [.command, .shift]), in: panel, held: false))
        XCTAssertEqual(deck.query, "replacement")
        for flags: NSEvent.ModifierFlags in [[], .option, [.command, .shift], [.command, .control]] {
            XCTAssertFalse(SearchEditing.handle(try key("a", flags: flags), in: panel, held: false))
        }
        panel.makeFirstResponder(nil)
        XCTAssertFalse(SearchEditing.handle(try key("a", flags: .command), in: panel, held: false))
    }

    @MainActor private func focusSearchField(in host: NSView, panel: NSPanel) throws {
        func find(_ view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.isEditable { return field }
            return view.subviews.lazy.compactMap(find).first
        }
        let field = try XCTUnwrap(find(host))
        XCTAssertTrue(panel.makeFirstResponder(field))
    }

    @MainActor private func key(_ text: String, flags: NSEvent.ModifierFlags) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
            timestamp: 0, windowNumber: 0, context: nil, characters: text,
            charactersIgnoringModifiers: text, isARepeat: false, keyCode: UInt16(text.lowercased() == "z" ? kVK_ANSI_Z : kVK_ANSI_A)))
    }

    func testBothDirectionsMustRegisterAndReleaseTheCorrectModifier() {
        for shortcut in [SwitcherKey.controlOption, SwitcherKey(kVK_ANSI_K, .option), SwitcherKey(kVK_Tab, .control)] {
            let pair = shortcut.register { modifiers, id in (modifiers, id) }
            XCTAssertEqual(pair?.map { $0.1 }, [1, 2])
            XCTAssertEqual(pair?.map { $0.0 }, [shortcut.modifiers, shortcut.modifiers | UInt32(shiftKey)])
            XCTAssertEqual(shortcut.releaseKey, shortcut.flags == .control ? .control : .option)
            for unavailable: UInt32 in [1, 2] {
                XCTAssertNil(shortcut.register { _, id in id == unavailable ? nil : id })
            }
        }
    }
}

extension ShortcutTests {
    private func press(_ code: Int, flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
            timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: UInt16(code)))
    }

    @MainActor func testRecorderCapturesOneKeyOnlyAndCancelsOnEscapeOrLossOfFocus() throws {
        _ = NSApplication.shared
        let owner = Controller(preview: ZenServices(previewLogin: .off, trusted: true, updates: .unavailable))
        let panel = ZenPanel()
        panel.isReleasedWhenClosed = false
        defer { panel.close() }
        let button = RecordButton()
        panel.contentView = button
        button.owner = owner
        button.slot = .alternate
        var saved: [SwitcherKey] = []
        button.commit = { saved.append($0) }
        let event = try press(kVK_ANSI_K, flags: [.command, .option, .capsLock])
        button.begin()
        XCTAssertTrue(owner.recorder === button)
        button.record(event)
        button.record(event)
        XCTAssertNil(owner.recorder)
        XCTAssertEqual(saved, [SwitcherKey(kVK_ANSI_K, [.command, .option])])
        button.begin()
        button.record(try press(kVK_Escape))
        button.begin()
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: panel)
        button.record(event)
        XCTAssertNil(owner.recorder)
        XCTAssertEqual(saved.count, 1)
        button.slot = .search
        button.begin()
        button.record(try press(kVK_ANSI_F, flags: .command))
        XCTAssertEqual(saved.last, SwitcherKey(kVK_ANSI_F))
    }

    @MainActor func testCustomShortcutsAreScopedAndPreservePreviousChoices() throws {
        _ = NSApplication.shared
        let name = "test.shortcuts." + UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        store.set("⌥Tab", forKey: "alternateShortcut")
        store.set(";", forKey: "searchShortcut")
        store.set("↑", forKey: "windowShortcut")
        let owner = Controller(preview: ZenServices(previewLogin: .off, trusted: true, updates: .unavailable),
                               defaults: store)
        XCTAssertEqual(owner.alternateShortcut, SwitcherKey(kVK_Tab, .option))
        XCTAssertEqual(owner.searchShortcut, SwitcherKey(kVK_ANSI_Semicolon))
        XCTAssertEqual(owner.windowShortcut, .up)
        let alternate = SwitcherKey(kVK_ANSI_K, [.control, .command])
        let search = SwitcherKey(kVK_ANSI_F)
        let windows = SwitcherKey(kVK_ANSI_W, .shift)
        store.set(alternate.rawValue, forKey: "alternateShortcut")
        store.set(search.rawValue, forKey: "searchShortcut")
        store.set(windows.rawValue, forKey: "windowShortcut")
        let next = Controller(preview: owner.services, defaults: store)
        XCTAssertEqual(next.alternateShortcut, alternate)
        XCTAssertEqual(next.searchShortcut, search)
        XCTAssertEqual(next.windowShortcut, windows)
        XCTAssertNil(SwitcherKey(rawValue: "900:99"))
        XCTAssertNil(SwitcherKey(rawValue: "3:100"))
        let deck = next.deck
        let event = try press(kVK_ANSI_F, flags: .command)
        XCTAssertFalse(deck.matches(search, event))
        deck.held = true
        XCTAssertTrue(deck.matches(search, event))
        XCTAssertFalse(deck.matches(windows, try press(kVK_ANSI_W, flags: .command)))
        XCTAssertTrue(deck.matches(windows, try press(kVK_ANSI_W, flags: [.command, .shift])))
        deck.cycleFlags = alternate.flags
        XCTAssertTrue(deck.matches(search, try press(kVK_ANSI_F, flags: alternate.flags)))
        XCTAssertTrue(deck.matches(search, try press(kVK_ANSI_F, flags: alternate.releaseKey)))
    }

    @MainActor func testConflictsAreRejectedInBothDirections() throws {
        _ = NSApplication.shared
        func conflict(_ slot: ShortcutSlot, _ key: SwitcherKey) -> String? {
            slot.conflict(key, alternate: .controlOption, search: .slash, windows: .down, letters: ["F"])
        }
        XCTAssertNotNil(conflict(.alternate, SwitcherKey(kVK_ANSI_K)))
        XCTAssertNotNil(conflict(.alternate, SwitcherKey(kVK_Tab, .command)))
        XCTAssertNotNil(conflict(.alternate, SwitcherKey(kVK_ANSI_A, .command)))
        XCTAssertNotNil(conflict(.windows, .slash))
        XCTAssertNotNil(conflict(.search, .down))
        XCTAssertNotNil(conflict(.search, SwitcherKey(kVK_ANSI_F)))
        XCTAssertNil(conflict(.alternate, SwitcherKey(kVK_ANSI_K, [.option, .command])))
        XCTAssertNil(conflict(.windows, SwitcherKey(kVK_ANSI_W)))
        let picker = AppLetters.picker(for: "test.Files", rules: [:], reserved: ["F"])
        XCTAssertEqual(picker.itemArray.first { $0.representedObject as? String == "F" }?.isEnabled, false)
        let withShift = SwitcherKey(kVK_ANSI_K, [.command, .shift])
        XCTAssertEqual(withShift.register { _, id in id }, [1])
        XCTAssertEqual(withShift.releaseKey, .command)
    }
}

extension ShortcutTests {
    @MainActor func testSettingsWriteTheNewKeyAndKeepItAfterConflict() throws {
        _ = NSApplication.shared
        let name = "test.settings." + UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        let services = ZenServices(previewLogin: .off, trusted: true, updates: .unavailable)
        let owner = Controller(preview: services, defaults: store)
        let panel = ZenPanel()
        panel.isReleasedWhenClosed = false
        defer { panel.close() }
        let view = SwitcherSettings(owner: owner, services: services).defaultAppStorage(store)
        let host = NSHostingView(rootView: view)
        panel.setContentSize(host.fittingSize)
        panel.contentView = host
        func layout() {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        func find(_ view: NSView, _ slot: ShortcutSlot) -> RecordButton? {
            if let button = view as? RecordButton, button.slot == slot { return button }
            return view.subviews.lazy.compactMap { find($0, slot) }.first
        }
        for _ in 0..<3 { layout() }
        let search = try XCTUnwrap(find(host, .search))
        search.begin()
        search.record(try press(kVK_ANSI_F))
        layout()
        XCTAssertEqual(owner.searchShortcut, SwitcherKey(kVK_ANSI_F))
        let windows = try XCTUnwrap(find(host, .windows))
        windows.begin()
        windows.record(try press(kVK_ANSI_F))
        layout()
        XCTAssertEqual(owner.windowShortcut, .down)
        windows.begin()
        windows.record(try press(kVK_ANSI_W))
        layout()
        XCTAssertEqual(owner.windowShortcut, SwitcherKey(kVK_ANSI_W))
        XCTAssertNil(owner.recorder)
    }
}
