import AppKit
import ApplicationServices
import Carbon

final class SelectionReader {
    private(set) var lastMethod = "none"
    private var request = 0
    private var restorePendingClipboard: (() -> Void)?

    func cancel() {
        request += 1
        restorePendingClipboard?()
        restorePendingClipboard = nil
    }

    func read(from application: NSRunningApplication, completion: @escaping (String?) -> Void) {
        cancel()
        lastMethod = "none"
        let token = request
        let app = AXUIElementCreateApplication(application.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.2)
        if let text = accessibleSelection(app) { lastMethod = "accessibility"; completion(text); return }
        // Electron apps may not expose their text tree until an assistive client asks.
        if application.bundleIdentifier == "com.openai.codex" || application.bundleIdentifier == "com.google.Chrome" {
            AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            if let text = accessibleSelection(app) { lastMethod = "accessibility"; completion(text); return }
        }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == application.processIdentifier else {
            completion(nil); return
        }
        copySelection(token: token, source: application, completion: completion)
    }

    private func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
        return result
    }

    private func element(_ object: CFTypeRef?) -> AXUIElement? {
        guard let object, CFGetTypeID(object) == AXUIElementGetTypeID() else { return nil }
        return unsafeBitCast(object, to: AXUIElement.self)
    }

    private func accessibleSelection(_ app: AXUIElement) -> String? {
        guard let focused = element(value(app, kAXFocusedUIElementAttribute)) else { return nil }
        var current: AXUIElement? = focused
        // Focused text or its immediate ancestors; do not read arbitrary page content.
        for _ in 0..<4 {
            guard let node = current else { break }
            if let text = value(node, kAXSelectedTextAttribute) as? String, !text.isEmpty { return text }
            if let children = value(node, kAXSelectedChildrenAttribute) as? [AXUIElement] {
                for child in children.prefix(16) {
                    if let text = value(child, kAXSelectedTextAttribute) as? String, !text.isEmpty { return text }
                }
            }
            current = element(value(node, kAXParentAttribute))
        }
        return nil
    }

    struct ClipboardSnapshot {
        let entries: [[NSPasteboard.PasteboardType: Data]]
        init?(_ pasteboard: NSPasteboard) {
            var result: [[NSPasteboard.PasteboardType: Data]] = []
            var bytes = 0
            for item in pasteboard.pasteboardItems ?? [] {
                var data: [NSPasteboard.PasteboardType: Data] = [:]
                for type in item.types {
                    guard let representation = item.data(forType: type) else { return nil }
                    bytes += representation.count
                    guard bytes <= 10_000_000 else { return nil }
                    data[type] = representation
                }
                result.append(data)
            }
            entries = result
        }

        func restore(_ pasteboard: NSPasteboard, ifUnchanged count: Int) {
            guard pasteboard.changeCount == count else { return }
            let items = entries.map { data -> NSPasteboardItem in
                let item = NSPasteboardItem()
                for (type, bytes) in data { item.setData(bytes, forType: type) }
                return item
            }
            pasteboard.clearContents()
            if !items.isEmpty { pasteboard.writeObjects(items) }
        }
    }

    private func copySelection(token: Int, source: NSRunningApplication, completion: @escaping (String?) -> Void) {
        let pasteboard = NSPasteboard.general
        let oldCount = pasteboard.changeCount
        guard let snapshot = ClipboardSnapshot(pasteboard), pasteboard.changeCount == oldCount else {
            completion(nil); return
        }
        SystemSpeechBridge.postKey(CGKeyCode(kVK_ANSI_C), flags: .maskCommand)
        let deadline = Date().addingTimeInterval(0.7)
        var observedCount: Int?
        restorePendingClipboard = {
            if let count = observedCount { snapshot.restore(pasteboard, ifUnchanged: count) }
        }
        func poll() {
            guard token == self.request else { return }
            if pasteboard.changeCount != oldCount {
                observedCount = pasteboard.changeCount
                let text = pasteboard.string(forType: .string)
                snapshot.restore(pasteboard, ifUnchanged: observedCount!)
                self.restorePendingClipboard = nil
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == source.processIdentifier else {
                    completion(nil); return
                }
                self.lastMethod = text == nil ? "none" : "clipboard"
                completion(text)
            } else if Date() >= deadline {
                self.restorePendingClipboard = nil
                completion(nil)
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: poll)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: poll)
    }
}
