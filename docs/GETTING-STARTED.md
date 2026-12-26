# Veylit Local on your Mac

1. Quit any other copy of Veylit so both apps do not compete for the same shortcuts. Keep any original files you need.
2. Open the disk image built on your Mac. Drag **Veylit Local** into **Applications**, eject the image, then open **Veylit Local** from Applications. It lives in the menu bar.
3. On first use, leave login startup and the optional integrations off. Keep both locks on in Settings → Privacy. Try Control–Option–Space for the island and Control–Option–P for Privacy mode.
4. Turn on features individually. You can use the timer and basic media display without granting Accessibility, Screen Recording, Contacts, Calendar or Full Disk Access. This build never needs Full Disk Access.
5. Before presenting, turn Privacy on manually. Automatic screen sharing detection can miss a session. Close any other apps showing sensitive content.

## Private data

Clipboard and Undo are off at first. If enabled, they last only for the current run. Turning them off clears their histories, including pins. The system pasteboard and other clipboard apps remain independent. Leave history disabled when working with secrets.

Open notes with Control–Option–N. Local notes require the matching key in your login Keychain. Keep a separate secure backup of important work. If an encrypted save fails, use Retry encrypted save before quitting. Only connect Apple Notes if you want pending notes and future changes sent to the default Notes account, which may use iCloud.

The original Veylit app, its data and permissions remain separate. Old clipboard files, notes and backups can still be readable. The fork does not import or erase them. A file you deliberately drag to the Shelf or Drop may create an ordinary copy on disk and later in Trash.

## Build trust

The default build is signed locally with Hardened Runtime. It has no Apple notarization or Developer ID certificate. Use your own local build. If macOS blocks it, stop and verify the source and signature. Leave Gatekeeper and quarantine protections enabled. For updates, review and rebuild from https://github.com/ApexLabsAE/veylit.

This app runs with your account's normal file access outside App Sandbox. Restrict permission grants to features you actually use.
