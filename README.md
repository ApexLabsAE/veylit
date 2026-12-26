# Veylit Local

A privacy-focused fork of [Veylit](https://github.com/code-savan/veylit) for macOS 14 and later. It keeps the menu-bar island, media controls, timers and file shelf. It has a separate app identity (`ae.apexlabs.veylit.local`), settings and data directory. Based on [upstream 039b789](https://github.com/code-savan/veylit/tree/039b7896e9dd2df9d4800f32b9c49993d1502bd6).

## Build on your Mac

Use a recent full Xcode installation selected as your developer toolchain and a clean checkout. The script builds for your current architecture and checks the pinned media helper source before compiling it. It uses the system Swift and Clang toolchains.

```sh
git clone --recurse-submodules https://github.com/ApexLabsAE/veylit.git
cd veylit
./scripts/test.sh
./scripts/build.sh
```

Open `build/Veylit Local.dmg`. Read [Getting started](docs/GETTING-STARTED.md) for installation and permissions. There is no package manager installer or automatic update channel for this fork. The upstream package and releases install a different app.

The default build signs the app and helper locally using ad hoc signatures with Hardened Runtime. A local signature checks integrity but does not verify a publisher. There is no notarization in this build process. Leave Gatekeeper enabled. For distribution, use a Developer ID Application identity via `VEYLIT_SIGN_IDENTITY` and complete [Apple's notarization process](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) separately.

## Changes to the defaults

| Feature | Behavior |
| --- | --- |
| Clipboard and Undo | Off. When enabled, history including pins, images and search text stays in process memory. Disabling the feature clears it. OCR is separately opt-in. |
| Notes | Saved with CryptoKit AES-GCM using a key from the local login Keychain. Apple Notes sync requires confirmation and may copy data to iCloud. No plaintext storage fallback. |
| Window locks | Notes and clipboard require macOS device-owner authentication on each opening. Privacy mode hides both windows, pauses history and invalidates pending unlocks. |
| Link previews | Off. Eligible links need a separate click to load. A manual preview can contact a website and its third parties. |
| [Drop](docs/VEYLIT-DROP.md) | Off, including automatic discovery, paired Bluetooth push and transfer history. No HTTP download links. Windows Nearby sharing checks remembered identities before offering filenames. |
| Integrations | Calendar, Bluetooth cards, mobile activities, banner reading, URL alerts, lock screen cards and login startup start off. URL alerts have no sender authentication. |
| Updates and analytics | No usage reporting or in-app updater. Review upstream changes and rebuild manually. The fork's static page has no scripts. |

## Limits

- The app runs outside App Sandbox. It uses private macOS interfaces and a bundled media helper executed by system Perl. OS updates can change their behavior. Only allow permissions you need.
- Window authentication is a UI control. The app can keep decrypted notes and keys in memory after opening. Losing a Keychain entry can make the matching encrypted files unrecoverable. A rebuild can cause macOS to ask for access again.
- Clipboard exclusions and automatic screen sharing detection are best effort. Keep secrets in a password manager. Privacy mode does not clear the system pasteboard, stop another app recording the screen or recall a transfer already sent.
- Existing upstream data is left untouched. Check for any old plaintext files and backups separately. Files dragged to the Shelf or Drop can create ordinary copies in owner-only directories under `~/Library/Application Support/Veylit Local/` and later in Trash.

## Verification

The default test command runs synthetic storage, model, UI logic and loopback transfer suites. It uses an injected key for encrypted storage tests. The optional `./scripts/test.sh KeychainTests` creates, reads and removes a single randomly named test item in the login Keychain. The optional `./scripts/test.sh GlassTests` measures the island on the actual display and needs existing Screen Recording permission. Bonjour discovery tests require explicitly setting `VEYLIT_TEST_BONJOUR=1` and interact with the local network.

[MIT license](LICENSE) · [Third-party notices](docs/NOTICE.md) · [Upstream history](CHANGELOG.md)
