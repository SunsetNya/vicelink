# Installing ViceLink

ViceLink is not on the App Store. You install it from a computer, using the `.ipa` from [Releases](https://github.com/SunsetNya/vicelink/releases/latest) and your own Apple ID. No jailbreak needed. ([Español](INSTALL.es.md))

## What you need

| | |
|---|---|
| **iPhone** | On **iOS 26.1 or later** (iPhone 11 or newer). Not designed for iPad, and there is no Android version |
| **Storage** | About 200 MB: the whole map ships inside the app |
| **Computer** | Windows or macOS, with a USB cable the first time |
| **Apple ID** | A free one works. A secondary one is a safer choice |

## First install

1. Install [Sideloadly](https://sideloadly.io). On Windows it also needs iTunes, and iCloud if it asks: use the versions from Apple's website, not the Microsoft Store ones.
2. Download the `.ipa` from the [latest release](https://github.com/SunsetNya/vicelink/releases/latest).
3. Connect the iPhone over USB, unlock it and tap **Trust**.
4. Open Sideloadly and drag the `.ipa` onto the large box. Pick your iPhone and enter your Apple ID.
5. Under **Advanced options**, leave "Remove app extensions" unticked (it would remove the Lock Screen view) and do not change the bundle ID.
6. Press **Start**. It will ask for your password and Apple's verification code.
7. On the iPhone: **Settings → General → VPN & Device Management → your Apple ID → Trust**.
8. In **Settings → Privacy & Security → Developer Mode**, turn it on and restart. This option shows up after the first install.

## Updating and renewing

- **To update**, repeat steps 2 to 6 with the new `.ipa` and **the same Apple ID**. It installs on top and keeps your progress.
- **With a free Apple ID the signature lasts 7 days.** Sideloadly can renew it on its own if the computer is on and sees the iPhone over USB or the same Wi-Fi. If it expires, the app stops opening but nothing is lost: install it again on top.
- **Do not delete the app to update it:** that erases your progress. For a separate backup, use Settings → Save a copy inside ViceLink.

## Troubleshooting

| Message | What to do |
|---|---|
| `-29004` or `-20970` when signing in | In December 2026 Apple rejects some sign-ins from these tools. Do not change your password. In the advanced options switch Anisette from local to remote (or the other way round), restart, and try again a few hours later |
| "Maximum number of apps" | A free Apple ID allows 3 apps installed this way. Remove one |
| "App ID limit" | There is a limit of 10 new identifiers per week and ViceLink uses 2. Wait or use another Apple ID |
| The extension fails to install | Tick "Remove app extensions". You only lose the Lock Screen view |
| The iPhone does not show up | Check that iTunes or Finder can see it, then go back to Sideloadly |

Only Sideloadly has been tested. The `.ipa` is unsigned, so similar tools should accept it, but that is not confirmed.

## Getting started

1. Pick your language and your console, then say which chapter you are on and how much help you want. The app hides what you have not played yet.
2. If you want trophies to tick themselves off, connect PlayStation from the Today tab. It is optional; first read [how it works and what the risk is](../README.md#-privacy-and-playstation).
3. To let it read your progress from PS5 screenshots, turn on automatic uploads in the PlayStation App (Library → Captures) and on the console (Settings → Captures and Broadcasts). Then pause the game, open **Progress → Stats** and take a screenshot.
