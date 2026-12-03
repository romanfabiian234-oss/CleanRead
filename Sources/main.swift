import AppKit
import ApplicationServices
import Carbon

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var statusLine: NSMenuItem!
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var settingsTimer: Timer?
    private var shortcut: SpeechShortcut?
    private var gate = ShortcutGate()
    private let selection = SelectionReader()
    private let speech = SystemSpeechBridge()
    private var busy = false
    private var enabled = true
    private var statusObserver: NSObjectProtocol?
    private var tapPlacement = "none"
    private var interceptions = 0
    private var cleanedSelections = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "text.bubble", accessibilityDescription: "CleanRead")
        let menu = NSMenu()
        statusLine = NSMenuItem(title: "CleanRead", action: nil, keyEquivalent: "")
        menu.addItem(statusLine)
        add(menu, "Фильтрация включена", #selector(toggleEnabled)).state = .on
        menu.addItem(.separator())
        add(menu, "Читать из буфера обмена", #selector(readClipboard))
        add(menu, "Состояние и доступ…", #selector(showStatus))
        add(menu, "Разрешить Универсальный доступ…", #selector(requestAccess))
        menu.addItem(.separator())
        add(menu, "Завершить CleanRead", #selector(quit))
        statusItem.menu = menu
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        refreshSettings()
        statusObserver = DistributedNotificationCenter.default().addObserver(
            forName: .init("CleanRead.status.request"), object: nil, queue: .main) { [weak self] note in
                guard let self, let token = note.object as? String, UUID(uuidString: token) != nil else { return }
                var snapshot: [String: Any] = [
                    "version": "1.1.0", "trusted": AXIsProcessTrusted(), "tapPlacement": self.tapPlacement,
                    "tapEnabled": self.tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false,
                    "interceptions": self.interceptions, "cleanedSelections": self.cleanedSelections,
                    "selectionMethod": self.selection.lastMethod, "nativeForwards": self.speech.forwardedCount,
                    "state": self.statusLine.title, "busy": self.busy
                ]
                if let shortcut = self.shortcut { snapshot["keyCode"] = Int(shortcut.keyCode); snapshot["modifiers"] = Int(shortcut.modifiers) }
                DistributedNotificationCenter.default().postNotificationName(.init("CleanRead.status.response"),
                    object: token, userInfo: snapshot, deliverImmediately: true)
            }
        settingsTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refreshSettings() }
        // No text window, activation or permission popup at launch.
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }
    private func setStatus(_ text: String) {
        statusLine.title = text
        statusItem.button?.toolTip = "CleanRead: " + text
    }
    private func refreshSettings() {
        shortcut = enabled ? SpeechShortcut.current() : nil
        if !enabled { setStatus("Фильтрация выключена"); return }
        guard AXIsProcessTrusted() else { setStatus("Нужен Универсальный доступ"); return }
        if tap == nil { installTap() }
        guard tap != nil else { setStatus("Не удалось подключить фильтр клавиши"); return }
        if shortcut == nil { setStatus("Проверьте клавишу чтения в настройках macOS") }
        else if !busy { setStatus("Активен · системная клавиша чтения") }
    }
    private func installTap() {
        let events = CGEventMask(1 << CGEventType.keyDown.rawValue) | CGEventMask(1 << CGEventType.keyUp.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            return Unmanaged<AppDelegate>.fromOpaque(context).takeUnretainedValue().filter(type: type, event: event)
        }
        let context = Unmanaged.passUnretained(self).toOpaque()
        tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: events, callback: callback, userInfo: context)
        if tap != nil { tapPlacement = "HID" }
        if tap == nil {
            tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                    eventsOfInterest: events, callback: callback, userInfo: context)
            if tap != nil { tapPlacement = "session" }
        }
        guard let tap else { return }
        tapSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        if let tapSource { CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        CGEvent.tapEnable(tap: tap, enable: true)
    }
    private func filter(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            gate.reset()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard type == .keyDown || type == .keyUp else { return Unmanaged.passUnretained(event) }
        var modifiers: UInt32 = 0
        if event.flags.contains(.maskCommand) { modifiers |= UInt32(cmdKey) }
        if event.flags.contains(.maskShift) { modifiers |= UInt32(shiftKey) }
        if event.flags.contains(.maskAlternate) { modifiers |= UInt32(optionKey) }
        if event.flags.contains(.maskControl) { modifiers |= UInt32(controlKey) }
        let decision = gate.decide(key: UInt16(event.getIntegerValueField(.keyboardEventKeycode)), modifiers: modifiers,
            down: type == .keyDown, repeated: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
            ownEvent: event.getIntegerValueField(.eventSourceUserData) == SystemSpeechBridge.eventMarker,
            shortcut: shortcut, busy: busy)
        switch decision {
        case .pass: return Unmanaged.passUnretained(event)
        case .consume: return nil
        case .read:
            interceptions += 1
            guard let shortcut, let source = NSWorkspace.shared.frontmostApplication else {
                gate.reset(); return Unmanaged.passUnretained(event)
            }
            busy = true
            // Keep the event tap callback short: no AX calls or text processing here.
            DispatchQueue.main.async { [weak self] in self?.readSelection(from: source, shortcut: shortcut) }
            return nil
        }
    }
    private func readSelection(from source: NSRunningApplication, shortcut: SpeechShortcut) {
        selection.read(from: source) { [weak self] text in
            guard let self else { return }
            guard let text, !text.isEmpty else {
                self.busy = false
                self.setStatus("Нет доступного выделения · передано macOS")
                if NSWorkspace.shared.frontmostApplication?.processIdentifier == source.processIdentifier {
                    SystemSpeechBridge.post(shortcut)
                }
                return
            }
            self.read(text, source: source, shortcut: shortcut)
        }
    }
    private func read(_ text: String, source: NSRunningApplication, shortcut: SpeechShortcut) {
        guard text.utf16.count <= TextCleaner.maximumUTF16Length else {
            busy = false; setStatus("Слишком большой текст: максимум 1 млн символов"); return
        }
        let cleaned = TextCleaner.clean(text)
        guard !cleaned.isEmpty else { busy = false; setStatus("После очистки нет текста"); return }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == source.processIdentifier else {
            busy = false; return
        }
        speech.speak(cleaned, shortcut: shortcut, source: source)
        cleanedSelections += 1
        setStatus("Очищено · системное чтение")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.busy = false }
    }
    @objc func toggleEnabled(_ sender: NSMenuItem) {
        enabled.toggle()
        sender.state = enabled ? .on : .off
        refreshSettings()
    }
    @objc func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        refreshSettings()
    }
    @objc func showStatus() {
        let alert = NSAlert()
        alert.messageText = "CleanRead 1.1.0"
        alert.informativeText = "\(statusLine.title)\n\nВыделите текст и нажмите своё сочетание «Произносить выбранное» из настроек macOS. Окно текста не появляется.\n\nЕсли выделение недоступно напрямую, CleanRead временно копирует его и восстанавливает буфер. Менеджер истории буфера может сохранить эту копию."
        alert.addButton(withTitle: "ОК")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
    @objc func readClipboard() {
        guard !busy, let shortcut = SpeechShortcut.current(), AXIsProcessTrusted(),
              let source = NSWorkspace.shared.frontmostApplication,
              let text = NSPasteboard.general.string(forType: .string) else { return }
        busy = true
        read(text, source: source, shortcut: shortcut)
    }
    @objc func readCleanText(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard !busy, AXIsProcessTrusted(), let shortcut = SpeechShortcut.current(),
              let source = NSWorkspace.shared.frontmostApplication,
              let text = pasteboard.string(forType: .string) else {
            error.pointee = "Проверьте доступ CleanRead и системную клавишу чтения."; return
        }
        busy = true
        read(text, source: source, shortcut: shortcut)
    }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        settingsTimer?.invalidate()
        if let statusObserver { DistributedNotificationCenter.default().removeObserver(statusObserver) }
        selection.cancel()
        speech.cancel()
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
    }
}

