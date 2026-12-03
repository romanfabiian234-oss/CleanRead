import AppKit
import ApplicationServices
import Carbon

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var window: NSWindow!
    private var editor: NSTextView!
    private var message: NSTextField!
    private var hotKey: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private var pendingSpeech: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        buildMenu()
        buildWindow()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "text.bubble", accessibilityDescription: "CleanRead")
        let menu = NSMenu()
        add(menu, "Читать выделенное  ⌃⌥R", #selector(readSelection))
        add(menu, "Читать из буфера обмена", #selector(readClipboard))
        add(menu, "Открыть CleanRead", #selector(showWindow))
        menu.addItem(.separator())
        add(menu, "Доступ к Универсальному доступу…", #selector(requestAccess))
        add(menu, "Завершить CleanRead", #selector(quit))
        statusItem.menu = menu
        installHotKey()
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        if CommandLine.arguments.contains("--demo") {
            present("Пример: **чистое чтение**. Код на GitHub (https://example.com/project). Mac mini, 32 ГБ, веса 7–10 ГБ.", speak: false)
        } else { showWindow() }
    }

    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
    }

    private func buildMenu() {
        let main = NSMenu()
        let application = NSMenuItem()
        let appMenu = NSMenu()
        let quitItem = NSMenuItem(title: "Завершить CleanRead", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        appMenu.addItem(quitItem)
        application.submenu = appMenu
        main.addItem(application)
        let edit = NSMenuItem()
        let editMenu = NSMenu(title: "Правка")
        for (title, selector, key) in [
            ("Отменить", Selector(("undo:")), "z"),
            ("Вырезать", #selector(NSText.cut(_:)), "x"),
            ("Копировать", #selector(NSText.copy(_:)), "c"),
            ("Вставить", #selector(NSText.paste(_:)), "v"),
            ("Выделить всё", #selector(NSText.selectAll(_:)), "a")
        ] {
            editMenu.addItem(NSMenuItem(title: title, action: selector, keyEquivalent: key))
        }
        edit.submenu = editMenu
        main.addItem(edit)
        NSApp.mainMenu = main
    }

    private func buildWindow() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 680, height: 460),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "CleanRead — чистое чтение"
        window.isReleasedWhenClosed = false
        window.center()
        let root = NSView()
        window.contentView = root
        let title = NSTextField(labelWithString: "Выделите текст в приложении и нажмите ⌃⌥R")
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        let detail = NSTextField(wrappingLabelWithString: "Ссылки и технический шум убираются локально. Названия, числа и обычный текст сохраняются. Озвучивает системное «Произносить выбранное» с вашим сочетанием клавиш из настроек macOS.")
        detail.textColor = .secondaryLabelColor
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        editor = NSTextView()
        editor.isRichText = false
        editor.isAutomaticLinkDetectionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.font = .systemFont(ofSize: 18)
        editor.textContainerInset = NSSize(width: 14, height: 14)
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        scroll.documentView = editor
        message = NSTextField(wrappingLabelWithString: "Вставьте текст сюда или используйте выделение. Для горячей клавиши разрешите CleanRead в Универсальном доступе.")
        message.textColor = .secondaryLabelColor
        let clean = NSButton(title: "Очистить", target: self, action: #selector(cleanEditor))
        let speak = NSButton(title: "Читать / остановить", target: self, action: #selector(toggleSpeech))
        speak.bezelStyle = .rounded
        let access = NSButton(title: "Разрешить доступ…", target: self, action: #selector(requestAccess))
        let buttons = NSStackView(views: [clean, speak, access])
        buttons.spacing = 12
        let stack = NSStackView(views: [title, detail, scroll, message, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 160),
            detail.widthAnchor.constraint(equalTo: stack.widthAnchor),
            message.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        window.minSize = NSSize(width: 640, height: 420)
    }

    private func installHotKey() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        let handlerStatus = InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            Unmanaged<AppDelegate>.fromOpaque(context).takeUnretainedValue().readSelection()
            return noErr
        }, 1, &event, pointer, &eventHandler)
        let registration = RegisterEventHotKey(UInt32(kVK_ANSI_R), UInt32(controlKey | optionKey),
            EventHotKeyID(signature: 0x434C5244, id: 1), GetApplicationEventTarget(), 0, &hotKey)
        if handlerStatus != noErr || registration != noErr {
            message.stringValue = "Не удалось назначить ⌃⌥R: сочетание занято. Доступны меню и Службы."
        }
    }

    @objc func showWindow() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(editor)
    }

    @objc func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        message.stringValue = "Включите CleanRead: Системные настройки → Конфиденциальность и безопасность → Универсальный доступ. Затем повторите команду."
    }

    @objc func readSelection() {
        guard AXIsProcessTrusted() else { showWindow(); requestAccess(); return }
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        if app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            let selected = (editor.string as NSString).substring(with: editor.selectedRange())
            present(selected.isEmpty ? editor.string : selected, speak: true)
            return
        }
        let application = AXUIElementCreateApplication(app.processIdentifier)
        var focused: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(application, kAXFocusedUIElementAttribute as CFString, &focused)
        guard status == .success, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            selectionUnavailable(); return
        }
        var selected: CFTypeRef?
        let element = unsafeBitCast(focused, to: AXUIElement.self)
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &selected) == .success,
              let text = selected as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            selectionUnavailable(); return
        }
        present(text, speak: true)
    }

    private func selectionUnavailable() {
        showWindow()
        message.stringValue = "Приложение не отдаёт выделение. Скопируйте текст и выберите в меню CleanRead «Читать из буфера обмена» или используйте Службы → Читать без ссылок."
    }

    @objc func readClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            showWindow(); message.stringValue = "В буфере обмена нет текста."; return
        }
        present(text, speak: true)
    }

    @objc func readCleanText(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let text = pasteboard.string(forType: .string) else {
            error.pointee = "Не получен текст выделения."; return
        }
        present(text, speak: true)
    }

    private func present(_ text: String, speak: Bool) {
        pendingSpeech?.cancel()
        guard text.utf16.count <= TextCleaner.maximumUTF16Length else {
            showWindow(); message.stringValue = "Слишком большой текст. Выделите фрагмент до 1 миллиона символов."; return
        }
        editor.string = TextCleaner.clean(text)
        showWindow()
        editor.selectAll(nil)
        message.stringValue = editor.string.isEmpty ? "После очистки не осталось текста для чтения." : "Текст очищен. Буфер обмена не изменён."
        if speak && !editor.string.isEmpty {
            // Give the source app time to release the hotkey and macOS time to focus this window.
            let work = DispatchWorkItem { [weak self] in self?.sendSystemSpeechShortcut() }
            pendingSpeech = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
        }
    }

    @objc func cleanEditor() { present(editor.string, speak: false) }
    @objc func toggleSpeech() {
        pendingSpeech?.cancel()
        guard !editor.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        showWindow()
        editor.selectAll(nil)
        sendSystemSpeechShortcut()
    }

    private func sendSystemSpeechShortcut() {
        guard AXIsProcessTrusted() else { requestAccess(); return }
        guard NSApp.isActive, window.isKeyWindow, !editor.string.isEmpty else { return }
        guard let shortcut = SpeechShortcut.current() else {
            message.stringValue = "Не удалось определить сочетание. Нажмите свою клавишу чтения вручную. Проверьте: Универсальный доступ → Чтение вслух → Произносить выбранное."
            return
        }
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: shortcut.keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: shortcut.keyCode, keyDown: false) else { return }
        var flags: CGEventFlags = []
        if shortcut.modifiers & UInt32(cmdKey) != 0 { flags.insert(.maskCommand) }
        if shortcut.modifiers & UInt32(shiftKey) != 0 { flags.insert(.maskShift) }
        if shortcut.modifiers & UInt32(optionKey) != 0 { flags.insert(.maskAlternate) }
        if shortcut.modifiers & UInt32(controlKey) != 0 { flags.insert(.maskControl) }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        message.stringValue = "Передано системному чтению. Пауза и скорость — на панели macOS. Если тишина, нажмите своё сочетание чтения вручную."
    }

    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        pendingSpeech?.cancel()
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }
}

if CommandLine.arguments.contains("--clean") {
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
