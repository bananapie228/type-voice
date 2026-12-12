import AppKit
import AVFAudio
import ServiceManagement

// `TypeVoice --check`: self-checks for the logic that doesn't need a microphone or other apps.
if CommandLine.arguments.dropFirst().first == "--check" {
    runChecks()
    exit(0)
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let defaults = UserDefaults.standard
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let overlay = Overlay()
    private let recognizer = Recognizer()
    private var gesture = Gesture()
    private var listening = false
    private var recording = false
    private var recordingLanguage = DictationLanguage.english
    /// Set from the start of a dictation until its final text is typed, while Type While Speaking is on.
    private var typer: LiveTyper?
    /// Actions run one after another, so a quick press-and-cancel can't overtake a start that's still setting up.
    private var queue: Task<Void, Never>?
    private var downloads: [DictationLanguage: Progress] = [:]
    private var installed: Set<DictationLanguage> = []

    /// nil means: follow the keyboard layout.
    private var languageChoice: DictationLanguage? {
        get { defaults.string(forKey: "language").flatMap(DictationLanguage.init(rawValue:)) }
        set { defaults.set(newValue?.rawValue, forKey: "language") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: ["cleanUp": true, "typeLive": true])
        menu.delegate = self
        statusItem.menu = menu
        recognizer.onLevel = { [weak self] level in self?.overlay.setLevel(level) }
        recognizer.onText = { [weak self] text in self?.typer?.show(text) }

        AVAudioApplication.requestRecordPermission { _ in }
        _ = Paster.hasAccess(prompt: true)
        if !startListening() {
            _ = KeyMonitor.hasAccess(prompt: true)
            // Start as soon as the user grants access.
            Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
                MainActor.assumeIsolated {
                    guard let self, self.startListening() else { return }
                    timer.invalidate()
                }
            }
        }
        Task { await refreshInstalled() }
        refresh()
    }

    private func startListening() -> Bool {
        listening = KeyMonitor.start { [weak self] event in
            MainActor.assumeIsolated { self?.key(event) }
        }
        refresh()
        return listening
    }

    private func key(_ event: KeyMonitor.Event) {
        let now = ProcessInfo.processInfo.systemUptime
        let action: Gesture.Action?
        switch event {
        case .rightOptionDown: action = gesture.optionDown(at: now)
        case .rightOptionUp: action = gesture.optionUp(at: now)
        case .otherKey: action = gesture.otherKey()
        case .click: action = nil
        }
        guard let action else {
            // Any other key or a click may move the cursor or switch apps: stop touching what's typed.
            if case .rightOptionUp = event { return }
            typer?.handOver()
            return
        }
        let eraseTyped = !event.changesText
        let previous = queue
        queue = Task {
            await previous?.value
            switch action {
            case .start: await start()
            case .finish: await finish()
            case .cancel: await cancel(erase: eraseTyped)
            }
        }
    }

    private func start() async {
        let language = DictationLanguage.pick(choice: languageChoice,
                                              layoutLanguages: DictationLanguage.currentLayoutLanguages())
        if !installed.contains(language), await Recognizer.isInstalled(language) { installed.insert(language) }
        guard installed.contains(language) else {
            download(language)
            flash("\(language.title) model is downloading")
            return
        }
        overlay.show(language.badge, meter: true)
        typer = defaults.bool(forKey: "typeLive") && Paster.hasAccess(prompt: false) ? LiveTyper() : nil
        do {
            try await recognizer.start(language)
            // The model's first reply after a while takes seconds: load it while you talk, if it will be used.
            if language == .russian || defaults.bool(forKey: "cleanUp") { Cleanup.prewarm() }
            recordingLanguage = language
            recording = true
            refresh()
        } catch {
            typer = nil
            await recognizer.cancel()
            flash(error.localizedDescription)
        }
    }

    private func finish() async {
        guard recording else { return }
        recording = false
        refresh()
        overlay.show("…", meter: false)
        defer { typer = nil }
        do {
            var text = try await recognizer.finish()
            typer?.show(text)  // the last words now; punctuation and cleanup follow
            let cleanUp = defaults.bool(forKey: "cleanUp")
            if recordingLanguage == .russian {
                if cleanUp { text = Cleanup.russianFillers(text) }
                text = await Cleanup.russianPunctuation(text)
            } else if cleanUp {
                text = await Cleanup.english(text)
            }
            overlay.hide()
            if let typer {
                // Rewrite with the final text, unless you clicked or typed: then TypeVoice can't find its text.
                guard typer.ownsAllText else { return }
                await Paster.waitForOptionRelease()
                return typer.show(text)
            }
            if text.isEmpty { return }
            guard Paster.hasAccess(prompt: false) else { return flash("Allow Accessibility to paste") }
            await Paster.waitForOptionRelease()
            Paster.paste(text)
        } catch {
            flash(error.localizedDescription)
        }
    }

    /// `erase`: remove what was typed live. Not after a key that may itself have typed or moved the cursor.
    private func cancel(erase: Bool) async {
        guard recording else { return }
        recording = false
        if erase { typer?.erase() }
        typer = nil
        await recognizer.cancel()
        overlay.hide()
        refresh()
    }

    private func flash(_ message: String) {
        overlay.show(message, meter: false)
        Task {
            try? await Task.sleep(for: .seconds(2))
            if !recording { overlay.hide() }
        }
    }

    private func refreshInstalled() async {
        for language in DictationLanguage.allCases where await Recognizer.isInstalled(language) {
            installed.insert(language)
        }
        refresh()
    }

    private func download(_ language: DictationLanguage) {
        guard downloads[language] == nil else { return }
        downloads[language] = Progress()
        refresh()
        Task {
            do {
                try await Recognizer.install(language) { progress in downloads[language] = progress }
                installed.insert(language)
            } catch {
                NSLog("TypeVoice: \(language.title) model download failed: \(error)")
            }
            downloads[language] = nil
            refresh()
        }
    }

    // MARK: Menu

    // Rebuild on every open, so download progress and permissions are current.
    func menuNeedsUpdate(_ menu: NSMenu) { refresh() }

    private func refresh() {
        let canPaste = Paster.hasAccess(prompt: false)
        let micAllowed = AVAudioApplication.shared.recordPermission == .granted
        let ready = listening && canPaste && micAllowed
        statusItem.button?.image = NSImage(systemSymbolName: !ready ? "exclamationmark.triangle" : recording ? "mic.fill" : "mic",
                                           accessibilityDescription: "TypeVoice")
        statusItem.button?.contentTintColor = recording ? .systemRed : nil

        menu.removeAllItems()
        if !micAllowed { add("⚠︎ Allow Microphone Access…", #selector(openMicSettings)) }
        if !listening { add("⚠︎ Allow Input Monitoring (Right ⌥ Key)…", #selector(openInputMonitoringSettings)) }
        if !canPaste { add("⚠︎ Allow Accessibility (Typing Text)…", #selector(openAccessibilitySettings)) }
        menu.addItem(withTitle: "Hold Right ⌥ to dictate, or tap it to start and stop", action: nil, keyEquivalent: "")
            .isEnabled = false
        menu.addItem(.separator())

        let languages = NSMenu()
        add("Follow Keyboard Layout", #selector(setLanguage(_:)), on: languageChoice == nil, to: languages)
        for language in DictationLanguage.allCases {
            add(language.title, #selector(setLanguage(_:)), on: languageChoice == language, to: languages)
                .representedObject = language.rawValue
        }
        menu.addItem(withTitle: "Language: \(languageChoice?.title ?? "Keyboard Layout")", action: nil, keyEquivalent: "")
            .submenu = languages
        for language in DictationLanguage.allCases where !installed.contains(language) {
            if let progress = downloads[language] {
                menu.addItem(withTitle: "Downloading \(language.title) Model… \(Int(progress.fractionCompleted * 100))%",
                             action: nil, keyEquivalent: "").isEnabled = false
            } else {
                add("Download \(language.title) Speech Model", #selector(downloadModel(_:))).representedObject = language.rawValue
            }
        }
        add("Type While Speaking", #selector(toggleTypeLive), on: defaults.bool(forKey: "typeLive"))
            .toolTip = "Off: the text is pasted at once when you finish."
        let cleanUp = add("Clean Up Text", #selector(toggleCleanUp), on: defaults.bool(forKey: "cleanUp"))
        cleanUp.toolTip = Cleanup.canCleanEnglish
            ? "Russian: removes э, мм and similar. English: Apple Intelligence removes filler words and fixes punctuation."
            : "Russian: removes э, мм and similar. English needs Apple Intelligence, which is off or not available on this Mac."
        menu.addItem(.separator())

        add("Open at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        menu.addItem(withTitle: "TypeVoice \(version)", action: nil, keyEquivalent: "").isEnabled = false
        add("Quit", #selector(NSApplication.terminate(_:)), target: NSApp).keyEquivalent = "q"
    }

    @discardableResult
    private func add(_ title: String, _ action: Selector, on: Bool = false, target: AnyObject? = nil,
                     to menu: NSMenu? = nil) -> NSMenuItem {
        let item = (menu ?? self.menu).addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = target ?? self
        item.state = on ? .on : .off
        return item
    }

    @objc private func setLanguage(_ sender: NSMenuItem) {
        languageChoice = (sender.representedObject as? String).flatMap(DictationLanguage.init(rawValue:))
        refresh()
    }

    @objc private func downloadModel(_ sender: NSMenuItem) {
        if let language = (sender.representedObject as? String).flatMap(DictationLanguage.init(rawValue:)) { download(language) }
    }

    @objc private func toggleCleanUp() {
        defaults.set(!defaults.bool(forKey: "cleanUp"), forKey: "cleanUp")
        refresh()
    }

    @objc private func toggleTypeLive() {
        defaults.set(!defaults.bool(forKey: "typeLive"), forKey: "typeLive")
        refresh()
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSLog("TypeVoice: login item change failed: \(error)")
            SMAppService.openSystemSettingsLoginItems()  // let the user approve or fix it there
        }
        refresh()
    }

    @objc private func openMicSettings() { openPrivacy("Privacy_Microphone") }
    @objc private func openInputMonitoringSettings() { openPrivacy("Privacy_ListenEvent") }
    @objc private func openAccessibilitySettings() { openPrivacy("Privacy_Accessibility") }

    private func openPrivacy(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
