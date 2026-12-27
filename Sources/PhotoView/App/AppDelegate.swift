// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import PhotoViewCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let environment = AppEnvironment()
    private var windows: [ViewerWindowController] = []
    private var settingsWindow: NSWindow?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.mainMenu = MainMenu.make(recentsDelegate: self)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Opening a photo from Finder has already made a window by now.
        if windows.isEmpty { newWindow(nil) }
        NSApp.activate()
        environment.updates.onFound = { [weak self] release in
            self?.frontWindow?.viewer.notice = Notice(text: "PhotoView \(release.version) is available", actionTitle: "Update…") { self?.showSettings(nil) }
        }
        environment.updates.start()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        open(urls)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if windows.isEmpty { newWindow(nil) }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        windows.allSatisfy { $0.confirmLeavingEditor() } ? .terminateNow : .terminateCancel
    }

    // MARK: Opening

    /// Shows photos in the front window, or in a new one when that window has unsaved edits the user wants to keep.
    func open(_ urls: [URL], inNewWindow: Bool = false) {
        let urls = urls.filter { $0.isFileURL }
        guard !urls.isEmpty else { return }
        urls.forEach(NSDocumentController.shared.noteNewRecentDocumentURL)
        if !inNewWindow, let front = frontWindow, !front.viewer.isEditing || front.confirmLeavingEditor() {
            front.open(urls)
        } else {
            makeWindow().open(urls)
        }
    }

    @objc func newWindow(_ sender: Any?) {
        makeWindow().showWindow(nil)
    }

    @objc func openDocument(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image, .folder]
        panel.message = "Choose photos or a folder"
        if panel.runModal() == .OK { open(panel.urls) }
    }

    @objc func openRecent(_ sender: NSMenuItem) {
        if let url = sender.representedObject as? URL { open([url]) }
    }

    @objc func showSettings(_ sender: Any?) {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsScreen(settings: environment.settings, updates: environment.updates) { [weak self] in self?.installUpdate() }))
            window.title = "Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc func checkForUpdates(_ sender: Any?) {
        showSettings(sender)
        Task { await environment.updates.check() }
    }

    /// The app closes to update, so unsaved edits are settled before anything is downloaded.
    private func installUpdate() {
        guard windows.allSatisfy({ $0.confirmLeavingEditor() }) else { return }
        Task { await environment.updates.install { self.frontWindow?.viewer.current?.url } }
    }

    private var frontWindow: ViewerWindowController? { windows.first { $0.window?.isMainWindow == true } ?? windows.last }

    private func makeWindow() -> ViewerWindowController {
        let controller = ViewerWindowController(environment: environment, cascadingFrom: windows.last?.window)
        controller.onClose = { [weak self] closed in self?.windows.removeAll { $0 === closed } }
        windows.append(controller)
        return controller
    }
}

extension AppDelegate: NSMenuDelegate {
    /// Fills "Open Recent" each time it is shown.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let recents = NSDocumentController.shared.recentDocumentURLs
        for url in recents {
            let item = menu.addItem(withTitle: url.lastPathComponent, action: #selector(openRecent(_:)), keyEquivalent: "")
            item.representedObject = url
            item.target = self
            item.toolTip = url.path
        }
        if !recents.isEmpty { menu.addItem(.separator()) }
        menu.addItem(withTitle: "Clear Menu", action: recents.isEmpty ? nil : #selector(NSDocumentController.clearRecentDocuments(_:)), keyEquivalent: "")
            .target = NSDocumentController.shared
    }
}
