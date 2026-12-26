# Sharing files in Veylit Local

Drop starts disabled. Leave it off on public networks. Turn it on under Settings → Drop only when needed. With automatic discovery off, use the refresh button to start a short scan or request an Android QR code. Scanning can disclose the Mac's presence to nearby devices. There is no browser download server.

## Windows

1. Select the intended PC on a trusted network. Nearby sharing uses the local network or Bluetooth. Both paths use the same identity check.
2. On a first connection, check the recipient independently. A name is only a hint. If you cannot confirm the PC, cancel. The first accepted certificate fingerprint is saved in encrypted device records before the app offers filenames. The connection handshake itself can reveal device information.
3. If the saved fingerprint changes, sending stops. Confirm the reason on the receiving PC before using **Forget** in Settings → Drop and establishing trust again. A changed identity cannot silently replace a saved one.
4. Keep the separate **Bluetooth file transfer to paired PCs** option off for sensitive files. It uses the operating system's Bluetooth pairing and OBEX, outside the Nearby sharing identity check.

## Android

Use Quick Share. Check the receiving phone and compare the displayed codes before accepting. Treat the QR code as a private invitation. A scan can start the transfer automatically. Windows certificate pins apply only to Windows Nearby sharing.

## Storage and checks

Transfer history is optional and encrypted. Remembered device identities are saved separately from the history setting. If device records cannot be opened, sending is paused. Check Keychain access before retrying. Files you choose to send, temporary folder archives and copies made for drag and drop are ordinary files.

Run `./scripts/test.sh DropTests QuickShareTests` for simulated receivers on loopback. The tests include a changed PC certificate and check that the receiver gets no filenames. For hardware checks use expendable test files on a trusted network. Verify the device, try a cancellation, compare a completed file, then turn off sharing. Confirm the app stops finding devices.
