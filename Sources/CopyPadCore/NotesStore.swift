import Foundation
import Observation

/// The notes folder: lists its pages, reads and writes them, renames a file
/// when its title changes and notices changes made by other apps (SPEC 5.1).
@MainActor
@Observable
public final class NotesStore {
    public let folder: URL
    /// All pages, sorted by title, then by file name.
    public private(set) var pages: [PageInfo] = []
    /// Goes up by one after every change on disk, the app's own saves
    /// included. An open editor watches it to re-check its file.
    public private(set) var diskRevision = 0

    @ObservationIgnored private var watcher: FolderWatcher?

    /// `~/Documents/CopyPad` (SPEC 3).
    public static var defaultFolder: URL {
        URL.documentsDirectory.appending(path: "CopyPad", directoryHint: .isDirectory)
    }

    /// Opens the folder, creating it if it does not exist yet.
    public init(folder: URL = NotesStore.defaultFolder, watch: Bool = true) throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        reload()
        if watch {
            watcher = FolderWatcher(folder: folder) { [weak self] in
                self?.reload()
                self?.diskRevision += 1
            }
        }
    }

    /// Re-reads the list of pages from disk.
    public func reload() {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey])) ?? []
        pages = urls
            // Regular files only: a folder named `archive.md` is not a page.
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .map(\.lastPathComponent)
            .filter { !$0.hasPrefix(".") && $0.lowercased().hasSuffix(".md") }
            .map { name in
                let document = (try? read(name)) ?? PageDocument(body: "")
                return PageInfo(fileName: name,
                                title: document.title(fileName: name),
                                icon: document["icon"])
            }
            .sorted {
                let order = $0.title.localizedStandardCompare($1.title)
                return order == .orderedSame
                    ? $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending
                    : order == .orderedAscending
            }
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
        reload()
        return target
    }

    /// Creates an empty `untitled.md` (or `untitled-2.md`, ...) and returns
    /// its file name (SPEC 4.1).
    public func createPage() throws -> String {
        let name = FileNaming.fileName(forTitle: "", taken: existingNames)
        try "".write(to: url(of: name), atomically: true, encoding: .utf8)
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
