import CoreGraphics

/// Watches the right Option key in all apps through a listen-only event tap, and notices other keys and clicks
/// (they mean you moved on). The tap can't change, block or inject events.
enum KeyMonitor {
    enum Event {
        case rightOptionDown, rightOptionUp, click
        /// `changesText`: a key that may have typed, deleted or moved the cursor, unlike Escape or a modifier.
        case otherKey(changesText: Bool)

        var changesText: Bool {
            switch self {
            case .otherKey(let changesText): changesText
            case .click: true
            case .rightOptionDown, .rightOptionUp: false
            }
        }
    }

    static func hasAccess(prompt: Bool) -> Bool {
        prompt ? CGRequestListenEventAccess() : CGPreflightListenEventAccess()
    }

    private static let rightOptionKeyCode: Int64 = 61
    private static let rightOptionFlag: UInt64 = 0x40  // NX_DEVICERALTKEYMASK: right Option only, not left

    private static var handler: ((Event) -> Void)?
    private static var tap: CFMachPort?

    /// Returns false if macOS refused the tap (no access yet).
    static func start(_ handler: @escaping (Event) -> Void) -> Bool {
        let types: [CGEventType] = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                          eventsOfInterest: mask, callback: callback, userInfo: nil)
        else { return false }
        self.handler = handler
        self.tap = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        return true
    }

    private static let callback: CGEventTapCallBack = { _, type, event, _ in
        if event.getIntegerValueField(.eventSourceUserData) == LiveTyper.tag { return Unmanaged.passUnretained(event) }
        switch type {
        case .keyDown:
            handler?(.otherKey(changesText: event.getIntegerValueField(.keyboardEventKeycode) != 53))  // 53 = Escape
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            handler?(.click)
        case .flagsChanged:
            if event.getIntegerValueField(.keyboardEventKeycode) == rightOptionKeyCode {
                handler?(event.flags.rawValue & rightOptionFlag != 0 ? .rightOptionDown : .rightOptionUp)
            } else {
                handler?(.otherKey(changesText: false))  // another modifier: a shortcut, not dictation
            }
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        default:
            break
        }
        return Unmanaged.passUnretained(event)
    }
}
