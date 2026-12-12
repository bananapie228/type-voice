import CoreGraphics

/// Types the dictated text into the app in front while you talk. When the recognizer changes its mind about
/// the last words, it erases only the changed end with Backspace and types the new version.
@MainActor
final class LiveTyper {
    /// Marks TypeVoice's own keystrokes, so its key monitor doesn't take them for yours.
    nonisolated static let tag: Int64 = 0x5456_4F43  // "TVOC"

    /// What this dictation has typed at the current cursor position.
    private(set) var typed = ""
    /// Characters of the transcript typed before you clicked or typed yourself. They're yours now: never erased.
    private var handedOver = 0

    /// False once you clicked or typed during dictation: then TypeVoice can't know where its text is.
    var ownsAllText: Bool { handedOver == 0 }

    func show(_ transcript: String) {
        let target = String(transcript.dropFirst(handedOver))
        let edit = Self.edit(from: typed, to: target)
        for _ in 0..<edit.delete { Self.post(key: 51) }
        Self.type(edit.insert)
        typed = target
    }

    /// You moved the cursor: leave what's typed, and type the next words where the cursor is now.
    func handOver() {
        handedOver += typed.count
        typed = ""
    }

    /// Erases what this dictation typed at the current cursor position.
    func erase() {
        for _ in 0..<typed.count { Self.post(key: 51) }
        typed = ""
    }

    /// What to erase from the end of `old` and type instead, so it reads `new`.
    nonisolated static func edit(from old: String, to new: String) -> (delete: Int, insert: String) {
        let same = zip(old, new).prefix { $0 == $1 }.count
        return (old.count - same, String(new.dropFirst(same)))
    }

    /// One key event carries at most 20 UTF-16 units of text; split between characters, never inside one.
    private static func type(_ text: String) {
        var chunk = ""
        for character in text {
            if chunk.utf16.count + character.utf16.count > 20 {
                post(key: 0, text: chunk)
                chunk = ""
            }
            chunk.append(character)
        }
        if !chunk.isEmpty { post(key: 0, text: chunk) }
    }

    // Its own state, so a right Option you're holding isn't added: Option+Backspace would delete a whole word.
    private static let source = CGEventSource(stateID: .privateState)

    /// `key` 51 is Backspace; text goes on key 0 with the characters attached.
    private static func post(key: CGKeyCode, text: String? = nil) {
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return }
            event.flags = []
            if let text {
                let units = Array(text.utf16)
                event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            }
            event.setIntegerValueField(.eventSourceUserData, value: tag)
            // Past the point where apps watch the keyboard: keyboard-sound apps don't click for dictation,
            // and keystroke loggers don't see what you said. The app you're typing in still gets them.
            event.post(tap: .cgAnnotatedSessionEventTap)
        }
    }
}
