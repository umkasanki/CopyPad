import Foundation
import Observation

/// The notes folder: lists its pages, reads and writes them, renames a file
/// when its title changes and notices changes made by other apps (SPEC 5.1).
@MainActor
@Observable
public final class NotesStore {
    public let folder: URL
    /// All pages in sidebar order (SPEC 4.1): pinned first, then the
    /// others as arranged by hand. Pages it sees for the first time go to
    /// the bottom, by title.
    public private(set) var pages: [PageInfo] = []
    /// Order and pins of the pages, kept by `arrangementStorage`.
    public private(set) var arrangement: PageArrangement
    /// Goes up by one after every change on disk, the app's own saves
    /// included. An open editor watches it to re-check its file.
    public private(set) var diskRevision = 0

    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private let arrangementStorage: PageArrangementStorage
    /// What the last reload read, per file name.
    @ObservationIgnored private var cache: [String: CachedPage] = [:]

    /// `~/Documents/CopyPad` (SPEC 3).
    public static var defaultFolder: URL {
        URL.documentsDirectory.appending(path: "CopyPad", directoryHint: .isDirectory)
    }

    /// Opens the folder, creating it if it does not exist yet. Without a
    /// stored arrangement the pages start in alphabetical order.
    public init(folder: URL = NotesStore.defaultFolder, watch: Bool = true,
                arrangementStorage: PageArrangementStorage = .none) throws {
        self.folder = folder
        self.arrangementStorage = arrangementStorage
        arrangement = arrangementStorage.load() ?? PageArrangement()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        reload()
        if watch {
            watcher = FolderWatcher(folder: folder) { [weak self] in
                self?.reload()
                self?.diskRevision += 1
            }
        }
    }

    /// Re-reads the list of pages from disk. Only files whose size or
    /// modification date changed since the last look are read again.
    public func reload() {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        var fresh: [String: CachedPage] = [:]
        for url in urls {
            let name = url.lastPathComponent
            guard !name.hasPrefix("."), name.lowercased().hasSuffix(".md"),
                  let values = try? url.resourceValues(forKeys: keys),
                  // Regular files only: a folder named `archive.md` is not a page.
                  values.isRegularFile == true else { continue }
            let stamp = CachedPage.Stamp(modified: values.contentModificationDate,
                                         size: values.fileSize)
            if let cached = cache[name], cached.stamp == stamp {
                fresh[name] = cached
                continue
            }
            let document = try? read(name)
            fresh[name] = CachedPage(
                // A failed read (for example an iCloud file not downloaded
                // yet) is not trusted: no stamp, so the next reload tries again.
                stamp: document == nil ? nil : stamp,
                info: PageInfo(fileName: name, title: document?.title(fileName: name) ?? name,
                               icon: document?["icon"]),
                body: document?.body ?? "")
        }
        cache = fresh
        let found = fresh.values.map(\.info)
            .sorted {
                let order = $0.title.localizedStandardCompare($1.title)
                return order == .orderedSame
                    ? $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending
                    : order == .orderedAscending
            }
        // New pages join at the bottom; alphabetical among themselves.
        if arrangement.add(found.map(\.fileName)) {
            arrangementStorage.save(arrangement)
        }
        setPages(arrangement.arrange(found))
    }

    /// Every page with its body (the text without front matter), in sidebar
    /// order, from what the last reload read. For the search index.
    public var pageBodies: [(page: PageInfo, body: String)] {
        pages.compactMap { page in cache[page.fileName].map { (page, $0.body) } }
    }

    /// Assigns only a real change: every assignment would redraw the
    /// sidebar and everything else that reads `pages`.
    private func setPages(_ new: [PageInfo]) {
        if new != pages { pages = new }
    }

    public func isPinned(_ fileName: String) -> Bool {
        arrangement.isPinned(fileName)
    }

    /// Pins a page to the top of the list, or unpins it.
    public func setPinned(_ fileName: String, _ isPinned: Bool) {
        arrangement.setPinned(fileName, isPinned)
        arrangementChanged()
    }

