import Foundation
import AppKit

let cases: [(String, String, String)] = [
    ("expanded URL", "Код на GitHub (https://example.com/repo). Продолжим.", "Код на GitHub. Продолжим."),
    ("chat URL", "Наш чат (https://chatgpt.com/c/abc?messageId=123).", "Наш чат."),
    ("markdown", "Читайте [дорожную карту](https://example.com/roadmap).", "Читайте дорожную карту."),
    ("nested URL", "Читайте [статью](https://example.com/a_(b)).", "Читайте статью."),
    ("nested expanded", "Статья (https://example.com/a_(b)).", "Статья."),
    ("bare URL", "Сайт https://example.com/path, затем текст.", "Сайт, затем текст."),
    ("angle link", "Начало <https://example.com> конец", "Начало конец"),
    ("www", "Текст (www.example.com/abc).", "Текст."),
    ("domain", "Сайт example.com доступен", "Сайт доступен"),
    ("mail", "Пишите person@example.com сегодня.", "Пишите сегодня."),
    ("code fence", "До.\n```swift\nprint(123)\n```\nПосле.", "До.\n\nПосле."),
    ("tilde fence", "До.\n~~~sh\nrm example\n~~~\nПосле.", "До.\n\nПосле."),
    ("unfinished fence", "Текст.\n```\nsecret", "Текст."),
    ("inline code", "Сохрани `fixed4` и **LoRA**.", "Сохрани fixed4 и LoRA."),
    ("headings", "# Заголовок\n- Первый\n- Второй", "Заголовок\nПервый\nВторой"),
    ("numbers", "Mac mini M6, 32 ГБ, 7–10 ГБ; INT8, V52, 1.4B, $10.76, 17/24.", "Mac mini M6, 32 ГБ, 7–10 ГБ; INT8, V52, 1.4B, $10.76, 17/24."),
    ("Cyrillic", "Український текст, русский текст. 日本語.", "Український текст, русский текст. 日本語."),
    ("hash", "Коммит 0123456789abcdef0123456789abcdef01234567 готов.", "Коммит готов."),
    ("UUID", "ID 11223344-5566-7788-9900-aabbccddeeff удалён.", "ID удалён."),
    ("path", "Файл /Users/example/project/main.swift готов.", "Файл готов."),
    ("normal parentheses", "Голос (русский), версия (1.4).", "Голос (русский), версия (1.4)."),
    ("empty", "", ""),
    ("link only", "https://example.com", ""),
    ("whitespace", "  Один  два \n\n\n три  ", "Один два\n\nтри"),
    ("table", "| Имя | Число |\n| --- | --- |\n| Mac | 32 |", "Имя; Число\n\nMac; 32"),
    ("reference", "[План][a]\n\n[a]: https://example.com", "План"),
    ("image", "![Схема](https://example.com/a.png)", "Схема"),
    ("plain operators", "2 * 3 = 6; a_b; C++; #123", "2 * 3 = 6; a_b; C++; #123"),
    ("symbol separator", "Начало\n---\nКонец", "Начало\n\nКонец")
]
var failures = 0
if CommandLine.arguments.contains("--clipboard") {
    // A private, named pasteboard: the user's system clipboard is never touched.
    let board = NSPasteboard(name: .init("CleanRead.tests." + UUID().uuidString))
    let item = NSPasteboardItem()
    item.setString("original text", forType: .string)
    item.setString("<b>original text</b>", forType: .html)
    board.clearContents()
    board.writeObjects([item])
    if let snapshot = SelectionReader.ClipboardSnapshot(board) {
        board.clearContents()
        board.setString("temporary copy", forType: .string)
        let copyCount = board.changeCount
        snapshot.restore(board, ifUnchanged: copyCount)
        if board.string(forType: .string) != "original text" || board.string(forType: .html) != "<b>original text</b>" {
            print("FAIL clipboard representation restoration"); failures += 1
        }
        let priorCount = board.changeCount
        board.clearContents()
        board.setString("newer user data", forType: .string)
        snapshot.restore(board, ifUnchanged: priorCount)
        if board.string(forType: .string) != "newer user data" { print("FAIL newer clipboard preservation"); failures += 1 }
    } else { print("FAIL clipboard snapshot"); failures += 1 }
    board.clearContents()
    let empty = SelectionReader.ClipboardSnapshot(board)!
    board.setString("temporary", forType: .string)
    empty.restore(board, ifUnchanged: board.changeCount)
    if board.string(forType: .string) != nil { print("FAIL empty clipboard restoration"); failures += 1 }
    board.releaseGlobally()
    print("Private pasteboard restoration checks: \(failures == 0 ? "PASS" : "FAIL")")
}
var gate = ShortcutGate()
let systemShortcut = SpeechShortcut.decode(2092)!
func checkGate(_ expected: ShortcutGate.Decision, key: UInt16 = 44, modifiers: UInt32 = 2048,
               down: Bool = true, repeated: Bool = false, own: Bool = false,
               shortcut: SpeechShortcut? = systemShortcut, busy: Bool = false) {
    let actual = gate.decide(key: key, modifiers: modifiers, down: down, repeated: repeated,
                             ownEvent: own, shortcut: shortcut, busy: busy)
    if actual != expected { print("FAIL shortcut gate: \(actual), expected \(expected)"); failures += 1 }
}
checkGate(.pass, key: 15, modifiers: 6144) // obsolete Control+Option+R
checkGate(.pass, modifiers: 0) // ordinary slash
checkGate(.pass, modifiers: 2560) // extra Shift must not match
checkGate(.read)
checkGate(.consume, repeated: true)
checkGate(.pass, own: true) // replay to macOS must not recurse
checkGate(.pass, down: false, own: true)
checkGate(.consume, modifiers: 0, down: false) // released modifier before the key
checkGate(.read)
checkGate(.consume, down: false, shortcut: nil) // setting disabled while key held
checkGate(.pass, shortcut: nil)
checkGate(.consume, busy: true)
checkGate(.consume, down: false)
checkGate(.read, key: 53, shortcut: SpeechShortcut.decode(2101))
gate.reset()
checkGate(.pass, key: 53, down: false)
print("15 shortcut gate transitions checked")
if SpeechShortcut.decode(2092)?.keyCode != 44 || SpeechShortcut.decode(2092)?.modifiers != 2048 { failures += 1 }
if SpeechShortcut.decode(2101)?.keyCode != 53 { failures += 1 }
for invalid in [-1, 44, 0, 0xFFFF, 0x80000000] {
    if SpeechShortcut.decode(invalid) != nil { print("FAIL unsafe shortcut \(invalid)"); failures += 1 }
}
if CommandLine.arguments.contains("--preferences") {
    if let current = SpeechShortcut.current() {
        print("System speech shortcut: keyCode=\(current.keyCode), Carbon modifiers=\(current.modifiers)")
    } else { print("System speech shortcut unavailable") }
}
for (name, input, expected) in cases {
    let result = TextCleaner.clean(input)
    if result != expected {
        print("FAIL \(name): \(String(reflecting: result)); expected \(String(reflecting: expected))")
        failures += 1
    }
    if TextCleaner.clean(result) != result {
        print("FAIL idempotence: \(name)")
        failures += 1
    }
}
let large = String(repeating: "Текст (https://example.com/path).\n", count: 10_000)
let start = Date()
let cleaned = TextCleaner.clean(large)
if cleaned.contains("https") || !cleaned.contains("Текст.") { failures += 1 }
print("\(cases.count) cases + idempotence + large input (\(large.utf16.count) units, \(String(format: "%.3f", Date().timeIntervalSince(start)))s): \(failures == 0 ? "PASS" : "FAIL")")
exit(failures == 0 ? 0 : 1)
