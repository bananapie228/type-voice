import Foundation

/// Turns right Option presses into dictation actions.
/// Hold it to talk, or tap it to start and tap again to finish.
/// Another key while it's held means Option+key (a special character), so the recording is dropped.
struct Gesture {
    enum Action { case start, finish, cancel }

    /// A press shorter than this is a tap (toggle); a longer one is push-to-talk.
    static let holdThreshold: TimeInterval = 0.35

    private var pressedAt: TimeInterval?
    private var toggledOn = false

    mutating func optionDown(at time: TimeInterval) -> Action? {
        if toggledOn {
            toggledOn = false
            return .finish
        }
        pressedAt = time
        return .start
    }

    mutating func optionUp(at time: TimeInterval) -> Action? {
        guard let pressedAt else { return nil }
        self.pressedAt = nil
        if time - pressedAt < Self.holdThreshold {
            toggledOn = true
            return nil
        }
        return .finish
    }

    mutating func otherKey() -> Action? {
        guard pressedAt != nil else { return nil }
        pressedAt = nil
        return .cancel
    }
}
