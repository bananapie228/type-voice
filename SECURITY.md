# Security Policy

TypeVoice hears your microphone and can press keys in other apps, so security reports are taken seriously.

## Supported versions

Only the [latest release](https://github.com/bananapie228/type-voice/releases/latest) gets security fixes.

## Reporting a vulnerability

Please don't open a public issue. Report it privately instead:
[Report a vulnerability](https://github.com/bananapie228/type-voice/security/advisories/new) (or the **Security** tab → **Report a vulnerability**).
Only the maintainer can see the report.

Include the macOS version, the TypeVoice version, and the steps to reproduce.

TypeVoice is maintained by one person. You'll get a reply within 7 days. Once a fix is released, the advisory is published with credit to you, unless you'd rather stay anonymous.

## Scope

In scope:

- anything that lets TypeVoice or another program record audio when you aren't dictating, or send your speech or text off your Mac
- anything that makes TypeVoice read or log the keys you type, press shortcuts, or erase text it didn't type itself
- dictated text that can make TypeVoice do something other than type it, for example through the Apple Intelligence cleanup
- clipboard contents that leak or aren't restored after a paste
- release integrity: a build or zip on the Releases page that wasn't signed with the project's certificate

Not in scope:

- the "can't verify the developer" warning on first launch: the app isn't notarized by Apple, as the README explains
- recognition mistakes or wrong punctuation, which are ordinary bugs: open an issue
- attacks that already require control of your Mac or your login keychain, for example someone with access to your "TypeVoice Local Signing" key
