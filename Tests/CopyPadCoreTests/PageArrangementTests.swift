import Foundation
import Testing
@testable import CopyPadCore

struct PageArrangementTests {
    private func pages(_ names: String...) -> [PageInfo] {
        names.map { PageInfo(fileName: $0, title: $0, icon: nil) }
    }

    private func names(_ pages: [PageInfo]) -> [String] {
        pages.map(\.fileName)
    }

    @Test func newPagesGoToTheBottom() {
        var arrangement = PageArrangement(order: ["git.md", "ddev.md"])
        let added = arrangement.add(["ddev.md", "a-new.md", "git.md", "b-new.md"])
        #expect(added)
        #expect(arrangement.order == ["git.md", "ddev.md", "a-new.md", "b-new.md"])
        let addedAgain = arrangement.add(["git.md"])
        #expect(!addedAgain)
    }

    @Test func pinnedPagesComeFirst() {
        let arrangement = PageArrangement(order: ["a.md", "b.md", "c.md"], pinned: ["c.md"])
        #expect(names(arrangement.arrange(pages("a.md", "b.md", "c.md"))) == ["c.md", "a.md", "b.md"])
    }

    @Test func unknownPagesKeepTheirGivenOrderAtTheEnd() {
        let arrangement = PageArrangement(order: ["b.md"])
        #expect(names(arrangement.arrange(pages("x.md", "b.md", "a.md"))) == ["b.md", "x.md", "a.md"])
    }

    @Test func movingDownToAGap() {
        // Offsets count gaps before the move: 2 is between b and c.
        var arrangement = PageArrangement(order: ["a.md", "b.md", "c.md"])
        arrangement.move("a.md", toOffset: 2, in: ["a.md", "b.md", "c.md"])
        #expect(arrangement.order == ["b.md", "a.md", "c.md"])
    }

    @Test func movingToTheTopAndTheBottom() {
        var arrangement = PageArrangement(order: ["a.md", "b.md", "c.md"])
        arrangement.move("c.md", toOffset: 0, in: ["a.md", "b.md", "c.md"])
        #expect(arrangement.order == ["c.md", "a.md", "b.md"])
        arrangement.move("c.md", toOffset: 3, in: ["c.md", "a.md", "b.md"])
        #expect(arrangement.order == ["a.md", "b.md", "c.md"])
    }

    @Test func droppingAmongPinnedPagesPinsAndTheOtherWayRound() {
        var arrangement = PageArrangement(order: ["p.md", "q.md", "a.md", "b.md"], pinned: ["p.md", "q.md"])
        // b dropped between p and q: pinned.
        arrangement.move("b.md", toOffset: 1, in: ["p.md", "q.md", "a.md", "b.md"])
        #expect(arrangement.isPinned("b.md"))
        #expect(arrangement.order == ["p.md", "b.md", "q.md", "a.md"])
        // p dropped at the very bottom: unpinned.
        arrangement.move("p.md", toOffset: 4, in: ["p.md", "b.md", "q.md", "a.md"])
        #expect(!arrangement.isPinned("p.md"))
        #expect(arrangement.order == ["b.md", "q.md", "a.md", "p.md"])
    }

    @Test func droppingOnTheBorderKeepsThePin() {
        // A pinned page dropped on the line between the pinned and the rest.
        let both = ["p.md", "q.md", "a.md", "b.md"]
        var pinnedMove = PageArrangement(order: both, pinned: ["p.md", "q.md"])
        pinnedMove.move("p.md", toOffset: 2, in: both)
        #expect(pinnedMove.isPinned("p.md"))
        #expect(pinnedMove.order == ["q.md", "p.md", "a.md", "b.md"])

        // An unpinned page dropped on that line. Offset 1 is between p and a.
        let visible = ["p.md", "a.md", "b.md"]

        var unpinnedMove = PageArrangement(order: visible, pinned: ["p.md"])
        unpinnedMove.move("b.md", toOffset: 1, in: visible)
        #expect(!unpinnedMove.isPinned("b.md"))
        #expect(unpinnedMove.order == ["p.md", "b.md", "a.md"])
    }

    @Test func pagesNotOnScreenKeepTheirPlaceInTheList() {
        // gone.md's file is missing for a moment; it must not be lost.
        var arrangement = PageArrangement(order: ["a.md", "gone.md", "b.md"])
        arrangement.move("b.md", toOffset: 0, in: ["a.md", "b.md"])
        #expect(arrangement.order == ["b.md", "a.md", "gone.md"])
    }

