import Foundation

struct SpeechShortcut: Equatable {
    let keyCode: UInt16
    let modifiers: UInt32

    // Read & Speak stores a legacy Carbon combination (modifiers | keyCode).
    // This preference is not a public API: fail closed for an unknown layout.
    static func decode(_ value: Int) -> SpeechShortcut? {
        let allowed = 0x0100 | 0x0200 | 0x0800 | 0x1000
        guard value >= 0, value & ~(allowed | 0x7F) == 0,
              value & allowed != 0 else { return nil }
        return SpeechShortcut(keyCode: UInt16(value & 0x7F), modifiers: UInt32(value & allowed))
    }

    static func current() -> SpeechShortcut? {
        CFPreferencesAppSynchronize("com.apple.speech.synthesis.general.prefs" as CFString)
        guard let domain = UserDefaults.standard.persistentDomain(forName: "com.apple.speech.synthesis.general.prefs"),
              (domain["SpokenUIUseSpeakingHotKeyFlag"] as? NSNumber)?.boolValue == true,
              let value = domain["SpokenUIUseSpeakingHotKeyCombo"] as? NSNumber else { return nil }
        return decode(value.intValue)
    }
}
