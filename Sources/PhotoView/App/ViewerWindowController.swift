// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import PhotoViewCore
import SwiftUI

/// One browser window. Turns menu items and keys into calls to its store.
@MainActor
final class ViewerWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let viewer: ViewerStore
    var onClose: ((ViewerWindowController) -> Void)?
    private var isEnteringFullScreen = false
    private var leavesFullScreenNext = false

    init(environment: AppEnvironment, cascadingFrom previous: NSWindow?) {
        viewer = ViewerStore(environment: environment)
        let host = NSHostingController(rootView: RootView(viewer: viewer))
        host.sceneBridgingOptions = [.title, .toolbars]
        host.sizingOptions = []
        let window = PhotoWindow(
            contentRect: CGRect(x: 0, y: 0, width: 1180, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.contentViewController = host
        window.minSize = CGSize(width: 720, height: 480)
        window.setContentSize(CGSize(width: 1180, height: 780))
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.isReleasedWhenClosed = false
        window.toolbarStyle = .unified
        super.init(window: window)
        window.delegate = self
        if let previous {
            window.setFrame(previous.frame.offsetBy(dx: 24, dy: -24), display: false)
        } else {
            window.center()
            window.setFrameUsingName("Viewer")
        }
        window.setFrameAutosaveName("Viewer")
        window.onKey = { [weak self] in self?.handle($0) ?? false }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    func open(_ urls: [URL]) {
        viewer.open(urls)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    // MARK: Window

    /// Asks before unsaved edits are lost. True when there are none or the user lets them go.
    func confirmLeavingEditor() -> Bool {
        guard let editor = viewer.editor else { return true }
        // Let a save that is being written finish first.
        guard !editor.isSaving else { return false }
        guard editor.hasUnsavedWork else {
            viewer.stopEditing()
            return true
        }
        window?.makeKeyAndOrderFront(nil)
        let alert = NSAlert()
        alert.messageText = "Discard your changes to “\(editor.item.name)”?"
        alert.informativeText = "The photo on disk stays as it was."
        alert.addButton(withTitle: "Keep Editing")
        alert.addButton(withTitle: "Discard").hasDestructiveAction = true
        guard alert.runModal() == .alertSecondButtonReturn else { return false }
        viewer.stopEditing()
        return true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { confirmLeavingEditor() }

    func windowWillClose(_ notification: Notification) {
        viewer.close()
        onClose?(self)
    }

    func windowWillEnterFullScreen(_ notification: Notification) {
        viewer.isFullScreen = true
        isEnteringFullScreen = true
    }

    func windowDidEnterFullScreen(_ notification: Notification) {
        isEnteringFullScreen = false
        // Still ignored inside this callback, so it waits for the next turn.
        if leavesFullScreenNext { Task { leaveFullScreen() } }
    }

    /// macOS ignores this while the window is still growing, so an early Escape is kept until that is done.
    private func leaveFullScreen() {
        leavesFullScreenNext = isEnteringFullScreen
        if !isEnteringFullScreen { window?.toggleFullScreen(nil) }
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        viewer.isFullScreen = false
        viewer.stopSlideshow()
    }

    func window(_ window: NSWindow, willUseFullScreenPresentationOptions proposed: NSApplication.PresentationOptions = []) -> NSApplication.PresentationOptions {
        [.fullScreen, .autoHideToolbar, .autoHideMenuBar, .autoHideDock]
    }

    // MARK: Keys

    private func handle(_ command: KeyCommand) -> Bool {
        if viewer.isEditing { return handleWhileEditing(command) }
        if viewer.mode == .gallery, handleInGallery(command) { return true }
        switch command {
        case .next, .down: viewer.step(by: 1)
        case .previous, .up: viewer.step(by: -1)
        case .first: viewer.goToEnd(last: false)
        case .last: viewer.goToEnd(last: true)
        case .zoomIn: viewer.canvas.zoomIn()
        case .zoomOut: viewer.canvas.zoomOut()
        case .fit: viewer.canvas.zoomToFit()
        case .fill: viewer.canvas.zoomToFill()
        case .actualSize: viewer.canvas.zoom(toPercent: 1)
        case .rotateLeft: viewer.rotate(clockwise: false)
        case .rotateRight: viewer.rotate(clockwise: true)
        case .fullScreen: window?.toggleFullScreen(nil)
        case .slideshow: toggleSlideshow(nil)
        case .playPause:
            if viewer.isSlideshowActive { viewer.pauseSlideshow(!viewer.isSlideshowPaused) } else { toggleSlideshow(nil) }
        case .gallery: viewer.setMode(viewer.mode == .gallery ? .photo : .gallery)
        case .edit: viewer.startEditing()
        case .info: viewer.settings.showsInfo.toggle()
        case .favorite: viewer.toggleFavorite()
        case .trash: viewer.moveToTrash()
        case .rename: renamePhoto(nil)
        case .open: return false
        case .escape: goBack()
        }
        return true
    }

    private func handleInGallery(_ command: KeyCommand) -> Bool {
        switch command {
        case .next: viewer.moveSelection(by: 1)
        case .previous: viewer.moveSelection(by: -1)
        case .down: viewer.moveSelection(by: viewer.galleryColumns)
        case .up: viewer.moveSelection(by: -viewer.galleryColumns)
        case .open: if let url = viewer.targets.first { viewer.openFromGallery(url) }
        case .zoomIn, .zoomOut, .fit, .fill, .actualSize, .rotateLeft, .rotateRight: return true
        default: return false
        }
        return true
    }

    private func handleWhileEditing(_ command: KeyCommand) -> Bool {
        switch command {
        case .trash: viewer.editor?.deleteSelected()
        case .zoomIn: viewer.canvas.zoomIn()
        case .zoomOut: viewer.canvas.zoomOut()
        case .fit: viewer.canvas.zoomToFit()
        case .escape:
            if viewer.editor?.selectedID != nil { viewer.editor?.selectedID = nil } else { _ = confirmLeavingEditor() }
        default: return false
        }
        return true
    }

    private func goBack() {
        if viewer.isSlideshowActive, !viewer.isFullScreen {
            viewer.stopSlideshow()
        } else if viewer.isFullScreen {
            leaveFullScreen()
        } else if !viewer.canvas.isFitted {
            viewer.canvas.zoomToFit()
        }
    }

    // MARK: Menu

    @objc func nextPhoto(_ sender: Any?) { viewer.step(by: 1) }
    @objc func previousPhoto(_ sender: Any?) { viewer.step(by: -1) }
    @objc func firstPhoto(_ sender: Any?) { viewer.goToEnd(last: false) }
    @objc func lastPhoto(_ sender: Any?) { viewer.goToEnd(last: true) }
    @objc func zoomIn(_ sender: Any?) { viewer.canvas.zoomIn() }
    @objc func zoomOut(_ sender: Any?) { viewer.canvas.zoomOut() }
    @objc func zoomToFit(_ sender: Any?) { viewer.canvas.zoomToFit() }
    @objc func zoomToActualSize(_ sender: Any?) { viewer.canvas.zoom(toPercent: 1) }
    @objc func toggleGallery(_ sender: Any?) { viewer.setMode(viewer.mode == .gallery ? .photo : .gallery) }
    @objc func toggleFilmstrip(_ sender: Any?) { viewer.settings.showsFilmstrip.toggle() }
    @objc func toggleInfo(_ sender: Any?) { viewer.settings.showsInfo.toggle() }
    @objc func cancelEditing(_ sender: Any?) { _ = confirmLeavingEditor() }
    @objc func editPhoto(_ sender: Any?) { viewer.startEditing() }
    @objc func toggleFavorite(_ sender: Any?) { viewer.toggleFavorite() }
    @objc func moveToTrash(_ sender: Any?) { viewer.moveToTrash() }
    @objc func copyText(_ sender: Any?) { viewer.copyText() }
    @objc func exportPhotos(_ sender: Any?) { viewer.exporting = viewer.targets }
    @objc func showShortcuts(_ sender: Any?) { viewer.showsShortcuts = true }
    @objc func revealInFinder(_ sender: Any?) { NSWorkspace.shared.activateFileViewerSelecting(viewer.targets) }

    @objc func renamePhoto(_ sender: Any?) {
        guard let url = viewer.targets.first else { return }
        viewer.renaming = viewer.sequence.items.first { $0.url == url }
    }

    @objc func rotateLeft(_ sender: Any?) {
        if let editor = viewer.editor { editor.turn(clockwise: false) } else { viewer.rotate(clockwise: false) }
    }

    @objc func rotateRight(_ sender: Any?) {
        if let editor = viewer.editor { editor.turn(clockwise: true) } else { viewer.rotate(clockwise: true) }
    }

    @objc func toggleSlideshow(_ sender: Any?) {
        if viewer.isSlideshowActive {
            viewer.stopSlideshow()
        } else {
            viewer.startSlideshow()
            if viewer.isSlideshowActive, !viewer.isFullScreen { window?.toggleFullScreen(nil) }
        }
    }

    @objc func undoChange(_ sender: Any?) {
        if let text = window?.firstResponder as? NSTextView, let manager = text.undoManager, manager.canUndo {
            manager.undo()
        } else if let editor = viewer.editor {
            editor.undo()
        } else {
            viewer.undoFileChange()
        }
    }

    @objc func redoChange(_ sender: Any?) {
        if let text = window?.firstResponder as? NSTextView, let manager = text.undoManager, manager.canRedo {
            manager.redo()
        } else {
            viewer.editor?.redo()
        }
    }

    @objc func copy(_ sender: Any?) {
        let urls = viewer.targets
        guard !urls.isEmpty else { return }
        NSPasteboard.general.clearContents()
        if urls.count == 1, viewer.currentTurns == 0, let image = NSImage(contentsOf: urls[0]) {
            // The file for Finder and the picture for apps that paste images.
            let item = NSPasteboardItem()
            item.setString(urls[0].absoluteString, forType: .fileURL)
            if let data = image.tiffRepresentation { item.setData(data, forType: .tiff) }
            NSPasteboard.general.writeObjects([item])
        } else {
            NSPasteboard.general.writeObjects(urls as [NSURL])
        }
        viewer.notice = Notice(text: urls.count == 1 ? "Photo copied" : "\(urls.count) photos copied")
    }

    override func selectAll(_ sender: Any?) {
        if viewer.mode == .gallery { viewer.selection = Set(viewer.sequence.items.map(\.url)) }
    }

    @objc func copyToFolder(_ sender: Any?) { transfer(moving: false) }
    @objc func moveToFolder(_ sender: Any?) { transfer(moving: true) }

    private func transfer(moving: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = moving ? "Move" : "Copy"
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        viewer.transfer(to: folder, moving: moving)
    }

    @objc func setDesktopPicture(_ sender: Any?) {
        guard let url = viewer.targets.first, let screen = window?.screen ?? NSScreen.main else { return }
        do {
            try NSWorkspace.shared.setDesktopImageURL(url, for: screen)
            viewer.notice = Notice(text: "Set as desktop picture")
        } catch {
            viewer.show(error)
        }
    }

    @objc func savePhoto(_ sender: Any?) {
        if let editor = viewer.editor {
            if editor.canReplaceOriginal { viewer.saveEdits() } else { savePhotoCopy(sender) }
        } else {
            viewer.saveRotation()
        }
    }

    @objc func savePhotoCopy(_ sender: Any?) {
        guard let editor = viewer.editor, let window else { return }
        let type = editor.copyType
        let suffix = type == .jpeg ? "jpg" : type.preferredFilenameExtension ?? "png"
        let name = editor.item.url.deletingPathExtension().lastPathComponent + " edited." + suffix
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.directoryURL = editor.item.url.deletingLastPathComponent()
        panel.nameFieldStringValue = FileActions.freeURL(for: name, in: editor.item.url.deletingLastPathComponent()).lastPathComponent
        panel.beginSheetModal(for: window) { [viewer] response in
            if response == .OK, let url = panel.url { viewer.saveEditedCopy(to: url) }
        }
    }

    @objc func printPhoto(_ sender: Any?) {
        guard let window, let shown = viewer.shown, let item = viewer.current else { return }
        Task {
            let image = (try? await viewer.loader.fullPhoto(item)) ?? shown.image
            let info = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo.shared
            info.orientation = image.width > image.height ? .landscape : .portrait
            info.horizontalPagination = .fit
            info.verticalPagination = .fit
            info.isHorizontallyCentered = true
            info.isVerticallyCentered = true
            let area = CGSize(width: info.paperSize.width - info.leftMargin - info.rightMargin, height: info.paperSize.height - info.topMargin - info.bottomMargin)
            let view = NSImageView(frame: CGRect(origin: .zero, size: area))
            view.image = NSImage(cgImage: image, size: .zero)
            view.imageScaling = .scaleProportionallyUpOrDown
            let operation = NSPrintOperation(view: view, printInfo: info)
            operation.jobTitle = item.name
            operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let hasPhoto = viewer.current != nil, isEditing = viewer.isEditing
        let isTyping = window?.firstResponder is NSText
        switch item.action {
        case #selector(toggleGallery(_:)):
            item.state = viewer.mode == .gallery ? .on : .off
            return !isEditing && viewer.sequence.totalCount > 0
        case #selector(toggleFilmstrip(_:)):
            item.state = viewer.settings.showsFilmstrip ? .on : .off
            return !isEditing
        case #selector(toggleInfo(_:)):
            item.state = viewer.settings.showsInfo ? .on : .off
            return !isEditing
        case #selector(toggleFavorite(_:)):
            item.state = viewer.current?.isFavorite == true ? .on : .off
            return hasPhoto && !isEditing
        case #selector(toggleSlideshow(_:)):
            item.title = viewer.isSlideshowActive ? "Stop Slide Show" : "Slide Show"
            return viewer.sequence.items.count > 1 && !isEditing
        case #selector(undoChange(_:)):
            return isTyping || (viewer.editor?.canUndo ?? viewer.canUndoFileChange)
        case #selector(redoChange(_:)):
            return isTyping || viewer.editor?.canRedo == true
        case #selector(savePhoto(_:)):
            return viewer.editor.map { $0.isChanged && !$0.isSaving } ?? viewer.canSaveRotation
        case #selector(savePhotoCopy(_:)):
            return viewer.editor.map { !$0.isSaving } ?? false
        case #selector(rotateLeft(_:)), #selector(rotateRight(_:)):
            return hasPhoto && viewer.mode == .photo
        case #selector(zoomIn(_:)), #selector(zoomOut(_:)), #selector(zoomToFit(_:)), #selector(zoomToActualSize(_:)):
            return hasPhoto && viewer.mode == .photo
        case #selector(moveToTrash(_:)):
            return hasPhoto && !isEditing && !isTyping
        case #selector(selectAll(_:)):
            return viewer.mode == .gallery
        case #selector(showShortcuts(_:)):
            return true
        default:
            return hasPhoto && !isEditing
        }
    }
}
