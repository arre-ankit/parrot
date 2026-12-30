import AppKit
import Combine
import ParrotCore
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = AppModel()
    let router = Router()
    private(set) var hud: HUD!
    private(set) var window: NSWindow!
    private var status: NSStatusItem!
    private var bag: Set<AnyCancellable> = []
    private var timer: Timer?

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.appearance = NSAppearance(named: .aqua)   // Story is a pale style
        buildMenu()
        hud = HUD(model)
        model.$phase.removeDuplicates().sink { [weak self] p in self?.hud.update(p); self?.icon(p) }.store(in: &bag)

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.menu = NSMenu()
        status.menu?.delegate = self
        icon(.idle)

        window = NSWindow(contentRect: .init(x: 0, y: 0, width: 1200, height: 840),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Parrot"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: MainView().environmentObject(model).environmentObject(router))
        window.center()
        if let f = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame, f.width < 1200 || f.height < 840 {
            window.setFrame(f.insetBy(dx: 12, dy: 12), display: false)
        }
        window.setFrameAutosaveName("window")
        window.delegate = self
        if !model.onboarded { router.pane = .setup }
        showWindow()
        window.makeFirstResponder(nil)   // do not open with the cursor in Search

        // macOS sends no notice when Accessibility is granted, so look now and then.
        timer = .scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.model.refresh() } }
        #if DEBUG
        Debug.run(self)
        #endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows v: Bool) -> Bool { showWindow(); return true }

    func windowWillClose(_ n: Notification) { model.stopMeter() }
    @objc func showWindow() { NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil) }
    @objc func openSettings() { router.pane = .settings; showWindow() }
    @objc private func toggleSidebar() { model.sidebar.toggle() }
    @objc private func toggle() { model.toggle() }
    @objc private func copyLast() { if let t = model.history.items.last?.text { Paster.copy(t) } }

    private func icon(_ p: Phase) {
        let active = if case .listening = p { true } else { false }
        let img = NSImage(size: .init(width: 18, height: 18), flipped: false) { r in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            // Head space is 118 by 106 with y down.
            c.translateBy(x: 0.5, y: r.height - 1.5); c.scaleBy(x: 0.145, y: -0.145); c.translateBy(x: 0, y: 20)
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            ParrotArt.drawSilhouette(c, .black)
            c.endTransparencyLayer()
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Parrot"
        status?.button?.image = img
        status?.button?.contentTintColor = active ? .systemBlue : nil
    }

    private func buildMenu() {
        let main = NSMenu()
        func sub(_ title: String, _ items: [NSMenuItem]) {
            let m = NSMenu(title: title); items.forEach(m.addItem)
            let i = NSMenuItem(); i.submenu = m; main.addItem(i)
        }
        func item(_ t: String, _ a: Selector?, _ k: String, _ target: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k); i.target = target; return i
        }
        sub("Parrot", [item("Settings…", #selector(openSettings), ",", self), .separator(),
                       item("Hide Parrot", #selector(NSApplication.hide(_:)), "h"), item("Quit Parrot", #selector(NSApplication.terminate(_:)), "q")])
        sub("Edit", [item("Undo", Selector(("undo:")), "z"), item("Cut", #selector(NSText.cut(_:)), "x"), item("Copy", #selector(NSText.copy(_:)), "c"),
                     item("Paste", #selector(NSText.paste(_:)), "v"), item("Select All", #selector(NSText.selectAll(_:)), "a")])
        let side = item("Show or Hide Sidebar", #selector(toggleSidebar), "s", self)
        side.keyEquivalentModifierMask = [.command, .control]
        sub("View", [side])
        sub("Window", [item("Close", #selector(NSWindow.performClose(_:)), "w"), item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
                       item("Open Parrot", #selector(showWindow), "0", self)])
        NSApp.mainMenu = main
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let listening = if case .listening = model.phase { true } else { false }
        func add(_ t: String, _ a: Selector, _ on: Bool = true) {
            let i = NSMenuItem(title: t, action: on ? a : nil, keyEquivalent: ""); i.target = self; menu.addItem(i)
        }
        add(listening ? "Finish dictation" : "Start hands-free dictation", #selector(toggle))
        add("Copy last dictation", #selector(copyLast), !model.history.items.isEmpty)
        menu.addItem(.separator())
        add("Open Parrot", #selector(showWindow))
        add("Settings…", #selector(openSettings))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Parrot", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { app.run() }
}
