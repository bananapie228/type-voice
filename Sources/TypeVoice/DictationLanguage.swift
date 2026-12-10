import Carbon
import Foundation

enum DictationLanguage: String, CaseIterable {
    case english = "en_US", russian = "ru_RU"

    var locale: Locale { Locale(identifier: rawValue) }
    var title: String { self == .english ? "English" : "Russian" }
    var badge: String { self == .english ? "EN" : "RU" }

    /// The menu choice if there is one; otherwise Russian for a Russian keyboard layout, English for any other.
    static func pick(choice: DictationLanguage?, layoutLanguages: [String]) -> DictationLanguage {
        choice ?? (layoutLanguages.first == "ru" ? .russian : .english)
    }

    /// Languages of the keyboard layout in use right now, e.g. ["ru"].
    static func currentLayoutLanguages() -> [String] {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages)
        else { return [] }
        return Unmanaged<CFArray>.fromOpaque(raw).takeUnretainedValue() as? [String] ?? []
    }
}
