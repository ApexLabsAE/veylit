// UI authentication is independent from the encrypted store. Every window
// opening is checked separately, including after sleep or a privacy transition.
import AppKit
import LocalAuthentication

@MainActor
final class Unlock {
    static let shared = Unlock()

    enum Place: String, CaseIterable {
        case clips = "touchIDClips", notes = "touchIDNotes"
        var on: Bool { P.bool(rawValue, true) }
        var reason: String { self == .clips ? "show your clipboard history" : "open your notes" }
    }

    static var canPresent: Bool { !Activities.shared.privacy && !LockCards.isLocked }
    private var generation: UInt64 = 0
    private var asking = false
    private var watching = false
    /// Replaced in tests.
    var ask: (_ reason: String, _ done: @escaping @MainActor (Bool) -> Void) -> Void = { reason, done in
        // Touch ID or Apple Watch when there is one, the Mac's password when there isn't.
        LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, _ in
            Task { @MainActor in done(ok) }
        }
    }

    func open(_ place: Place, then: @escaping @MainActor () -> Void) {
        guard Self.canPresent else { return }
        guard place.on else { return then() }
        confirm(place.reason) { if $0 && Self.canPresent { then() } }
    }

    /// Turning the lock on or off. Off asks first, or anyone could.
    func set(_ place: Place, on: Bool, done: @escaping @MainActor (Bool) -> Void) {
        if on { P.defaults.set(true, forKey: place.rawValue); watch(); relock(); return done(true) }
        confirm("turn this lock off") { ok in
            if ok { P.defaults.set(false, forKey: place.rawValue) }
            done(!ok)
        }
    }

    private func confirm(_ reason: String, _ done: @escaping @MainActor (Bool) -> Void) {
        guard !asking, Self.canPresent else { return done(false) }
        let ticket = generation
        asking = true
        ask(reason) { ok in
            self.asking = false
            done(ok && ticket == self.generation && Self.canPresent)
        }
    }

    /// Locking or sleeping the Mac locks these again, and puts away whatever was open.
    func watch() {
        guard !watching else { return }
        watching = true
        DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Unlock.shared.relock() }
        }
        DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ClipboardModel.shared.skipCurrentPasteboard() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Unlock.shared.relock() }
        }
    }

    func relock() {
        generation &+= 1
        if P.drop { DropModel.shared.stopDiscovery() }
        ClipboardController.shared.conceal()
        NoteWindow.shared.conceal()
        Activities.shared.taskPinned = false
        ClipboardModel.shared.skipCurrentPasteboard()
    }
}
