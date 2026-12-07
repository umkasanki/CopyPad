import Foundation
import Testing
@testable import CopyPadCore

@MainActor
struct PageEditorTests {
    let folder: URL
    let store: NotesStore

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "CopyPadTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        store = try NotesStore(folder: folder, watch: false)
    }

    private func write(_ text: String, _ name: String) throws {
        try text.write(to: folder.appending(path: name), atomically: true, encoding: .utf8)
    }

    private func contents(_ name: String) throws -> String {
        try String(contentsOf: folder.appending(path: name), encoding: .utf8)
    }

    private func editor(_ name: String) throws -> PageEditor {
        try PageEditor(store: store, fileName: name, autosaveDelay: .milliseconds(50))
    }

    @Test func autosavesShortlyAfterTyping() async throws {
        try write("old\n", "notes.md")
        let editor = try editor("notes.md")
        editor.body = "new\n"
        #expect(try contents("notes.md") == "old\n") // not while typing
        try await Task.sleep(for: .milliseconds(300))
        #expect(try contents("notes.md") == "new\n")
        #expect(!editor.isDirty)
    }

    @Test func saveReportsEditsLeftUnsavedDuringAConflict() throws {
        try write("old\n", "notes.md")
        let editor = try editor("notes.md")
        #expect(editor.save()) // nothing to save
        editor.body = "mine\n"
        try write("theirs\n", "notes.md")
        editor.diskDidChange()
        #expect(editor.hasExternalChange)
        #expect(!editor.save())
        #expect(try contents("notes.md") == "theirs\n")
    }

    @Test func pickedIconIsWrittenAndResetRemovesIt() throws {
        try write("---\ntitle: Git\n---\n\ngit status\n", "git.md")
        let editor = try editor("git.md")
        #expect(editor.icon == "")
        editor.icon = "github"
        editor.save()
        #expect(try contents("git.md") == "---\ntitle: Git\nicon: github\n---\n\ngit status\n")
        editor.icon = ""
        editor.save()
        #expect(try contents("git.md") == "---\ntitle: Git\n---\n\ngit status\n")
    }

    @Test func newTitleRenamesFileAndReportsIt() throws {
        let editor = try editor(try store.createPage())
        editor.title = "Docker"
        editor.body = "docker ps\n"
        editor.save()
        #expect(editor.fileName == "docker.md")
        #expect(try contents("docker.md") == "---\ntitle: Docker\n---\n\ndocker ps\n")
    }

    @Test func openingAPageWithOddlyWrittenFrontMatterIsNotAnEdit() throws {
        // Quoted, unspaced and empty values read back differently from how
        // the app would write them; untouched, they must stay as they are.
        let pages = [
            "a.md": "---\ntitle: \"Docker\"\nicon: \"docker\"\n---\n\ndocker ps\n",
            "b.md": "---\ntitle: 'Git'\n---\n\ngit status\n",
            "c.md": "---\ntitle:Foo\n---\n\nfoo\n",
            "d.md": "---\ntitle:\nauthor: me\n---\n\nbar\n",
        ]
        for (name, text) in pages {
            try write(text, name)
            let editor = try editor(name)
            #expect(!editor.isDirty, "\(name) counts as edited")
            #expect(editor.save())
            #expect(editor.fileName == name)
            #expect(try contents(name) == text)
        }
    }

    @Test func changingOnlyTheBodyKeepsAQuotedTitleLine() throws {
        try write("---\ntitle: \"Docker\"\n---\n\nold\n", "docker.md")
        let editor = try editor("docker.md")
        editor.body = "new\n"
        editor.save()
        #expect(try contents("docker.md") == "---\ntitle: \"Docker\"\n---\n\nnew\n")
    }

    @Test func aClosedPageIsNeverWrittenAgain() async throws {
        try write("old\n", "gone.md")
        let editor = try editor("gone.md")
        editor.body = "typed just before Move to Trash\n"
        try FileManager.default.removeItem(at: folder.appending(path: "gone.md"))
        editor.close()
        try await Task.sleep(for: .milliseconds(300)) // past the autosave delay
        #expect(editor.save())
        editor.body = "more\n"
        try await Task.sleep(for: .milliseconds(300))
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "gone.md").path))
    }

    @Test func displayTitleFallsBackToHeadingThenFileName() throws {
        try write("# Git basics\n", "git.md")
        let editor = try editor("git.md")
        #expect(editor.title.isEmpty)
        #expect(editor.displayTitle == "Git basics")
        editor.body = "no heading\n"
        #expect(editor.displayTitle == "git.md")
    }

    @Test func clearingTitleRemovesItButKeepsFileName() throws {
        try write("---\ntitle: Docker\n---\n\nbody\n", "docker.md")
        let editor = try editor("docker.md")
        editor.title = ""
        editor.save()
        #expect(editor.fileName == "docker.md")
        #expect(try contents("docker.md") == "body\n")
    }

    @Test func ownSaveIsNotAnExternalChange() throws {
        try write("a\n", "notes.md")
        let editor = try editor("notes.md")
        editor.body = "b\n"
        editor.save()
        editor.diskDidChange()
        #expect(!editor.hasExternalChange)
        #expect(editor.body == "b\n")
    }

    @Test func outsideChangeLoadsWhenThereAreNoEdits() throws {
        try write("a\n", "notes.md")
        let editor = try editor("notes.md")
        try write("changed elsewhere\n", "notes.md")
        editor.diskDidChange()
        #expect(!editor.hasExternalChange)
        #expect(editor.body == "changed elsewhere\n")
        #expect(!editor.isDirty)
    }

    @Test func outsideChangeWithEditsRaisesConflictAndPausesAutosave() async throws {
        try write("a\n", "notes.md")
        let editor = try editor("notes.md")
        editor.body = "mine\n"
        try write("theirs\n", "notes.md")
        editor.diskDidChange()
        #expect(editor.hasExternalChange)
        try await Task.sleep(for: .milliseconds(300))
        #expect(try contents("notes.md") == "theirs\n") // nothing overwritten
    }

    @Test func keepMineWritesEditsOverDisk() throws {
        try write("a\n", "notes.md")
        let editor = try editor("notes.md")
        editor.body = "mine\n"
        try write("theirs\n", "notes.md")
        editor.diskDidChange()
        editor.keepMine()
        #expect(!editor.hasExternalChange)
        #expect(try contents("notes.md") == "mine\n")
    }

    @Test func useDiskVersionDropsEdits() throws {
        try write("a\n", "notes.md")
        let editor = try editor("notes.md")
        editor.body = "mine\n"
        try write("theirs\n", "notes.md")
        editor.diskDidChange()
        editor.useDiskVersion()
        #expect(!editor.hasExternalChange)
        #expect(editor.body == "theirs\n")
        #expect(try contents("notes.md") == "theirs\n")
    }
}
