// PhotoView © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import Observation
import PhotoViewCore

/// What the canvas shows.
struct ShownPhoto {
    let url: URL
    var image: CGImage
    /// Size of the file, which can be larger than `image`.
    var pixelSize: CGSize
    /// A small stand-in while the photo itself is loading.
    var isPlaceholder = false
    var isAnimated = false
}

/// A short message at the bottom of the window.
struct Notice: Identifiable {
    let id = UUID()
    let text: String
    var isProblem = false
    var actionTitle: String?
    var action: (@MainActor () -> Void)?
}

/// One window: which photos it browses and what it is doing.
@MainActor
@Observable
final class ViewerStore {
    enum Mode { case photo, gallery }

    let settings: SettingsStore
    let thumbnails: ThumbnailStore
    let canvas = CanvasModel()
    @ObservationIgnored let loader: PhotoLoader

    private(set) var sequence: PhotoSequence
    private(set) var shown: ShownPhoto?
    /// Why the current photo cannot be shown.
    private(set) var problem: String?
    private(set) var isReading = false
    private(set) var folder: URL?
    var mode = Mode.photo
    var editor: EditorStore?
    var notice: Notice?
    var isFullScreen = false
    var isAnimationPaused = false
    /// Photos picked in the gallery.
    var selection: Set<URL> = []
    var galleryColumns = 1

    // Sheets
    var renaming: PhotoItem?
    var exporting: [URL]?
    var showsShortcuts = false

    /// Clockwise turns made while viewing that are not saved in the file.
    private(set) var turns: [URL: Int] = [:]

    // Slide show
    private(set) var isSlideshowActive = false
    private(set) var isSlideshowPaused = false
    @ObservationIgnored private var slideshowOrder = SlideshowOrder(isShuffled: false, repeats: false)
    @ObservationIgnored private var slideshowTask: Task<Void, Never>?
    @ObservationIgnored private var wakeLock: (any NSObjectProtocol)?

    @ObservationIgnored private let animation = AnimationPlayer()
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private let fileQueue = BackgroundQueue(name: "files", width: 1)
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var sharpenTask: Task<Void, Never>?
    @ObservationIgnored private var readTask: Task<Void, Never>?
    @ObservationIgnored private var pendingSelection: URL?
    @ObservationIgnored private var loadedKey: NSString?
    @ObservationIgnored private var direction = 1
    @ObservationIgnored private var undoStack: [() throws -> URL?] = []

    init(environment: AppEnvironment) {
        settings = environment.settings
        thumbnails = environment.thumbnails
        loader = environment.loader
        sequence = PhotoSequence(sort: environment.settings.sort)
        canvas.onViewportChange = { [weak self] in self?.sharpenIfNeeded() }
        canvas.onBrowse = { [weak self] in self?.step(by: $0) }
    }

    var current: PhotoItem? { sequence.current }
    var isEditing: Bool { editor != nil }
    var isEmpty: Bool { sequence.totalCount == 0 && !isReading }
    var currentTurns: Int { current.flatMap { turns[$0.url] } ?? 0 }

    /// The photos an action applies to: the picked ones in the gallery, otherwise the one shown.
    var targets: [URL] {
        if mode == .gallery, !selection.isEmpty { return sequence.items.map(\.url).filter(selection.contains) }
        return current.map { [$0.url] } ?? []
    }

    // MARK: Opening

    /// One photo opens with the rest of its folder; several open as a list of their own.
    func open(_ urls: [URL]) {
        let urls = urls.map(\.standardizedFileURL)
        stopSlideshow()
        editor = nil
        selection = []
        problem = nil
        pendingSelection = nil
        sequence.setFilter(.init())
        readTask?.cancel()
        if urls.count == 1, let url = urls.first {
            if FolderReader.isFolder(url) {
                mode = .gallery
                sequence.replace(with: [])
                watch(url, selecting: nil)
            } else {
                // Show the photo at once; its folder may take a moment to read.
                mode = .photo
                sequence.replace(with: [PhotoItem(reading: url) ?? PhotoItem(url: url)])
                loadCurrent()
                watch(url.deletingLastPathComponent(), selecting: url)
            }
        } else {
            folder = nil
            watcher = nil
            mode = .photo
            let items = urls.flatMap { url in FolderReader.isFolder(url) ? (try? FolderReader.photos(in: url)) ?? [] : [url].compactMap(PhotoItem.init(reading:)) }
            sequence.replace(with: items, selecting: items.first?.url)
            loadCurrent()
        }
    }

