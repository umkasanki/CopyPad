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
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        pages = names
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
    @discardableResult
    public func save(_ document: PageDocument, as fileName: String) throws -> String {
        var target = fileName
        if let title = document["title"] {
            target = FileNaming.fileName(forTitle: title, taken: existingNames,
                                         current: fileName)
            if target != fileName { try rename(fileName, to: target) }
        }
        try document.text.write(to: url(of: target), atomically: true, encoding: .utf8)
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

    private var existingNames: Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
    }

    private func url(of fileName: String) -> URL {
        folder.appending(path: fileName, directoryHint: .notDirectory)
    }

    /// Renames a file. A change of letter case only ("Docker.md" →
    /// "docker.md") goes through a temporary name, because the default macOS
    /// file system treats both names as the same file.
    private func rename(_ old: String, to new: String) throws {
        let manager = FileManager.default
        if old.lowercased() == new.lowercased() {
            let temporary = ".rename-\(UUID().uuidString).md"
            try manager.moveItem(at: url(of: old), to: url(of: temporary))
            try manager.moveItem(at: url(of: temporary), to: url(of: new))
        } else {
            try manager.moveItem(at: url(of: old), to: url(of: new))
        }
    }
}
