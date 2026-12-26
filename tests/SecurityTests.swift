// Synthetic records only. No login Keychain or general pasteboard access.
import AppKit
import CryptoKit

func check(_ ok: Bool, _ name: String) {
    if !ok { print("FAIL \(name)"); exit(1) }
    print("  ok  \(name)")
}
func mustFail(_ name: String, _ work: () throws -> Void) {
    do { try work(); check(false, name) } catch { check(true, name) }
}

try MainActor.assumeIsolated {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("veylit-security-\(UUID().uuidString)")
    P.supportRoot = root
    defer { try? fm.removeItem(at: root) }
    check(!P.clipboard && !P.undo && !P.bool("clipWords", false) && !P.bool("clipLinkPreviews", false), "clipboard collection, Undo, OCR and previews default off")
    check(!P.drop && !P.dropAutoDiscover && !P.dropKeepHistory && !P.dropBluetoothPush, "sharing and discovery default off")
    check(!P.bluetooth && !P.showCalendar && !P.iphoneActivities && !P.lockCard && !P.lockTitles, "personal integrations default off")
    check(!P.bool("allowLocalAlerts", false) && !P.launchAtLogin && !P.bool("mirrorBanners", false), "URL input, login and banner reading default off")
    check(Unlock.Place.allCases.allSatisfy { $0.on } && P.autoPrivacyShare && P.autoPrivacyMirror, "both window locks and sharing privacy default on")
    let c = ClipboardModel.shared
    var pinned = ClipItem(kind: .text, text: "private sample")
    pinned.pinned = true
    c.items = [pinned]
    c.query = "sample"
    c.start()
    check(c.items.isEmpty && c.query.isEmpty && !c.visible, "disabling clipboard also clears pins and search")
    let recent = RecentsModel.shared
    recent.record([.init(from: "/a/one", to: "/a/two")])
    check(!recent.actions.isEmpty, "Undo fixture recorded")
    recent.sync()
    check(recent.actions.isEmpty && !fm.fileExists(atPath: root.path), "disabling Undo clears it without writing either history")
    Activities.shared.taskPinned = true
    Activities.shared.privacy = true
    check(!Unlock.canPresent && !Activities.shared.taskPinned, "Privacy conceals the pinned note and blocks protected windows")
    Activities.shared.privacy = false
    check(try PCTrust.needsConfirmation(known: nil, presented: "one"), "first connection asks")
    check(try !PCTrust.needsConfirmation(known: "one", presented: "one"), "matching device is recognized")
    mustFail("missing identity cannot be trusted") { _ = try PCTrust.needsConfirmation(known: nil, presented: "") }
    mustFail("changed identity cannot be trusted") { _ = try PCTrust.needsConfirmation(known: "old", presented: "new") }

    var paired = DropDevice(id: "paired", name: "Test")
    paired.pairedAddress = "test"
    check(DropModel.shared.plan(for: paired, forced: .bluetoothPush).isEmpty &&
          DropModel.shared.plan(for: paired, forced: nil).isEmpty, "stale Bluetooth pairings cannot override opt-in")
    check(!P.drop && !DropModel.shared.discovering, "reading the sharing settings never begins discovery")
    let incoming = URL(string: "veylit-local://activity?id=fixture&title=sample")!
    LiveCenter.shared.receiveActivity(incoming)
    check(LiveCenter.shared.activities.isEmpty, "untrusted URL actions are off by default")
    let sample = ["confidential synthetic note for a storage test"]
    let key = SymmetricKey(size: .bits256)
    let dir = P.support("Notes")
    let file = dir.appendingPathComponent("notes.sealed")
    let vault = LocalVault(directory: dir, purpose: "notes") { _, _ in key }
    mustFail("write requires a prior successful load") { try vault.save(sample) }
    check(try vault.load([String].self) == nil, "new vault starts empty")
    try vault.save(sample)
    let original = try Data(contentsOf: file)
    check(original.range(of: Data(sample[0].utf8)) == nil, "sealed storage has no visible note text")
    check(try fm.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o600, "only owner can read or write file")
    check(try fm.attributesOfItem(atPath: dir.path)[.posixPermissions] as? Int == 0o700, "owner-only directory")
    let reader = LocalVault(directory: dir, purpose: "notes") { _, create in
        check(!create, "opening existing storage never creates a key")
        return key
    }
    check(try reader.load([String].self) == sample, "read back with the same key")
    let locked = LocalVault(directory: dir, purpose: "notes") { _, _ in throw LocalVault.Failure.invalidKey }
    mustFail("Keychain unavailable") { _ = try locked.load([String].self) }
    mustFail("failed read blocks replacement") { try locked.save(["other"]) }
    check(try Data(contentsOf: file) == original, "key access failure preserves the original")
    let wrong = LocalVault(directory: dir, purpose: "notes") { _, _ in SymmetricKey(size: .bits256) }
    mustFail("different key fails closed") { _ = try wrong.load([String].self) }
    let damaged = original.dropLast()
    try damaged.write(to: file)
    mustFail("truncated record is rejected") { _ = try reader.load([String].self) }
    mustFail("no reset after a failed reload") { try reader.save(sample) }
    check(try Data(contentsOf: file) == damaged, "unreadable file remains intact")
    let fresh = LocalVault(directory: dir, purpose: "devices") { _, _ in throw LocalVault.Failure.invalidKey }
    _ = try fresh.load([String].self)
    mustFail("unavailable Keychain also blocks the first write") { try fresh.save(sample) }
    check(try fm.contentsOfDirectory(atPath: dir.path) == ["notes.sealed"], "no plaintext fallback or temporary files")
}
print("All security tests passed")