    private func watch(_ folder: URL, selecting url: URL?) {
        self.folder = folder
        isReading = true
        read(folder, selecting: url)
        watcher = FolderWatcher(folder: folder) { [weak self] in
            Task { @MainActor in self?.folderChanged() }
        }
    }

    private func folderChanged() {
        guard let folder else { return }
        // Several files often change together, such as while copying.
        read(folder, selecting: nil, delay: .milliseconds(300))
    }

    private func read(_ folder: URL, selecting wanted: URL?, delay: Duration = .zero) {
        readTask?.cancel()
        // The watcher can start another read before this one ends. The photo to show must survive that.
        if let wanted { pendingSelection = wanted }
        readTask = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            let result: Result<[PhotoItem], any Error>
            do { result = .success(try await fileQueue.run { try FolderReader.photos(in: folder) }) } catch { result = .failure(error) }
            guard !Task.isCancelled, self.folder == folder else { return }
            isReading = false
            let url = pendingSelection
            pendingSelection = nil
            switch result {
            case .success(var items):
                // Keep a photo opened by name even when its type is not one the folder list would include.
                if let url, !items.contains(where: { $0.url == url }) { items.append(PhotoItem(reading: url) ?? PhotoItem(url: url)) }
                sequence.replace(with: items, selecting: url)
                selection.formIntersection(items.map(\.url))
                loadCurrent()
            case .failure:
                // A photo that was opened directly can still be shown.
                if sequence.totalCount == 0 { problem = PhotoError.unreadable(folder.lastPathComponent).errorDescription }
            }
        }
    }

    // MARK: Browsing

    func step(by step: Int) {
        guard editor == nil else { return }
        direction = step
        if sequence.move(by: step, wraps: settings.wrapsAround) {
            loadCurrent()
            restartSlideTimer()
        }
    }

    func canStep(by step: Int) -> Bool { sequence.position(movingBy: step, wraps: settings.wrapsAround) != nil }

    func goToEnd(last: Bool) {
        guard editor == nil else { return }
        sequence.move(to: last ? .max : 0)
        loadCurrent()
    }

    func select(_ url: URL) {
        sequence.select(url)
        loadCurrent()
    }

    func openFromGallery(_ url: URL) {
        mode = .photo
        select(url)
    }

    func setMode(_ mode: Mode) {
        guard editor == nil else { return }
        stopSlideshow()
        self.mode = mode
        if mode == .gallery { selection = current.map { [$0.url] } ?? [] }
        loadCurrent()
    }

    func setSort(_ sort: PhotoSort) {
        settings.sort = sort
        sequence.setSort(sort)
        prepareNeighbours()
    }

    func setFilter(_ filter: PhotoSequence.Filter) {
        sequence.setFilter(filter)
        selection.formIntersection(sequence.items.map(\.url))
        loadCurrent()
    }

    /// Moves the picked photo in the gallery with the arrow keys.
    func moveSelection(by step: Int) {
        let items = sequence.items
        guard !items.isEmpty else { return }
        let start = selection.count == 1 ? items.firstIndex { selection.contains($0.url) } : sequence.index
        let target = start.map { $0 + step } ?? 0
        guard items.indices.contains(target) else { return }
        selection = [items[target].url]
        sequence.select(items[target].url)
        loadCurrent()
    }

    // MARK: Showing

    private func loadCurrent(fades: Bool = false) {
        guard let item = current else {
            loadTask?.cancel()
            sharpenTask?.cancel()
            animation.stop()
            shown = nil
            loadedKey = nil
            return
        }
        prepareNeighbours()
        guard loadedKey != item.cacheKey else { return }
        loadedKey = item.cacheKey
        loadTask?.cancel()
        sharpenTask?.cancel()
        animation.stop()
        isAnimationPaused = false
        problem = nil

        if let photo = loader.cached(item) {
            show(photo, of: item, fades: fades)
            return
        }
        if !fades, let small = thumbnails.cached(item) {
            // The real size is not known yet. A very large one makes the stand-in fill the same space.
            let size = CGSize(width: small.width * 100, height: small.height * 100)
            shown = ShownPhoto(url: item.url, image: small, pixelSize: size, isPlaceholder: true)
        }
        loadTask = Task {
            do {
                let photo = try await loader.photo(item)
                if !Task.isCancelled { show(photo, of: item, fades: fades) }
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                shown = nil
                problem = error.localizedDescription
            }
        }
    }

    private func show(_ photo: LoadedPhoto, of item: PhotoItem, fades: Bool) {
        canvas.fadesNext = fades
        shown = ShownPhoto(url: item.url, image: photo.image, pixelSize: photo.header.pixelSize, isAnimated: photo.header.isAnimated)
        if photo.header.isAnimated {
            animation.play(item.url) { [weak self] frame in
                guard let self, shown?.url == item.url else { return }
                shown?.image = frame
            }
        }
    }

    private func prepareNeighbours() {
        guard let current else { return }
        let steps = [direction, -direction, direction * 2]
        let neighbours = steps.compactMap { sequence.position(movingBy: $0, wraps: settings.wrapsAround) }.map { sequence.items[$0] }
        // In the gallery only thumbnails are visible, so nothing more is decoded.
        loader.prepare(mode == .photo ? [current] + neighbours : [current])
    }

    /// Loads every pixel once the user zooms in further than the screen-sized version can show.
    private func sharpenIfNeeded() {
        guard editor == nil, let shown, let item = current, item.url == shown.url, !shown.isPlaceholder, !shown.isAnimated,
              CGFloat(max(shown.image.width, shown.image.height)) < min(max(shown.pixelSize.width, shown.pixelSize.height), CGFloat(ImageDecoder.longestSide)),
              canvas.shownPixels > CGFloat(max(shown.image.width, shown.image.height)) * 1.05
        else { return }
        sharpenTask?.cancel()
        sharpenTask = Task {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let full = try? await loader.fullPhoto(item), !Task.isCancelled, self.shown?.url == item.url else { return }
            self.shown?.image = full
        }
    }

    func toggleAnimation() {
        guard shown?.isAnimated == true else { return }
        isAnimationPaused.toggle()
        if isAnimationPaused { animation.pause() } else { animation.resume() }
    }

    /// Frees what a closed window no longer needs.
    func close() {
        stopSlideshow()
        loadTask?.cancel()
        sharpenTask?.cancel()
        readTask?.cancel()
        animation.stop()
        watcher = nil
        folder = nil
    }

    // MARK: Slide show

    func startSlideshow() {
        guard editor == nil, sequence.items.count > 1 else { return }
        mode = .photo
        isSlideshowActive = true
        isSlideshowPaused = false
        slideshowOrder = SlideshowOrder(isShuffled: settings.slideshowShuffles, repeats: settings.slideshowRepeats)
        slideshowOrder.start(sequence.items.map(\.url), at: current?.url)
        wakeLock = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated], reason: "Slide show")
        canvas.zoomToFit()
        restartSlideTimer()
    }

    func stopSlideshow() {
        guard isSlideshowActive else { return }
        isSlideshowActive = false
        slideshowTask?.cancel()
        if let wakeLock { ProcessInfo.processInfo.endActivity(wakeLock) }
        wakeLock = nil
    }

    func pauseSlideshow(_ isPaused: Bool) {
        isSlideshowPaused = isPaused
        restartSlideTimer()
    }

    func restartSlideTimer() {
        slideshowTask?.cancel()
        guard isSlideshowActive, !isSlideshowPaused else { return }
        slideshowTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(settings.slideSeconds))
                // A slow photo gets its full time after it appears.
                await loadTask?.value
                guard !Task.isCancelled else { return }
                guard let next = slideshowOrder.next(in: sequence.items.map(\.url), after: current?.url) else {
                    stopSlideshow()
                    return
                }
                sequence.select(next)
                loadCurrent(fades: true)
            }
        }
    }

    // MARK: Changing files

    func rotate(clockwise: Bool) {
        guard editor == nil, let url = current?.url, shown != nil else { return }
        let turned = ((turns[url] ?? 0) + (clockwise ? 1 : 3)) % 4
        turns[url] = turned == 0 ? nil : turned
    }

    /// Writes the rotation made while viewing into the file.
    func saveRotation() {
        guard let item = current, let quarterTurns = turns[item.url] else { return }
        let url = item.url
        run("Rotation saved") { () throws -> URL? in
            if PhotoSaver.canRotateInPlace(url), try ImageDecoder.header(of: url).frameCount == 1 {
                try PhotoSaver.rotate(url, quarterTurns: quarterTurns)
                return nil
            }
            var state = EditState()
            for _ in 0..<quarterTurns { state.rotate(clockwise: true) }
            guard PhotoSaver.canReplace(url, state: state) else { throw PhotoError.cannotWrite(url.lastPathComponent) }
            return try PhotoSaver.replace(url, state: state, mask: nil)
        } then: { [self] original in
            turns[url] = nil
            refresh(url)
            if let original { addUndo(restoring: [(original, url)]) }
        }
    }

    var canSaveRotation: Bool {
        guard currentTurns != 0, let url = current?.url else { return false }
        return PhotoSaver.canRotateInPlace(url) || PhotoSaver.canReplace(url, state: EditState())
    }

    func toggleFavorite() {
        let urls = targets
        let items = sequence.items.filter { urls.contains($0.url) }
        let isFavorite = !items.allSatisfy(\.isFavorite)
        do {
            for item in items {
                try FavoriteTag.set(isFavorite, on: item.url)
                var changed = item
                changed.isFavorite = isFavorite
                sequence.update(item.url, to: changed)
            }
            loadCurrent()
        } catch {
            show(error)
        }
    }

    func moveToTrash() {
        let urls = targets
        guard editor == nil, !urls.isEmpty else { return }
        var moved: [(trashed: URL, original: URL)] = []
        do {
            for url in urls { moved.append((try FileActions.trash(url), url)) }
        } catch {
            show(error)
        }
        guard !moved.isEmpty else { return }
        removeFromList(moved.map(\.original))
        addUndo(restoring: moved)
        let text = moved.count == 1 ? "“\(moved[0].original.lastPathComponent)” moved to the Trash" : "\(moved.count) photos moved to the Trash"
        showUndoNotice(text)
    }

    func rename(_ item: PhotoItem, to name: String) {
        do {
            let target = try FileActions.rename(item.url, to: name)
            guard target != item.url else { return }
            turns[target] = turns.removeValue(forKey: item.url)
            if selection.remove(item.url) != nil { selection.insert(target) }
            sequence.update(item.url, to: PhotoItem(reading: target) ?? PhotoItem(url: target))
            loadCurrent()
            undoStack.append {
                try FileManager.default.moveItem(at: target, to: item.url)
                return item.url
            }
        } catch {
            show(error)
        }
    }

    func transfer(to destination: URL, moving: Bool) {
        let urls = targets
        run(nil) {
            try urls.map { moving ? try FileActions.move($0, to: destination) : try FileActions.copy($0, to: destination) }
        } then: { [self] results in
            if moving { removeFromList(zip(urls, results).filter { $0 != $1 }.map(\.0)) }
            let count = urls.count == 1 ? "“\(urls[0].lastPathComponent)”" : "\(urls.count) photos"
            notice = Notice(text: "\(count) \(moving ? "moved" : "copied") to \(destination.lastPathComponent)", actionTitle: "Show") {
                NSWorkspace.shared.activateFileViewerSelecting(results)
            }
        }
    }

    func copyText() {
        guard let item = current else { return }
        let loader = loader
        notice = Notice(text: "Reading text…")
        Task {
            do {
                let image = try await loader.fullPhoto(item)
                let text = try await fileQueue.run { try TextReader.text(in: image) }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                notice = Notice(text: "Text copied")
            } catch {
                show(error)
            }
        }
    }

    var canUndoFileChange: Bool { !undoStack.isEmpty }

    func undoFileChange() {
        guard let undo = undoStack.popLast() else { return }
        do {
            let url = try undo()
            notice = nil
            guard let url else { return }
            turns[url] = nil
            if let folder {
                read(folder, selecting: url)
            } else if let item = PhotoItem(reading: url) {
                sequence.replace(with: sequence.items.filter { $0.url != url } + [item], selecting: url)
                loadCurrent()
            }
        } catch {
            show(error)
        }
    }

    func show(_ error: any Error) {
        notice = Notice(text: error.localizedDescription, isProblem: true)
    }

    private func showUndoNotice(_ text: String) {
        notice = Notice(text: text, actionTitle: "Undo") { [weak self] in self?.undoFileChange() }
    }

    private func addUndo(restoring files: [(trashed: URL, original: URL)]) {
        undoStack.append {
            for file in files { try FileActions.restore(file.trashed, to: file.original) }
            return files.first?.original
        }
    }

    private func removeFromList(_ urls: [URL]) {
        sequence.remove(Set(urls))
        selection.subtract(urls)
        if mode == .gallery, selection.isEmpty, let current { selection = [current.url] }
        loadCurrent()
    }

    /// Reads a changed file again.
    private func refresh(_ url: URL) {
        guard let item = PhotoItem(reading: url) else { return }
        sequence.update(url, to: item)
        loadCurrent()
    }

    private func run<Value: Sendable>(_ message: String?, _ work: @escaping @Sendable () throws -> Value, then finish: @escaping @MainActor (Value) -> Void) {
        Task {
            do {
                let value = try await fileQueue.run(work)
                if let message { notice = Notice(text: message) }
                finish(value)
            } catch {
                show(error)
            }
        }
    }

    // MARK: Editing

    func startEditing() {
        guard editor == nil, let item = current, let shown, !shown.isPlaceholder else { return }
        stopSlideshow()
        sharpenTask?.cancel()
        animation.pause()
        mode = .photo
        editor = EditorStore(item: item, pixelSize: shown.pixelSize, startingTurns: currentTurns)
    }

    func stopEditing() {
        editor = nil
        canvas.zoomToFit()
        if !isAnimationPaused { animation.resume() }
    }

    func saveEdits() {
        guard let editor, !editor.isSaving else { return }
        let url = editor.item.url
        Task {
            do {
                let original = try await editor.replaceOriginal()
                turns[url] = nil
                stopEditing()
                refresh(url)
                addUndo(restoring: [(original, url)])
                showUndoNotice("Saved. The original is in the Trash.")
            } catch {
                show(error)
            }
        }
    }

    func saveEditedCopy(to target: URL) {
        guard let editor, !editor.isSaving else { return }
        Task {
            do {
                try await editor.saveCopy(to: target)
                stopEditing()
                turns[editor.item.url] = nil
                notice = Notice(text: "Saved “\(target.lastPathComponent)”", actionTitle: "Show") {
                    NSWorkspace.shared.activateFileViewerSelecting([target])
                }
                if let folder, target.deletingLastPathComponent().standardizedFileURL == folder { read(folder, selecting: target.standardizedFileURL) }
            } catch {
                show(error)
            }
        }
    }
}
