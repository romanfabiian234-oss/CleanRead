import AppKit
import ApplicationServices
import Carbon

/// An off-screen accessibility text source for the native Read & Speak controller.
/// macOS has no public API accepting replacement text for Speak Selection.
final class SystemSpeechBridge {
    private(set) var forwardedCount = 0
    static let eventMarker: Int64 = 0x434C524453504348
    private final class TextSourceWindow: NSWindow {
        override var canBecomeKey: Bool { true }
    }
    private let window: NSWindow
    private let editor: NSTextView
    private var generation = 0

    init() {
        window = TextSourceWindow(contentRect: NSRect(x: -20000, y: -20000, width: 640, height: 480),
                                  styleMask: .borderless, backing: .buffered, defer: false)
        window.title = "CleanRead"
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.isExcludedFromWindowsMenu = true
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 640, height: 480))
        editor.isRichText = false
        editor.isEditable = false
        editor.isSelectable = true
        editor.isAutomaticLinkDetectionEnabled = false
        window.contentView = editor
    }

    func speak(_ text: String, shortcut: SpeechShortcut, source: NSRunningApplication) {
        generation += 1
        let request = generation
        editor.string = text
        NSApp.activate(ignoringOtherApps: true)
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(editor)
        editor.selectAll(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, request == self.generation else { return }
            guard NSApp.isActive, self.window.isKeyWindow else { self.finish(source); return }
            Self.post(shortcut)
            self.forwardedCount += 1
            // Read & Speak obtains its own copy of the accessibility selection.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self] in
                guard let self, request == self.generation else { return }
                self.finish(source)
            }
        }
    }

    private func finish(_ source: NSRunningApplication) {
        // Never pull the user back after they deliberately switched applications.
        if NSApp.isActive, !source.isTerminated { source.activate(options: []) }
        // Keep the AX source ordered off-screen for the entire native reading.
        // Ordering it out invalidates the native reader's selection mid-sentence.
    }

    func cancel() {
        generation += 1
        window.orderOut(nil)
        editor.string = ""
    }

    static func post(_ shortcut: SpeechShortcut) {
        postKey(shortcut.keyCode, flags: shortcut.eventFlags)
    }

    static func postKey(_ key: CGKeyCode, flags: CGEventFlags) {
        guard let source = CGEventSource(stateID: .privateState) else { return }
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: isDown) else { return }
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: eventMarker)
            event.post(tap: .cghidEventTap)
        }
    }
}

extension SpeechShortcut {
    var eventFlags: CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers & UInt32(cmdKey) != 0 { flags.insert(.maskCommand) }
        if modifiers & UInt32(shiftKey) != 0 { flags.insert(.maskShift) }
        if modifiers & UInt32(optionKey) != 0 { flags.insert(.maskAlternate) }
        if modifiers & UInt32(controlKey) != 0 { flags.insert(.maskControl) }
        return flags
    }
}
