import AppKit
import Carbon.HIToolbox

/// Puts text at the cursor of the app in front by pasting, then gives the clipboard back.
@MainActor enum Paster {
    static var allowed: Bool { AXIsProcessTrusted() }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func paste(_ text: String) {
        let board = NSPasteboard.general
        let saved = (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types { if let d = item.data(forType: type) { copy.setData(d, forType: type) } }
            return copy
        }
        board.clearContents()
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        // Asks clipboard managers not to record this.
        item.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
        board.writeObjects([item])
        let mine = board.changeCount

        let source = CGEventSource(stateID: .combinedSessionState)
        let v = keyCode(for: "v") ?? CGKeyCode(kVK_ANSI_V)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: v, keyDown: down)
            e?.flags = .maskCommand
            e?.post(tap: .cgSessionEventTap)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            // Leave it alone if something else was copied meanwhile.
            guard board.changeCount == mine else { return }
            board.clearContents()
            if !saved.isEmpty { board.writeObjects(saved) }
        }
    }

    /// The key that types `character` on the current layout, so pasting works on Dvorak and others.
    private static func keyCode(for character: String) -> CGKeyCode? {
        guard let src = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        return data.withUnsafeBytes { raw in
            guard let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            for code in 0..<CGKeyCode(128) {
                var dead: UInt32 = 0, len = 0
                var chars = [UniChar](repeating: 0, count: 4)
                // Dvorak-QWERTY ⌘ switches layout while ⌘ is held, so ask with ⌘ down.
                let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8), UInt32(LMGetKbdType()),
                                            OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &len, &chars)
                if status == noErr, len > 0, String(utf16CodeUnits: chars, count: len) == character { return code }
            }
            return nil
        }
    }
}