if CommandLine.arguments.contains("--status") {
    // Read-only process diagnostics; never include source text or clipboard contents.
    let token = UUID().uuidString
    var received = false
    let center = DistributedNotificationCenter.default()
    let observer = center.addObserver(forName: .init("CleanRead.status.response"), object: token, queue: .main) { note in
        if let info = note.userInfo, let data = try? JSONSerialization.data(withJSONObject: info, options: [.prettyPrinted, .sortedKeys]),
           let json = String(data: data, encoding: .utf8) { print(json); received = true }
    }
    center.postNotificationName(.init("CleanRead.status.request"), object: token, userInfo: nil, deliverImmediately: true)
    let deadline = Date().addingTimeInterval(2)
    while !received && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }
    center.removeObserver(observer)
    if !received { print("CleanRead is not running or status is unavailable."); exit(1) }
} else if CommandLine.arguments.contains("--clean") {
    let data = FileHandle.standardInput.readDataToEndOfFile()
    guard data.count <= TextCleaner.maximumUTF16Length * 4,
          let input = String(data: data, encoding: .utf8), input.utf16.count <= TextCleaner.maximumUTF16Length else {
        FileHandle.standardError.write(Data("Expected UTF-8 text up to 1 million UTF-16 units.\n".utf8))
        exit(1)
    }
    print(TextCleaner.clean(input))
} else {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