    @Test func movingToItsOwnPlaceOrOutOfRangeChangesNothing() {
        var arrangement = PageArrangement(order: ["a.md", "b.md"])
        arrangement.move("a.md", toOffset: 1, in: ["a.md", "b.md"])
        arrangement.move("a.md", toOffset: 9, in: ["a.md", "b.md"])
        arrangement.move("zzz.md", toOffset: 0, in: ["a.md", "b.md"])
        #expect(arrangement.order == ["a.md", "b.md"])
    }

    @Test func renameKeepsThePlaceAndThePin() {
        var arrangement = PageArrangement(order: ["a.md", "untitled.md", "b.md"], pinned: ["untitled.md"])
        arrangement.rename("untitled.md", to: "docker.md")
        #expect(arrangement.order == ["a.md", "docker.md", "b.md"])
        #expect(arrangement.isPinned("docker.md"))
        #expect(!arrangement.isPinned("untitled.md"))
    }

    @Test func renameDropsAStaleEntryOfTheNewName() {
        var arrangement = PageArrangement(order: ["a.md", "b.md", "docker.md"])
        arrangement.rename("a.md", to: "docker.md")
        #expect(arrangement.order == ["docker.md", "b.md"])
    }

    @Test func renameDoesNotInheritAStalePin() {
        // notes.md was pinned, then deleted in Finder; a new page takes the name.
        var arrangement = PageArrangement(order: ["notes.md", "b.md", "untitled.md"], pinned: ["notes.md"])
        arrangement.rename("untitled.md", to: "notes.md")
        #expect(!arrangement.isPinned("notes.md"))
        #expect(arrangement.order == ["b.md", "notes.md"])
    }

    @Test func removeForgetsThePage() {
        var arrangement = PageArrangement(order: ["a.md", "b.md"], pinned: ["a.md"])
        arrangement.remove("a.md")
        #expect(arrangement.order == ["b.md"])
        #expect(arrangement.pinned.isEmpty)
    }

    @Test func survivesAJSONRoundTrip() throws {
        let arrangement = PageArrangement(order: ["a.md", "b.md"], pinned: ["b.md"])
        let data = try JSONEncoder().encode(arrangement)
        #expect(try JSONDecoder().decode(PageArrangement.self, from: data) == arrangement)
    }
}

/// The store's side: order kept across reloads, renames and launches.
@MainActor
struct NotesStoreArrangementTests {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "CopyPadTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    private func write(_ text: String, _ name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try text.write(to: folder.appending(path: name), atomically: true, encoding: .utf8)
    }

    /// Storage that keeps the arrangement in a box shared by two stores,
    /// standing in for two launches of the app.
    private final class Box: @unchecked Sendable {
        var value: PageArrangement?
    }

    private func storage(_ box: Box) -> PageArrangementStorage {
        PageArrangementStorage(load: { box.value }, save: { box.value = $0 })
    }

    @Test func firstLaunchIsAlphabeticalAndNewPagesGoToTheBottom() throws {
        try write("", "git.md")
        try write("", "craft.md")
        let store = try NotesStore(folder: folder, watch: false)
        #expect(store.pages.map(\.fileName) == ["craft.md", "git.md"])
        let created = try store.createPage()
        #expect(store.pages.map(\.fileName) == ["craft.md", "git.md", created])
    }

    @Test func orderAndPinsSurviveARelaunch() throws {
        try write("", "a.md")
        try write("", "b.md")
        try write("", "c.md")
        let box = Box()
        let store = try NotesStore(folder: folder, watch: false, arrangementStorage: storage(box))
        store.move("c.md", toOffset: 0)
        store.setPinned("b.md", true)
        #expect(store.pages.map(\.fileName) == ["b.md", "c.md", "a.md"])

        let again = try NotesStore(folder: folder, watch: false, arrangementStorage: storage(box))
        #expect(again.pages.map(\.fileName) == ["b.md", "c.md", "a.md"])
        #expect(again.isPinned("b.md"))
    }

    @Test func aNewTitleKeepsThePlace() throws {
        try write("", "a.md")
        try write("", "b.md")
        let store = try NotesStore(folder: folder, watch: false)
        let created = try store.createPage()
        store.move(created, toOffset: 0)
        store.setPinned(created, true)
        var document = try store.read(created)
        document["title"] = "Zebra"
        let saved = try store.save(document, as: created)
        #expect(saved == "zebra.md")
        #expect(store.pages.map(\.fileName) == ["zebra.md", "a.md", "b.md"])
        #expect(store.isPinned("zebra.md"))
    }

    @Test func trashForgetsThePin() throws {
        try write("", "a.md")
        let store = try NotesStore(folder: folder, watch: false)
        store.setPinned("a.md", true)
        try store.trash("a.md") { try FileManager.default.removeItem(at: $0) }
        #expect(!store.isPinned("a.md"))
        #expect(store.arrangement.order.isEmpty)
    }
}
