import Foundation
import Testing
@testable import CopyPadCore

/// Each test gets its own empty temporary folder.
@MainActor
struct NotesStoreTests {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "CopyPadTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    private func write(_ text: String, _ name: String) throws {
        try text.write(to: folder.appending(path: name), atomically: true, encoding: .utf8)
    }

    private func contents(_ name: String) throws -> String {
        try String(contentsOf: folder.appending(path: name), encoding: .utf8)
    }

    @Test func reloadPicksUpAnOutsideEditOfTheSameSize() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try write("---\ntitle: Aaa\n---\n", "page.md")
        let store = try NotesStore(folder: folder, watch: false)
        #expect(store.pages.map(\.title) == ["Aaa"])
        try write("---\ntitle: Bbb\n---\n", "page.md")
        // Same size: only the date tells the cache the file changed.
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(5)],
                                              ofItemAtPath: folder.appending(path: "page.md").path)
        store.reload()
        #expect(store.pages.map(\.title) == ["Bbb"])
        #expect(store.pageBodies.map(\.page.fileName) == ["page.md"])
    }

    @Test func watcherIgnoresChangesThatAreNotPages() async throws {
        try FileManager.default.createDirectory(at: folder.appending(path: ".git"),
                                                withIntermediateDirectories: true)
        let store = try NotesStore(folder: folder)
        try await Task.sleep(for: .milliseconds(300))
        let start = store.diskRevision
        try write("ref", ".git/index")
        try write("x", "notes.txt")
        try await Task.sleep(for: .milliseconds(800))
        #expect(store.diskRevision == start)
        try write("git status\n", "git.md")
        try await Task.sleep(for: .milliseconds(800))
        #expect(store.diskRevision > start)
        #expect(store.pages.map(\.fileName) == ["git.md"])
    }

    @Test func watcherWorksForAFolderUnderPrivateTmp() async throws {
        // FSEvents reports /private/tmp/...; the folder is given as /tmp/...
        let tmp = URL(fileURLWithPath: "/tmp/CopyPadTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let store = try NotesStore(folder: tmp)
        try await Task.sleep(for: .milliseconds(300))
        let start = store.diskRevision
        try "ls\n".write(to: tmp.appending(path: "shell.md"), atomically: true, encoding: .utf8)
        try await Task.sleep(for: .milliseconds(800))
        #expect(store.diskRevision > start)
    }

    @Test func samePathIgnoresPrivateCaseAndTrailingSlash() {
        #expect(FolderWatcher.samePath("/private/tmp/Notes/", "/tmp/notes"))
        #expect(FolderWatcher.samePath("/private/var/folders/x", "/var/folders/x"))
        #expect(!FolderWatcher.samePath("/tmp/notes/sub", "/tmp/notes"))
    }

    @Test func aFailedReadIsTriedAgain() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try write("---\ntitle: Locked\n---\n", "page.md")
        let path = folder.appending(path: "page.md").path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: path)
        let store = try NotesStore(folder: folder, watch: false)
        #expect(store.pages.map(\.title) == ["page.md"]) // unreadable: file name
        // Readable again; date and size are the same as before.
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: path)
        store.reload()
        #expect(store.pages.map(\.title) == ["Locked"])
    }

    @Test func newPageDoesNotTakeAStalePlaceOrPin() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try write("", "a.md")
        let store = try NotesStore(folder: folder, watch: false)
        let first = try store.createPage()
        store.setPinned(first, true)
        store.move(first, toOffset: 0)
        // Deleted in Finder: its name keeps the place and the pin.
        try FileManager.default.removeItem(at: folder.appending(path: first))
        store.reload()
        let again = try store.createPage()
        #expect(again == first)
        #expect(!store.isPinned(again))
        #expect(store.pages.map(\.fileName) == ["a.md", again])
    }

    @Test func trashRemovesThePageFromTheList() throws {
        let store = try NotesStore(folder: folder, watch: false)
        try write("docker ps\n", "docker.md")
        try write("git status\n", "git.md")
        store.reload()
        var removed: [String] = []
        try store.trash("docker.md") { url in
            removed.append(url.lastPathComponent)
            try FileManager.default.removeItem(at: url)
        }
        #expect(removed == ["docker.md"])
        #expect(store.pages.map(\.fileName) == ["git.md"])
    }

    @Test func failedTrashKeepsThePage() throws {
        let store = try NotesStore(folder: folder, watch: false)
        try write("docker ps\n", "docker.md")
        store.reload()
        #expect(throws: CocoaError.self) {
            try store.trash("docker.md") { _ in throw CocoaError(.fileWriteNoPermission) }
        }
        #expect(store.pages.map(\.fileName) == ["docker.md"])
    }

    @Test func createsMissingFolder() throws {
        _ = try NotesStore(folder: folder, watch: false)
        #expect(FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func listsOnlyMarkdownFilesSortedByTitle() throws {
        let store = try NotesStore(folder: folder, watch: false)
        try write("---\ntitle: Zsh\n---\n", "a.md")
        try write("# Docker\n", "z.md")
        try write("plain", "git.md")
        try write("ignored", "notes.txt")
        try write("ignored", ".hidden.md")
        store.reload()
        #expect(store.pages.map(\.title) == ["Docker", "git.md", "Zsh"])
        #expect(store.pages.map(\.fileName) == ["z.md", "git.md", "a.md"])
    }

    @Test func foldersNamedLikePagesAreNotListed() throws {
        let store = try NotesStore(folder: folder, watch: false)
        try FileManager.default.createDirectory(at: folder.appending(path: "archive.md"),
                                                withIntermediateDirectories: true)
        try write("# Git\n", "git.md")
        store.reload()
        #expect(store.pages.map(\.fileName) == ["git.md"])
    }

    @Test func savingAFileDeletedMeanwhileWritesItAnew() throws {
        let store = try NotesStore(folder: folder, watch: false)
        try write("---\ntitle: Docker\n---\nold\n", "docker.md")
        try FileManager.default.removeItem(at: folder.appending(path: "docker.md"))
        let saved = try store.save(PageDocument(text: "---\ntitle: Docker Compose\n---\nnew\n"),
                                   as: "docker.md")
        #expect(saved == "docker-compose.md")
        #expect(try contents("docker-compose.md") == "---\ntitle: Docker Compose\n---\nnew\n")
    }

    @Test func savingWithTitleRenamesFile() throws {
        let store = try NotesStore(folder: folder, watch: false)
        let name = try store.createPage()
        #expect(name == "untitled.md")

        var document = try store.read(name)
        document["title"] = "Docker Compose"
        document.body = "docker compose up\n"
        let saved = try store.save(document, as: name)

        #expect(saved == "docker-compose.md")
        #expect(store.pages.map(\.fileName) == ["docker-compose.md"])
        #expect(try contents(saved) == "---\ntitle: Docker Compose\n---\n\ndocker compose up\n")
    }

    @Test func titleClashGetsNumber() throws {
        let store = try NotesStore(folder: folder, watch: false)
        try write("x", "docker.md")
        let name = try store.createPage()
        var document = try store.read(name)
        document["title"] = "Docker"
        #expect(try store.save(document, as: name) == "docker-2.md")
    }

    @Test func savingWithoutTitleKeepsFileName() throws {
        let store = try NotesStore(folder: folder, watch: false)
        try write("# Git\n", "My Git Notes.md")
        var document = try store.read("My Git Notes.md")
        document.body += "git status\n"
        #expect(try store.save(document, as: "My Git Notes.md") == "My Git Notes.md")
    }

    @Test func caseOnlyRenameWorks() throws {
        let store = try NotesStore(folder: folder, watch: false)
        try write("x", "Docker.md")
        var document = try store.read("Docker.md")
        document["title"] = "Docker"
        #expect(try store.save(document, as: "Docker.md") == "docker.md")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(names == ["docker.md"])
    }

    @Test func noticesFilesAddedByOtherApps() async throws {
        let store = try NotesStore(folder: folder)
        let revision = store.diskRevision
        try write("# From another editor\n", "other.md")
        for _ in 0..<40 where store.pages.isEmpty {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(store.pages.map(\.title) == ["From another editor"])
        #expect(store.diskRevision > revision)
    }
}
