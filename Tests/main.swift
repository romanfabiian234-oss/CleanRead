import Foundation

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
