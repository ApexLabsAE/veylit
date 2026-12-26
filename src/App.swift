// App lifecycle: menu-bar item, global shortcuts, URL actions, settings window.

import AppKit
import CoreBluetooth
import IOBluetooth
import SwiftUI
import Carbon
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var shared: AppDelegate?
    private var island: IslandController?
    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var clock: Timer?
    private let hotKeys = HotKeys()
    private var showedWindowOnLaunch = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleOpenApplication(_:withReplyEvent:)),
                                                     forEventClass: AEEventClass(kCoreEventClass), andEventID: AEEventID(kAEOpenApplication))
    }

    private let dropServices = DropServices()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        Help.launched(knownUser: P.bool("onboarded", false))
        let env = ProcessInfo.processInfo.environment
        island = env["VEYLIT_SKIP_PANEL"] == nil ? IslandController() : nil
        SecondPlayer.shared.start()
        MediaEngine.shared.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.island?.warmUp() }
        if env["VEYLIT_SKIP_MONITOR"] == nil { SystemMonitor.shared.start(); SystemMonitor.shared.refreshAudio() }
        if env["VEYLIT_SKIP_CAL"] == nil { CalendarEngine.shared.start() }
        LiveCenter.shared.start()
        Activities.shared.restoreShelf()
        if env["VEYLIT_SKIP_BT"] == nil { BluetoothEngine.shared.start() }
        ClipboardModel.shared.start()
        RecentsModel.shared.start()
        PrivacyGuard.shared.start(); WindowDrag.shared.sync(); Unlock.shared.watch()
        NSApp.servicesProvider = dropServices
        NSUpdateDynamicServices()

        // One gentle 1 Hz clock for timers and alarms. Views that show live
        // time use their own TimelineViews, so this never redraws the island.
        let t = Timer(timeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated {
                Activities.shared.tick()
                LiveCenter.shared.tick()
            }
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        clock = t

        if P.launchAtLogin && Bundle.main.bundleURL.path.hasPrefix("/Applications/") && SMAppService.mainApp.status == .notRegistered {
            syncLaunchAtLogin(true)
        }
        setupStatusItem()
        hotKeys.start()
        VeylitShortcuts.updateAppShortcutParameters()
    }

    // A manual launch sends "open application"; show settings the first time
    // only when Veylit isn't set to start at login.
    @objc private func handleOpenApplication(_ event: NSAppleEventDescriptor, withReplyEvent: NSAppleEventDescriptor) {
        DispatchQueue.main.async {
            guard let me = AppDelegate.shared, !me.showedWindowOnLaunch else { return }
            me.showedWindowOnLaunch = true
            if !P.launchAtLogin && !P.bool("onboarded", false) { P.set(true, "onboarded"); Tour.show() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { openSettings(); return true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        NoteWindow.shared.commitIfOpen()
        guard NotesModel.shared.saveFailed else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Some changes could not be saved to encrypted notes."
        alert.informativeText = "Cancel to retry saving before you quit."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Quit Without Saving")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        NoteWindow.shared.commitIfOpen()
        MediaEngine.shared.stop(); Activities.shared.awake = false
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
                NSColor.black.set()
                let pill = NSBezierPath(roundedRect: NSRect(x: 1.5, y: 5.5, width: 15, height: 7), xRadius: 3.5, yRadius: 3.5)
                pill.lineWidth = 1.4; pill.stroke()
                NSBezierPath(ovalIn: NSRect(x: 10.6, y: 7.6, width: 2.8, height: 2.8)).fill()
                return true
            }
            image.isTemplate = true
            button.image = image
            button.setAccessibilityLabel("Veylit Local")
        }
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, _ key: String = "") { let m = menu.addItem(withTitle: title, action: action, keyEquivalent: key); m.target = self }
        add("Show Island", #selector(showIsland))
        add("Clipboard History", #selector(showClipboard))
        add("Undo Last Close or Move", #selector(undoLast))
        add("Open a Note", #selector(quickNote))
        add("Start Focus (25 min)", #selector(startFocus))
        add("Privacy Mode", #selector(togglePrivacy))
        for (i, shortcut) in ["⌃⌥Space", "⌃⌥V", "⌃⌥Z", "⌃⌥N", "", "⌃⌥P"].enumerated() where !shortcut.isEmpty {
            // Show the global shortcuts as hints beside each item.
            let attributed = NSMutableAttributedString(string: menu.items[i].title + "  ")
            attributed.append(NSAttributedString(string: shortcut, attributes: [.foregroundColor: NSColor.tertiaryLabelColor]))
            menu.items[i].attributedTitle = attributed
        }
        menu.addItem(.separator())
        add("Take the Tour", #selector(showTour))
        add("Settings…", #selector(openSettingsAction), ",")
        menu.addItem(.separator())
        add("Quit Veylit Local", #selector(quit), "q")
        item.menu = menu
        statusItem = item
    }

    @objc private func openSettingsAction() { openSettings() }

    func openSettings(pane: SettingsPane? = nil) {
        if let pane { SettingsRoot.initialPane = pane; resetSettingsWindow() }
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 540),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Veylit Local"
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            w.contentView = NSHostingView(rootView: SettingsRoot())
            w.setContentSize(NSSize(width: 760, height: 540))
            w.center()
            w.isReleasedWhenClosed = false
            // Without this, a menu bar app's window opens on top of whatever app is
            // full screen. This sends it to the desktop, and macOS follows it there.
            w.collectionBehavior = [.managed, .fullScreenNone]
            w.setFrameAutosaveName("VeylitSettings")
            settingsWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func resetSettingsWindow() { settingsWindow?.close(); settingsWindow = nil }

    // Opt-in Shortcuts messages only. External URLs cannot stage files, show
    // personal windows, trigger debug tools or change the privacy setting.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard P.bool("allowLocalAlerts", false), Unlock.canPresent else { return }
        for url in urls where url.scheme == "veylit-local" {
            switch url.host {
            case "notify": LiveCenter.shared.receive(url)
            case "activity": LiveCenter.shared.receiveActivity(url)
            default: break
            }
        }
    }

    @objc func showIsland() { if IslandModel.shared.mode != .expanded { island?.toggle() } }
    @objc func undoLast() { RecentsModel.shared.undoLast() }
    @objc func showTour() { Tour.show() }
    @objc func quickNote() { NoteWindow.shared.toggle() }
    @objc func startFocus() { Activities.shared.start(); island?.open(.focus) }
    @objc func togglePrivacy() { PrivacyGuard.shared.manualToggle(); withAnimation(Motion.smooth) { Activities.shared.privacy.toggle() } }
    @objc func showClipboard() { ClipboardController.shared.toggle() }
    @objc func quit() { NSApp.terminate(nil) }

    func syncLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Open at Login"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
        P.set(SMAppService.mainApp.status == .enabled, "launchAtLogin")
    }
}

// MARK: - Global shortcuts (⌃⌥Space, ⌃⌥N, ⌃⌥P, ⌃⌥V, ⌃⌥Z)

final class HotKeys {
    private var handler: EventHandlerRef?
    private var keys: [EventHotKeyRef] = []

    static func perform(_ id: UInt32) {
        Task { @MainActor in
            switch id {
            case 1: IslandController.shared?.toggle()
            case 2: NoteWindow.shared.toggle()
            case 3: PrivacyGuard.shared.manualToggle(); withAnimation(Motion.smooth) { Activities.shared.privacy.toggle() }
            case 4: ClipboardController.shared.toggle()
            case 5: RecentsModel.shared.undoLast()
            default: break
            }
        }
    }

    /// The test copy adds ⇧⌘, so it never answers for the real one.
    private static let modifiers = UInt32(controlKey | optionKey) | (P.testCopy ? UInt32(shiftKey | cmdKey) : 0)

    func start() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            HotKeys.perform(id.id)
            return noErr
        }, 1, &spec, nil, &handler)
        for (id, key) in [(UInt32(1), UInt32(kVK_Space)), (2, UInt32(kVK_ANSI_N)), (3, UInt32(kVK_ANSI_P)), (4, UInt32(kVK_ANSI_V)), (5, UInt32(kVK_ANSI_Z))] {
            var ref: EventHotKeyRef?
            if RegisterEventHotKey(key, Self.modifiers, EventHotKeyID(signature: 0x56594C54, id: id), GetApplicationEventTarget(), 0, &ref) == noErr, let ref { keys.append(ref) }
        }
    }

    deinit { for key in keys { UnregisterEventHotKey(key) }; if let handler { RemoveEventHandler(handler) } }
}
