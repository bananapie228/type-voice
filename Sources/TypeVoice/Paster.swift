import AppKit

/// Types text into the app in front by pasting it, then puts the old clipboard back.
enum Paster {
    /// Posting ⌘V needs the Accessibility permission. It doesn't work inside the App Sandbox.
    static func hasAccess(prompt: Bool) -> Bool {
        prompt ? CGRequestPostEventAccess() : CGPreflightPostEventAccess()
    }

    /// A held Option would turn ⌘V into ⌥⌘V (in Finder that moves files), so wait up to a second for its release.
    static func waitForOptionRelease() async {
        for _ in 0..<20 where CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate) {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    @MainActor
    static func paste(_ text: String) {
        let pasteboard = NSPasteboard.general
        let saved: [NSPasteboardItem] = (pasteboard.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types { if let data = item.data(forType: type) { copy.setData(data, forType: type) } }
            return copy
        }
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        // Clipboard managers skip transient items, so dictated text doesn't land in their history.
        pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        let ours = pasteboard.changeCount

        let source = CGEventSource(stateID: .combinedSessionState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: down)  // 9 = V
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }

        // The target app reads the clipboard after the keystroke arrives, so wait before restoring.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard pasteboard.changeCount == ours else { return }  // something new was copied meanwhile: keep it
            pasteboard.clearContents()
            if !saved.isEmpty { pasteboard.writeObjects(saved) }
        }
    }
}