    /// Drag and drop in the sidebar: moves the page to `offset`, a gap
    /// between pages counted before the move (see `PageArrangement.move`).
    public func move(_ fileName: String, toOffset offset: Int) {
        arrangement.move(fileName, toOffset: offset, in: pages.map(\.fileName))
        arrangementChanged()
    }

    private func arrangementChanged() {
        arrangementStorage.save(arrangement)
        setPages(arrangement.arrange(pages))
    }

    public func read(_ fileName: String) throws -> PageDocument {
        PageDocument(text: try String(contentsOf: url(of: fileName), encoding: .utf8))
    }

    /// Saves a page. When the document has a `title`, the file is first
    /// renamed to match it (SPEC 3.0). Returns the file name it was saved as.
    /// If the write fails, the rename is undone, so the caller's file name
    /// stays valid. A file deleted by another app is written anew.
    @discardableResult
    public func save(_ document: PageDocument, as fileName: String) throws -> String {
        var target = fileName
        var renamed = false
        if let title = document["title"] {
            target = FileNaming.fileName(forTitle: title, taken: existingNames,
                                         current: fileName)
            if target != fileName {
                renamed = try rename(fileName, to: target)
            }
        }
        do {
            try document.text.write(to: url(of: target), atomically: true, encoding: .utf8)
        } catch {
            if renamed { _ = try? rename(target, to: fileName) }
            throw error
        }
        if renamed {
            // A new title keeps the page's place and pin.
            arrangement.rename(fileName, to: target)
            arrangementStorage.save(arrangement)
        }
        reload()
        return target
    }

    /// Creates an empty `untitled.md` (or `untitled-2.md`, ...) and returns
    /// its file name (SPEC 4.1).
    public func createPage() throws -> String {
        let name = FileNaming.fileName(forTitle: "", taken: existingNames)
        try "".write(to: url(of: name), atomically: true, encoding: .utf8)
        // A page of the same name deleted outside the app may still have a
        // place and a pin; the new page starts fresh, at the bottom.
        arrangement.remove(name)
        arrangementStorage.save(arrangement)
        reload()
        return name
    }

    /// Moves a page to the Trash (SPEC 4.1), so it can be put back from
    /// Finder. `remove` does the move; tests pass their own so they do not
    /// fill the real Trash.
    public func trash(_ fileName: String,
                      remove: (URL) throws -> Void = { url in
                          try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                      }) throws {
        defer { reload() }
        try remove(url(of: fileName))
        arrangement.remove(fileName)
        arrangementStorage.save(arrangement)
    }

    private var existingNames: Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
    }

    private func url(of fileName: String) -> URL {
        folder.appending(path: fileName, directoryHint: .notDirectory)
    }

    /// Renames a file; returns false when there was no file to rename (it
    /// was deleted meanwhile). A change of letter case only ("Docker.md" →
    /// "docker.md") goes through a temporary name, because the default macOS
    /// file system treats both names as the same file.
    @discardableResult
    private func rename(_ old: String, to new: String) throws -> Bool {
        let manager = FileManager.default
        guard manager.fileExists(atPath: url(of: old).path) else { return false }
        if old.lowercased() == new.lowercased() {
            let temporary = ".rename-\(UUID().uuidString).md"
            try manager.moveItem(at: url(of: old), to: url(of: temporary))
            try manager.moveItem(at: url(of: temporary), to: url(of: new))
        } else {
            try manager.moveItem(at: url(of: old), to: url(of: new))
        }
        return true
    }
}

/// One page as read by `NotesStore.reload`, with the file's size and date
/// to tell whether it must be read again.
private struct CachedPage {
    struct Stamp: Equatable {
        let modified: Date?
        let size: Int?
    }

    /// Nil when the read failed: never matches, so the file is read again.
    let stamp: Stamp?
    let info: PageInfo
    let body: String
}
