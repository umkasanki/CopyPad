import Foundation
import Observation

/// The open page while it is being edited: its title and body, autosave
/// about a second after typing stops, and what to do when another app
/// changes the same file (SPEC 4.4).
@MainActor
@Observable
public final class PageEditor {
    /// Current file name; changes when a new title renames the file.
    public private(set) var fileName: String

    /// The `title` front matter value. Empty means "no title set".
    public var title: String {
        didSet { if title != oldValue { contentChanged() } }
    }

    /// The `icon` front matter value: a Simple Icons slug picked by hand.
    /// Empty means "match automatically" (SPEC 4.6).
    public var icon: String {
        didSet { if icon != oldValue { contentChanged() } }
    }

    /// The text shown in the editor (the file without its front matter).
    public var body: String {
        didSet { if body != oldValue { contentChanged() } }
    }

    /// True when the file changed on disk while there were unsaved edits.
    /// Autosave pauses until `useDiskVersion()` or `keepMine()` is called.
    public private(set) var hasExternalChange = false

    /// The last save error, cleared by the next successful save.
    public private(set) var lastError: String?

    /// The folder this page belongs to.
    @ObservationIgnored public let store: NotesStore
    /// Set by `close()`: the page is gone and must never be written again.
    @ObservationIgnored private var isClosed = false
    @ObservationIgnored private let autosaveDelay: Duration
    /// The document as last read or written; keeps unknown front matter lines.
    @ObservationIgnored private var document: PageDocument
    /// File contents as last read or written by this editor.
    @ObservationIgnored private var savedText: String
    @ObservationIgnored private var autosaveTask: Task<Void, Never>?
    /// Set while loading from disk, so that does not count as an edit.
    @ObservationIgnored private var isLoading = false

    public init(store: NotesStore, fileName: String,
                autosaveDelay: Duration = .seconds(1)) throws {
        self.store = store
        self.fileName = fileName
        self.autosaveDelay = autosaveDelay
        let document = try store.read(fileName)
        self.document = document
        self.savedText = document.text
        self.title = document["title"] ?? ""
        self.icon = document["icon"] ?? ""
        self.body = document.body
    }

    /// The title to show: the one typed, else the heading or file name.
    public var displayTitle: String {
        title.isEmpty ? edited.title(fileName: fileName) : title
    }

    /// True when there are edits not yet written to disk.
    public var isDirty: Bool { edited.text != savedText }

    /// Writes pending edits right away. Called on autosave, when switching
    /// page or mode and when the app quits. Does nothing during a conflict.
    /// Returns false when edits are left unsaved (a conflict or a failed
    /// write), so the caller can keep the page open instead of losing them.
    @discardableResult
    public func save() -> Bool {
        autosaveTask?.cancel()
        guard !isClosed, isDirty else { return true }
        guard !hasExternalChange else { return false }
        let newDocument = edited
        do {
            let newName = try store.save(newDocument, as: fileName)
            document = newDocument
            savedText = newDocument.text
            lastError = nil
            if newName != fileName { fileName = newName }
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    /// The page was moved to the Trash: drop pending edits and never write
    /// the file again, so no late save brings it back.
    public func close() {
        autosaveTask?.cancel()
        isClosed = true
    }

    /// Call when files changed on disk. Our own saves are recognised by
    /// their content and ignored; a real outside change is loaded right away
    /// when there are no unsaved edits, otherwise it raises the conflict.
    public func diskDidChange() {
        guard let disk = try? store.read(fileName), disk.text != savedText else { return }
        if isDirty {
            autosaveTask?.cancel()
            hasExternalChange = true
        } else {
            load(disk)
        }
    }

    /// Conflict answer: drop the unsaved edits and show the file on disk.
    public func useDiskVersion() {
        hasExternalChange = false
        if let disk = try? store.read(fileName) { load(disk) }
    }

    /// Conflict answer: keep the edits and write them over the disk version.
    public func keepMine() {
        hasExternalChange = false
        savedText = (try? store.read(fileName).text) ?? savedText
        save()
    }

    /// The document with the current title and body applied. A value that
    /// was not changed keeps its line as written (`title: "Docker"` stays
    /// quoted), so only opening a page never counts as an edit.
    private var edited: PageDocument {
        var result = document
        if title != (document["title"] ?? "") {
            result["title"] = title.isEmpty ? nil : title
        }
        if icon != (document["icon"] ?? "") {
            result["icon"] = icon.isEmpty ? nil : icon
        }
        result.body = body
        return result
    }

    private func load(_ disk: PageDocument) {
        isLoading = true
        document = disk
        savedText = disk.text
        title = disk["title"] ?? ""
        icon = disk["icon"] ?? ""
        body = disk.body
        isLoading = false
    }

    private func contentChanged() {
        guard !isLoading, !hasExternalChange, !isClosed else { return }
        autosaveTask?.cancel()
        autosaveTask = Task { [weak self, autosaveDelay] in
            try? await Task.sleep(for: autosaveDelay)
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }
}
