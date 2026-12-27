<div align="center">

<img src="docs/images/icon.png" width="112" alt="PhotoView icon">

# PhotoView

**A free photo viewer and image editor for Mac that moves through a whole folder with the arrow keys.**

Open one photo and press → for the next, like the photo viewer on Windows. Zoom, slide show, gallery and a full editor are in the same window.

Free and open source · No account, no ads, no tracking · Native, about 2 MB

### [Download for Mac](https://github.com/heron15/PhotoView/releases/latest/download/PhotoView.dmg)

macOS 15 or later · Apple silicon (M1 or newer) · [All versions](https://github.com/heron15/PhotoView/releases) · [What's new](CHANGELOG.md)

<img src="docs/images/viewer.png" width="820" alt="PhotoView showing a landscape with previous and next arrows, zoom controls and a filmstrip">

</div>

Or install it with [Homebrew](https://brew.sh):

```bash
brew tap heron15/photoview https://github.com/heron15/PhotoView
brew trust heron15/photoview     # newer versions of Homebrew ask for this once
brew install --cask photoview
```

## View photos

- Next and previous photo with the arrow keys, on-screen arrows, a swipe or the filmstrip
- Zoom with the mouse wheel, a pinch, a double-click or the keyboard, and drag to move around
- Slide show with timing, shuffle and repeat, and full screen
- Info panel with camera, lens, exposure, place and histogram
- Opens JPEG, PNG, HEIC, WebP, AVIF, TIFF, BMP, SVG, camera RAW, and moving GIF, APNG and WebP

## Manage photos

<img src="docs/images/gallery.png" width="820" alt="Gallery with search, favorites, sorting and thumbnail size">

- Gallery with search, favorites, sorting and multiple selection
- Rename, copy, move, share, print, set as desktop picture, or open in another app
- Move to Trash, with undo (⌘Z)
- Convert and resize one photo or many to JPEG, PNG, HEIC or TIFF, and remove the location
- Copy the text in a photo

## Edit photos

<img src="docs/images/editor.png" width="820" alt="Photo editor with light and color sliders">

- Auto enhance, sliders for light, color and detail, and 12 filters
- Crop to fixed shapes, straighten, rotate and flip
- Pen, highlighter, line, arrow, shapes, text, and blocks that hide private parts
- Blur, whiten or remove the background
- 200 undo steps. Hold **Compare** to see the original

Saving over a photo puts the original in the Trash. WebP, RAW, SVG and moving pictures are saved as a new copy.

## Keyboard shortcuts

| Key | Action |
|---|---|
| ← → | Previous or next photo |
| Home, End | First or last photo |
| + − | Zoom in or out |
| 0, 1, 2 | Fit, actual size, fill |
| Space, F5 | Slide show |
| F | Full screen |
| G, E, I | Gallery, edit, info |
| L, R | Rotate left or right |
| S | Favorite |
| F2 | Rename |
| Delete | Move to Trash |

The full list is in the app under **Help → Keyboard Shortcuts** (⌘/).

## Install

1. [Download PhotoView.dmg](https://github.com/heron15/PhotoView/releases/latest/download/PhotoView.dmg), open it and drag PhotoView to Applications.
2. Open PhotoView. macOS blocks it the first time, because the app is not notarized by Apple.
3. Go to **System Settings → Privacy & Security**, scroll down and choose **Open Anyway** next to PhotoView.

**Make it the default photo viewer:** open **PhotoView → Settings** and choose **Make Default**. Or select a photo in Finder, press ⌘I, choose PhotoView under **Open with** and click **Change All**.

macOS asks once for each of Desktop, Documents and Downloads. PhotoView needs this to show the other photos of a folder.

**Update:** PhotoView looks for a new version once a day and tells you in the window. **Install and Reopen** in Settings downloads it, checks that it is signed by the developer, replaces the app and shows your photo again. You can turn the daily check off, or look right away with **Check for Updates…** in the ⋯ menu. Your access to folders stays after an update. Only the step from 1.1.1 or older may ask for it once more.

**Remove:** move PhotoView to the Trash.

## Privacy

Everything happens on your Mac, including finding text and backgrounds. PhotoView has no analytics and keeps no cache of your photos on disk. It uses the internet for one thing only: asking GitHub for the newest version, and downloading it when you choose to. Nothing about you, your Mac or your photos is sent. **Show in Maps** opens Apple Maps with the place of the photo, only when you click it.

Found a security problem? Please [report it privately](SECURITY.md).

## Build it yourself

Needs Xcode; built and tested with Xcode 27. There are no third-party dependencies.

```bash
open Package.swift      # open in Xcode
scripts/test.sh         # run the tests; real windows open for a few seconds
scripts/build-app.sh    # create dist/PhotoView.app
scripts/make-dmg.sh     # create the installer, dist/PhotoView-<version>.dmg
scripts/make-icon.sh    # redraw the app icon
scripts/release.sh      # publish the current version on GitHub, signed for the app's own updates
```

`scripts/release.sh` signs the update with the private key in `~/.config/photoview/update-key`. `swift scripts/update-key.swift public` creates that key the first time and prints its public half, which belongs in `UpdateStore.publicKey`. Keep a copy of the key somewhere safe and never commit it: without it, installed copies cannot accept your next version. In a fork, also change `UpdateStore.repository`.

The app itself is signed with the certificate in `~/.config/photoview/signing.p12`, the same one [MacCare](https://github.com/heron15/MacCare) uses. macOS ties permissions to it, so keep a copy and never commit it. In a fork, create your own with [signing-certificate.sh](https://github.com/heron15/MacCare/blob/main/scripts/signing-certificate.sh) and `MACCARE_CERTIFICATE=~/.config/photoview/signing.p12`.

## Structure

```
Sources/
  PhotoViewCore/     No UI. Everything here can be tested without a window.
    Library/         Folder reading, sorting, file actions
    Decoding/        Reading photos and animations
    Metadata/        Camera details, histogram, text
    Viewing/         Zoom and slide show order
    Editing/         Edit steps, rendering, markup, crop, background
    Export/          Saving and converting
    Updates/         Finds a new version, checks its signature and replaces the app
  PhotoView/
    App/             Windows, menus, keys
    Stores/          State of a window, the editor and settings
    Features/        One folder per screen
    Services/        Default app, opening in other apps
    DesignSystem/    Shared views
Tests/
  PhotoViewCoreTests/
  PhotoViewTests/    Sends keys and mouse events to real windows
```

Rules worth keeping:
- Originals are never overwritten in place by an edit; `PhotoSaver.replace` moves them to the Trash first.
- The editor preview and the saved file use the same renderer, and every size is relative to the photo.
- `CanvasModel` publishes zoom changes after layout. Publishing during layout crashes AppKit.

## Contributing

Bug reports, ideas and pull requests are welcome. Please [open an issue](https://github.com/heron15/PhotoView/issues) first for larger changes, and run `scripts/test.sh` before sending a pull request. Contributions are published under the license below.

## Developer

PhotoView is made by **Heronmoy Biswas**, software engineer and Flutter app developer. Also by the same developer: [MacCare](https://github.com/heron15/MacCare), a free app that looks after your Mac.

[GitHub](https://github.com/heron15) · [LinkedIn](https://www.linkedin.com/in/heronmoy15/)

## License

Copyright © 2026 Heronmoy Biswas. PhotoView is free software under the [GNU General Public License v3](LICENSE), with [additional terms](NOTICE.md).

You may use, study, change and share it. If you share a changed version, you must publish its source code under the same license, keep the author's credit, mark it as changed, and give it its own name and logo.
