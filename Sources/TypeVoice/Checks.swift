import Foundation

/// `TypeVoice --check`: self-checks for the logic that doesn't need a microphone or other apps.
/// The Command Line Tools ship no test framework plugin, so these run inside the app binary.
func runChecks() {
    func expect<T: Equatable>(_ got: T, _ want: T, _ what: String, line: Int = #line) {
        precondition(got == want, "\(what): got \(got), want \(want) (Checks.swift:\(line))")
    }

    // Hold right Option: push-to-talk.
    var g = Gesture()
    expect(g.optionDown(at: 0), .start, "hold: press starts")
    expect(g.optionUp(at: 1.0), .finish, "hold: release finishes")

    // Tap right Option: toggle, the next press finishes.
    g = Gesture()
    expect(g.optionDown(at: 0), .start, "tap: press starts")
    expect(g.optionUp(at: 0.1), nil, "tap: quick release keeps recording")
    expect(g.otherKey(), nil, "tap: typing while toggled on doesn't cancel")
    expect(g.optionDown(at: 5), .finish, "tap: next press finishes")
    expect(g.optionUp(at: 5.1), nil, "tap: release after finishing does nothing")
    expect(g.optionDown(at: 9), .start, "tap: a later press starts again")

    // Option+key types a special character: not dictation.
    g = Gesture()
    expect(g.optionDown(at: 0), .start, "combo: press starts")
    expect(g.otherKey(), .cancel, "combo: another key cancels")
    expect(g.optionUp(at: 0.1), nil, "combo: release after cancel does nothing")
    expect(g.otherKey(), nil, "combo: plain typing does nothing")

    // Dictation language: the menu choice wins, otherwise the keyboard layout decides.
    expect(DictationLanguage.pick(choice: nil, layoutLanguages: ["ru"]), .russian, "Russian layout")
    expect(DictationLanguage.pick(choice: nil, layoutLanguages: ["en"]), .english, "English layout")
    expect(DictationLanguage.pick(choice: nil, layoutLanguages: ["kk", "ru"]), .english, "other layouts: English")
    expect(DictationLanguage.pick(choice: nil, layoutLanguages: []), .english, "unknown layout: English")
    expect(DictationLanguage.pick(choice: .english, layoutLanguages: ["ru"]), .english, "menu choice beats layout")
    expect(DictationLanguage.pick(choice: .russian, layoutLanguages: ["en"]), .russian, "menu choice beats layout")

    // Russian cleanup: drop hesitation sounds, keep real words and punctuation tidy.
    expect(Cleanup.russianFillers("Э, я думаю, мм, что да."), "Я думаю, что да.", "fillers at start and middle")
    expect(Cleanup.russianFillers("Привет. Эээ, как дела?"), "Привет. Как дела?", "filler at sentence start")
    expect(Cleanup.russianFillers("Это так, э-э, странно"), "Это так, странно", "hyphenated filler")
    expect(Cleanup.russianFillers("Да, мм."), "Да.", "filler before the full stop")
    expect(Cleanup.russianFillers("Хм, а может быть"), "А может быть", "хм goes, the word а stays")
    expect(Cleanup.russianFillers("Ну это мой дом, а не твой."), "Ну это мой дом, а не твой.", "real words stay")
    expect(Cleanup.russianFillers("Эмма и Мэри ммоделируют"), "Эмма и Мэри ммоделируют", "fillers only as whole words")
    expect(Cleanup.russianFillers("мм"), "", "only a filler")

    // Russian punctuation from the model is accepted only if it kept every word.
    expect(Cleanup.sameWords("слушай я думаю что да", "Слушай, я думаю, что да."), true, "punctuation only")
    expect(Cleanup.sameWords("как у тебя дела", "Я пишу: «как у тебя дела?»"), false, "added words")
    expect(Cleanup.sameWords("в три часа", "в 3 часа"), false, "changed word")
    expect(Cleanup.sameWords("мы встретимся", "мы"), false, "dropped word")

    // Without the model: capital letter and a full stop.
    expect(Cleanup.basicSentence("привет как дела"), "Привет как дела.", "capital and full stop")
    expect(Cleanup.basicSentence("как дела?"), "Как дела?", "keeps a question mark")
    expect(Cleanup.basicSentence(""), "", "empty stays empty")

    // Live text: the recognizer resends a growing phrase; a later result replaces any it overlaps.
    var t = Transcript()
    t.update(start: 0, end: 0.4, text: "Привет")
    t.update(start: 0, end: 1.3, text: "Привет это")
    expect(t.text, "Привет это", "a growing phrase replaces itself")
    t.update(start: 0, end: 7.3, text: " Привет это всё")
    expect(t.text, "Привет это всё", "no leading space")
    t = Transcript()
    t.update(start: 0, end: 1, text: "Hello.")
    t.update(start: 1.5, end: 2, text: " How")
    t.update(start: 1.5, end: 2.5, text: " How are you")
    expect(t.text, "Hello. How are you", "phrases after a pause are added")
    t.update(start: 0, end: 3, text: " Hello. How are you?")
    expect(t.text, "Hello. How are you?", "a result covering both replaces both")

    // Live typing: keep what's already right, erase and retype only the changed end.
    func edit(_ from: String, _ to: String) -> String {
        let e = LiveTyper.edit(from: from, to: to)
        return "\(e.delete)|\(e.insert)"
    }
    expect(edit("", "Привет"), "0|Привет", "first word")
    expect(edit("Привет это провер", "Привет это проверка"), "0|ка", "word grows")
    expect(edit("Привет это 10-е", "Привет это 10 декабря"), "2| декабря", "word changes")
    expect(edit("today has been", "today. I've been"), "9|. I've been", "punctuation arrives")
    expect(edit("привет", "Привет."), "6|Привет.", "capital letter at the start")
    expect(edit("hello", ""), "5|", "erase everything")
    expect(edit("same", "same"), "0|", "nothing to do")

    // Level meter: loudness in decibels, so ordinary speech fills about half of it, not a tenth.
    expect(Recognizer.loudness(rms: 0), 0, "silence")
    expect(Recognizer.loudness(rms: 0.001), 0, "room noise, -60 dB, stays empty")
    expect((Recognizer.loudness(rms: 0.02) * 100).rounded(), 47, "quiet speech, -34 dB, about half")
    expect(Recognizer.loudness(rms: 0.5), 1, "shouting fills it")

    print("All checks passed.")
}
