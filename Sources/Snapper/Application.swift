import Carbon.HIToolbox
import SwiftUI

@MainActor final class ActionItem: NSMenuItem {
    let run: () -> Void
    init(_ title: String, key: String = "", modifiers: NSEvent.ModifierFlags = .command, action: @escaping () -> Void)
    {
        self.run = action
        super.init(title: title, action: #selector(performCommand), keyEquivalent: key)
        keyEquivalentModifierMask = modifiers
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func performCommand() { run() }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    lazy var store = Workspace()
    var window: NSWindow!
    var status: NSStatusItem?
    var keyMonitor: Any?
    var hotKeys: [EventHotKeyRef] = []
    var hotKeyHandler: EventHandlerRef?
    var pending: URL?
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        NSApp.mainMenu = menus()
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let size = CGSize(
            width: min(1300, max(980, screen.width - 40)), height: min(814, max(610, screen.height - 40)))
        window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.title = "Snapper — Checkout"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = Ink(0x1B1E23).color
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.minSize = NSSize(width: 980, height: 610)
        store.window = window
        let host = NSHostingView(rootView: Editor(store: store))
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host
        window.center()
        window.setFrameAutosaveName("SnapperWorkspace")
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.window, NSApp.modalWindow == nil,
                !(self.window.firstResponder is NSTextView),
                event.modifierFlags.intersection([.command, .option, .control]).isEmpty
            else { return event }
            if event.keyCode == 51 || event.keyCode == 117 {
                self.store.removeSelected()
                return nil
            }
            if event.keyCode == 53 {
                self.window.firstResponder?.cancelOperation(nil)
                self.store.tool = .select
                self.store.selection = nil
                return nil
            }
            if let key = event.charactersIgnoringModifiers?.uppercased(),
                let tool = Tool.allCases.first(where: { $0.key == key })
            {
                self.store.tool = tool
                return nil
            }
            return event
        }
        setupMenuBar()
        store.present()
        if let pending {
            store.open(pending)
            self.pending = nil
        }
    }
    func application(_ sender: NSApplication, open urls: [URL]) {
        guard let url = urls.first else { return }
        if window == nil {
            pending = url
        } else {
            store.present()
            store.open(url)
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        store.present()
        return true
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if store.dirty { store.present() }
        return store.confirmReplace() ? .terminateNow : .terminateCancel
    }
    func applicationWillTerminate(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        for hotKey in hotKeys { UnregisterEventHotKey(hotKey) }
        if let hotKeyHandler { RemoveEventHandler(hotKeyHandler) }
    }

    private func menus() -> NSMenu {
        let main = NSMenu()
        func menu(_ title: String) -> NSMenu {
            let menu = NSMenu(title: title)
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
            return menu
        }
        let app = menu("Snapper")
        app.addItem(
            withTitle: "About Snapper", action: #selector(NSApp.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Snapper", action: #selector(NSApp.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Quit Snapper", action: #selector(NSApp.terminate(_:)), keyEquivalent: "q")
        let file = menu("File")
        let store = store
        file.addItem(ActionItem("Open Image or Project…", key: "o") { store.openImage() })
        let recent = NSMenu(title: "Open Recent")
        let item = NSMenuItem(title: "Open Recent", action: nil, keyEquivalent: "")
        item.submenu = recent
        file.addItem(item)
        recent.delegate = self
        file.addItem(ActionItem("Open Checkout Example") { store.showExample() })
        file.addItem(.separator())
        addCaptureItems(file)
        file.addItem(.separator())
        file.addItem(ActionItem("Save Image", key: "s") { store.save() })
        file.addItem(ActionItem("Save PNG As…", key: "s", modifiers: [.command, .shift]) { store.save(as: .png) })
        file.addItem(ActionItem("Save JPEG As…") { store.save(as: .jpeg) })
        file.addItem(
            ActionItem("Save Editable Project…", key: "s", modifiers: [.command, .option]) { store.saveProject() })
        file.addItem(ActionItem("Share…") { store.share() })
        file.addItem(.separator())
        file.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let edit = menu("Edit")
        edit.addItem(
            ActionItem("Undo", key: "z") { [weak self] in
                if let text = NSApp.keyWindow?.firstResponder as? NSTextView {
                    text.undoManager?.undo()
                } else {
                    self?.store.undo()
                }
            })
        edit.addItem(
            ActionItem("Redo", key: "z", modifiers: [.command, .shift]) {
                if let text = NSApp.keyWindow?.firstResponder as? NSTextView {
                    text.undoManager?.redo()
                } else {
                    store.undo(true)
                }
            })
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(
            ActionItem("Copy", key: "c") {
                if let text = NSApp.keyWindow?.firstResponder as? NSTextView {
                    text.copy(nil)
                } else {
                    store.copyImage()
                }
            })
        edit.addItem(
            ActionItem("Paste", key: "v") {
                if let text = NSApp.keyWindow?.firstResponder as? NSTextView {
                    text.paste(nil)
                } else {
                    store.importPasteboard()
                }
            })
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        edit.addItem(
            ActionItem("Copy Visible Text (OCR)", key: "t", modifiers: [.command, .shift]) { store.copyText() })
        edit.addItem(
            ActionItem("Copy Image and Close", key: "c", modifiers: [.command, .shift]) {
                store.copyImage(close: true)
            })

        let tools = menu("Tools")
        for tool in Tool.allCases {
            tools.addItem(ActionItem(tool.rawValue + "    " + tool.key) { store.tool = tool })
        }
        tools.addItem(.separator())
        tools.addItem(ActionItem("Delete Selected Annotation") { store.removeSelected() })
        tools.addItem(ActionItem("Scan for Sensitive Data…") { store.scan(true) })

        let qa = menu("QA")
        qa.addItem(ActionItem("Show QA Report", key: "r") { store.panel = .report })
        qa.addItem(
            ActionItem("Compare with Baseline…", key: "b", modifiers: [.command, .shift]) {
                store.panel = .compare
                store.chooseBaseline()
            })
        qa.addItem(
            ActionItem("Copy Markdown Report") {
                store.copyString(store.markdown(attachment: false), message: "Report copied")
            })
        qa.addItem(
            ActionItem("Export QA Evidence…", key: "e", modifiers: [.command, .shift]) { store.exportReport() })

        let view = menu("View")
        view.addItem(ActionItem("Show Style", key: "1") { store.panel = .style })
        view.addItem(ActionItem("Show Comparison", key: "3") { store.panel = .compare })
        view.addItem(ActionItem("Fit to Window", key: "0") { store.zoom = nil })
        view.addItem(ActionItem("Actual Size", key: "2") { store.zoom = 1 })
        view.addItem(ActionItem("Zoom In", key: "=") { store.zoomBy(1.25) })
        view.addItem(ActionItem("Zoom Out", key: "-") { store.zoomBy(0.8) })
        view.addItem(
            withTitle: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f"
        )
        .keyEquivalentModifierMask = [.command, .control]
        let windows = menu("Window")
        windows.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        NSApp.windowsMenu = windows
        let help = menu("Help")
        help.addItem(
            ActionItem("Snapper Quick Guide") {
                store.quickGuide()
            })
        return main
    }
    private func addCaptureItems(_ menu: NSMenu) {
        for capture in Capture.allCases {
            menu.addItem(
                ActionItem(capture.rawValue, key: capture.shortcut, modifiers: [.option, .control]) { [store] in
                    store.capture(capture)
                })
        }
    }
    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Snapper")
        item.button?.toolTip = "Snapper"
        let menu = NSMenu()
        menu.addItem(ActionItem("Show Snapper") { [store] in store.present() })
        menu.addItem(.separator())
        addCaptureItems(menu)
        menu.addItem(.separator())
        menu.addItem(
            ActionItem("Open Image…") { [store] in
                store.present()
                store.openImage()
            })
        menu.addItem(
            ActionItem("Paste Image") { [store] in
                store.present()
                store.importPasteboard()
            })
        menu.addItem(withTitle: "Quit Snapper", action: #selector(NSApp.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        status = item
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, evt, _ in
                var id = EventHotKeyID()
                guard
                    GetEventParameter(
                        evt, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                        nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                    id.signature == 0x534E_5052, Int(id.id) < Capture.allCases.count
                else { return OSStatus(eventNotHandledErr) }
                let kind = Capture.allCases[Int(id.id)]
                DispatchQueue.main.async { (NSApp.delegate as? AppDelegate)?.store.capture(kind) }
                return noErr
            }, 1, &event, nil, &hotKeyHandler)
        for (i, key) in [kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_3].enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x534E_5052, id: UInt32(i))
            if RegisterEventHotKey(
                UInt32(key), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &ref) == noErr,
                let ref
            {
                hotKeys.append(ref)
            } else {
                store.notify("A capture shortcut is in use. Use the camera menu.")
            }
        }
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for url in NSDocumentController.shared.recentDocumentURLs {
            menu.addItem(ActionItem(url.lastPathComponent) { [store] in store.open(url) })
        }
        if menu.items.isEmpty {
            menu.addItem(withTitle: "No recent items", action: nil, keyEquivalent: "")
        } else {
            menu.addItem(.separator())
            menu.addItem(ActionItem("Clear Menu") { NSDocumentController.shared.clearRecentDocuments(nil) })
        }
    }
}

extension Workspace {
    func quickGuide() {
        alert(
            "Snapper shortcuts",
            detail:
                "Capture with ⌃⌥4 (area), ⌃⌥5 (window), ⌃⌥3 (main screen). Open with ⌘O, paste with ⌘V or drop an image.\n\nV selects and moves annotations. Double-click text to edit. Delete removes the selection. Numbers 1–7 choose tools. Hold Option while dragging a shape for an ellipse.\n\nCopy with ⌘C and save with ⌘S. Open the report with ⌘R. Click a step number and then click the screenshot to place its pin. Use ⌘3 for comparison and ⌘1 for styling. Review all redactions before sharing. Editable projects include the original image."
        )
    }
}
