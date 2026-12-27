// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit

/// The menu bar and the menu of a photo. Actions without a target go to the front window.
@MainActor
enum MainMenu {
    private typealias Viewer = ViewerWindowController

    static func make(recentsDelegate: any NSMenuDelegate) -> NSMenu {
        let menu = NSMenu()
        for submenu in [app(), file(recentsDelegate), edit(), view(), photo(), go(), window(), help()] {
            let item = NSMenuItem()
            item.submenu = submenu
            menu.addItem(item)
        }
        return menu
    }

    /// Shown with a right click on the photo.
    static func photoContext() -> NSMenu {
        build("", [
            item("Edit", #selector(Viewer.editPhoto(_:))),
            item("Copy", #selector(Viewer.copy(_:))),
            item("Copy Text in Photo", #selector(Viewer.copyText(_:))),
            nil,
            item("Rotate Left", #selector(Viewer.rotateLeft(_:))),
            item("Rotate Right", #selector(Viewer.rotateRight(_:))),
            nil,
            item("Favorite", #selector(Viewer.toggleFavorite(_:))),
            item("Rename…", #selector(Viewer.renamePhoto(_:))),
            item("Copy to Folder…", #selector(Viewer.copyToFolder(_:))),
            item("Move to Folder…", #selector(Viewer.moveToFolder(_:))),
            item("Show in Finder", #selector(Viewer.revealInFinder(_:))),
            item("Set as Desktop Picture", #selector(Viewer.setDesktopPicture(_:))),
            nil,
            item("Move to Trash", #selector(Viewer.moveToTrash(_:))),
        ])
    }

    private static func app() -> NSMenu {
        let services = NSMenu(title: "Services")
        NSApp.servicesMenu = services
        let servicesItem = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        servicesItem.submenu = services
        return build("PhotoView", [
            item("About PhotoView", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            item("Check for Updates…", #selector(AppDelegate.checkForUpdates(_:))),
            nil,
            item("Settings…", #selector(AppDelegate.showSettings(_:)), ","),
            nil,
            servicesItem,
            nil,
            item("Hide PhotoView", #selector(NSApplication.hide(_:)), "h"),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Show All", #selector(NSApplication.unhideAllApplications(_:))),
            nil,
            item("Quit PhotoView", #selector(NSApplication.terminate(_:)), "q"),
        ])
    }

    private static func file(_ recentsDelegate: any NSMenuDelegate) -> NSMenu {
        let recents = NSMenu(title: "Open Recent")
        recents.delegate = recentsDelegate
        let recentsItem = NSMenuItem(title: "Open Recent", action: nil, keyEquivalent: "")
        recentsItem.submenu = recents
        return build("File", [
            item("New Window", #selector(AppDelegate.newWindow(_:)), "n"),
            item("Open…", #selector(AppDelegate.openDocument(_:)), "o"),
            recentsItem,
            nil,
            item("Close", #selector(NSWindow.performClose(_:)), "w"),
            item("Save", #selector(Viewer.savePhoto(_:)), "s"),
            item("Save a Copy…", #selector(Viewer.savePhotoCopy(_:)), "s", [.command, .shift]),
            item("Export…", #selector(Viewer.exportPhotos(_:)), "e", [.command, .shift]),
            nil,
            item("Rename…", #selector(Viewer.renamePhoto(_:))),
            item("Copy to Folder…", #selector(Viewer.copyToFolder(_:))),
            item("Move to Folder…", #selector(Viewer.moveToFolder(_:))),
            item("Show in Finder", #selector(Viewer.revealInFinder(_:)), "r", [.command, .shift]),
            item("Move to Trash", #selector(Viewer.moveToTrash(_:)), "\u{8}"),
            nil,
            item("Print…", #selector(Viewer.printPhoto(_:)), "p"),
        ])
    }

    private static func edit() -> NSMenu {
        build("Edit", [
            item("Undo", #selector(Viewer.undoChange(_:)), "z"),
            item("Redo", #selector(Viewer.redoChange(_:)), "z", [.command, .shift]),
            nil,
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Copy Text in Photo", #selector(Viewer.copyText(_:)), "c", [.command, .shift]),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSResponder.selectAll(_:)), "a"),
        ])
    }

    private static func view() -> NSMenu {
        build("View", [
            item("Gallery", #selector(Viewer.toggleGallery(_:)), "g"),
            item("Filmstrip", #selector(Viewer.toggleFilmstrip(_:)), "t"),
            item("Info", #selector(Viewer.toggleInfo(_:)), "i"),
            nil,
            item("Zoom In", #selector(Viewer.zoomIn(_:)), "+"),
            item("Zoom Out", #selector(Viewer.zoomOut(_:)), "-"),
            item("Zoom to Fit", #selector(Viewer.zoomToFit(_:)), "9"),
            item("Actual Size", #selector(Viewer.zoomToActualSize(_:)), "0"),
            nil,
            item("Slide Show", #selector(Viewer.toggleSlideshow(_:)), "\r", [.command]),
            item("Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
    }

    private static func photo() -> NSMenu {
        build("Photo", [
            item("Edit", #selector(Viewer.editPhoto(_:)), "e"),
            nil,
            item("Rotate Left", #selector(Viewer.rotateLeft(_:)), "l"),
            item("Rotate Right", #selector(Viewer.rotateRight(_:)), "r"),
            nil,
            item("Favorite", #selector(Viewer.toggleFavorite(_:)), "d"),
            item("Set as Desktop Picture", #selector(Viewer.setDesktopPicture(_:))),
        ])
    }

    private static func go() -> NSMenu {
        build("Go", [
            item("Next Photo", #selector(Viewer.nextPhoto(_:)), "]"),
            item("Previous Photo", #selector(Viewer.previousPhoto(_:)), "["),
            item("First Photo", #selector(Viewer.firstPhoto(_:))),
            item("Last Photo", #selector(Viewer.lastPhoto(_:))),
        ])
    }

    private static func window() -> NSMenu {
        let menu = build("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:))),
            nil,
            item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:))),
        ])
        NSApp.windowsMenu = menu
        return menu
    }

    private static func help() -> NSMenu {
        let menu = build("Help", [item("Keyboard Shortcuts", #selector(Viewer.showShortcuts(_:)), "/")])
        NSApp.helpMenu = menu
        return menu
    }

    private static func build(_ title: String, _ items: [NSMenuItem?]) -> NSMenu {
        let menu = NSMenu(title: title)
        items.forEach { menu.addItem($0 ?? .separator()) }
        return menu
    }

    private static func item(_ title: String, _ action: Selector, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        return item
    }
}
