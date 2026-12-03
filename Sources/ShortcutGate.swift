import Foundation

/// Keeps only the state of the configured shortcut, never ordinary keystrokes.
struct ShortcutGate {
    enum Decision { case pass, consume, read }
    private var heldKey: UInt16?

    mutating func decide(key: UInt16, modifiers: UInt32, down: Bool, repeated: Bool,
                         ownEvent: Bool, shortcut: SpeechShortcut?, busy: Bool) -> Decision {
        if ownEvent { return .pass }
        if !down {
            guard heldKey == key else { return .pass }
            heldKey = nil
            return .consume
        }
        if heldKey == key { return .consume }
        guard let shortcut, key == shortcut.keyCode, modifiers == shortcut.modifiers else { return .pass }
        heldKey = key
        return repeated || busy ? .consume : .read
    }
    mutating func reset() { heldKey = nil }
}
