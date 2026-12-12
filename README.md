# TypeVoice

Free, private voice typing for macOS.
Hold the right Option key, speak, and the text appears where you're typing, in any app.
Speech is turned into text on your Mac by Apple's on-device dictation model.

- **Right Option to talk:** hold it and speak, or tap it to start and tap again to finish
- **Russian and English:** the language follows your keyboard layout, or pick one in the menu
- **Punctuation in both:** Apple's Russian dictation model has none, so Apple Intelligence adds it, and TypeVoice checks that it didn't change a single word
- **Clean Up Text** (optional): removes "um" and "uh" in English with Apple Intelligence, and "э", "мм" and similar in Russian
- **See it as you speak:** words appear at the cursor while you talk, then get their final punctuation when you finish
- **Works in any app**, without touching your clipboard
- **Lives in the menu bar**, no Dock icon
- **Private:** no account, no server, no network code. See [Privacy & Security](#privacy--security)

## Requirements

- macOS 26 or later
- A Mac with Apple silicon
- Apple Intelligence turned on, for Clean Up Text in English and for punctuation in Russian. Without it, English still has punctuation, and Russian gets only a capital letter and a full stop

## Install

1. Download `TypeVoice.zip` from the [latest release](https://github.com/bananapie228/type-voice/releases/latest) and unzip it.
2. Move **TypeVoice** to your **Applications** folder.
3. Open it. macOS warns that it can't verify the developer, because TypeVoice is free and isn't notarized by Apple.
   Click **Done**, then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to TypeVoice.

Releases are signed with the project's self-signed certificate, so macOS keeps TypeVoice's permissions when you update.
To check that your copy is the official build, run:

```bash
codesign -d -r- /Applications/TypeVoice.app
```

The output should end with `certificate leaf = H"7bf7c0b6cf2d0d0177fce2a2d33ed90ef0a33489"`.
If it doesn't, the app wasn't built by this project: delete it.

Or [build from source](#build-from-source).

## First launch

TypeVoice needs three permissions. macOS asks for each one; you can also open them from the TypeVoice menu, where each missing one shows up as **⚠︎ Allow…**.

1. **Microphone:** to hear you. TypeVoice records only while you hold or tap the right Option key.
2. **Input Monitoring:** to notice the right Option key in other apps.
3. **Accessibility:** to type the text. This is the permission that lets TypeVoice press keys for you.

Turn on **TypeVoice** in **System Settings → Privacy & Security** under **Input Monitoring** and **Accessibility**.
The menu bar icon switches from ⚠ to a microphone once everything is allowed.

### Speech models

macOS downloads Apple's speech model for each language the first time you dictate in it.
The model is managed by macOS, not by TypeVoice. To start the download yourself, choose **Download … Speech Model** in the menu.
Large downloads may wait until your Mac is connected to power.

## How to use

- **Hold** right Option, speak, and release. The text appears where the cursor is while you talk; when you finish, it's replaced with the final version, with punctuation and cleanup.
- **Tap** right Option to start, speak as long as you like, then tap it again to finish.
- **Option + another key** still types special characters as usual. Pressing another key while right Option is held cancels the recording.
- **Esc** while holding right Option cancels and erases what was typed.
- If you click or type while dictating, TypeVoice leaves what it typed alone and continues at the new cursor, without the final rewrite.

While you talk, a small pill near the bottom of the screen shows the language and the microphone level.

## Menu

- **Language ▸**: **Follow Keyboard Layout** (Russian for a Russian layout, English for any other), **English** or **Russian**
- **Download … Speech Model**: shown until the model for that language is installed
- **Type While Speaking**: type the words as you say them (on by default). Turn it off to paste the finished text at once, for apps where live typing misbehaves
- **Clean Up Text**: tidy the text when you finish (on by default)
- **Open at Login**: start TypeVoice when you log in
- **Quit**

## Build from source

Requires macOS 26 or later, Apple silicon, and the Command Line Tools for Xcode 26 or later (`xcode-select --install`). Xcode isn't needed.

```bash
git clone https://github.com/bananapie228/type-voice.git
cd type-voice
./setup-signing.sh   # once: creates a local code signing certificate
./build.sh
open TypeVoice.app
```

`setup-signing.sh` creates a local certificate, so macOS keeps TypeVoice's permissions across rebuilds.
Each build asks for your keychain password: click **Allow**, not **Always Allow** ([why](#privacy--security)).

Self-checks for the key gesture, the language choice and the Russian cleanup and punctuation:

```bash
./build.sh && TypeVoice.app/Contents/MacOS/TypeVoice --check
```

## Privacy & Security

An app that hears your microphone and can press keys for you deserves suspicion, so here is exactly what TypeVoice can and can't do.

- **The microphone is on only while you dictate.** Recording starts when you press right Option and stops when you finish or cancel.
- **Speech stays on your Mac.** Apple's on-device dictation model turns it into text. English cleanup and Russian punctuation use Apple Intelligence's on-device model, not Private Cloud Compute. TypeVoice has no network code and never sends audio or text anywhere.
- **Only one key is watched.** A listen-only event tap tells TypeVoice when right Option goes down or up, that some other key was pressed (which cancels a recording), and that you clicked (so it stops editing what it typed). Key codes are used only to tell right Option and Esc apart from other keys. TypeVoice never reads the characters you type and never logs keys.
- **It types only your dictation.** Accessibility access lets an app send keystrokes. While you dictate, TypeVoice types the recognized text and presses Backspace only to erase what it typed itself, to fix a word or rewrite it with punctuation. It never sends shortcuts, except ⌘V when Type While Speaking is off.
- **Your clipboard comes back.** With Type While Speaking off, TypeVoice pastes: it saves the clipboard, pastes, and puts the saved contents back half a second later. The dictated text is marked as transient, so clipboard managers skip it.
- **No App Sandbox.** macOS doesn't let sandboxed apps send keystrokes to other apps, so TypeVoice can't use the sandbox. It runs with the hardened runtime and asks only for the microphone entitlement (`TypeVoice.entitlements`).
- **Small, auditable code.** A few hundred lines of Swift in `Sources/`. Read it before you build.
- **Signing key.** macOS ties the permissions to the app's signing certificate. Anyone who can use your "TypeVoice Local Signing" key could sign another program as TypeVoice and inherit its microphone, Input Monitoring and Accessibility access. That is why the key asks for your keychain password every time. Keep clicking **Allow**, not **Always Allow**. To remove it, delete "TypeVoice Local Signing" in Keychain Access.
- **Not notarized by Apple.** TypeVoice is signed with a self-signed certificate, not an Apple Developer ID, so macOS asks you to approve the first launch. Download only from this repository's Releases page and check the certificate as shown in [Install](#install), or build from source yourself.

Found a security problem? Please [report it privately](https://github.com/bananapie228/type-voice/security/advisories/new), not in a public issue. See [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
