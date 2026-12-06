import Foundation
import Testing
@testable import CopyPadCore

struct IconLibraryTests {
    private let library = try! IconLibrary(data: Data("""
    {"version":"1.0","icons":[
      ["craftcms","Craft CMS","E5422B","M0 0h24v24H0z",[]],
      ["docker","Docker","2496ED","M0 0h1",["Moby"]],
      ["dotnet",".NET","512BD4","M0 0h1",[]],
      ["git","Git","F05032","M0 0h1",[]],
      ["github","GitHub","181717","M0 0h1",[]],
      ["gitlab","GitLab","FC6D26","M0 0h1",[]],
      ["bad"],
      ["nodedotjs","Node.js","5FA04E","M0 0h1",[]]
    ]}
    """.utf8))

    @Test func readsDataAndSkipsBadRows() {
        #expect(library.version == "1.0")
        #expect(library.icons.count == 7)
        #expect(library.icon(slug: "docker")?.aliases == ["Moby"])
        #expect(library.icon(slug: "bad") == nil)
    }

    @Test func rejectsWrongShape() {
        #expect(throws: (any Error).self) { try IconLibrary(data: Data("[]".utf8)) }
    }

    @Test(arguments: [
        ("Craft CMS", "craftcms"),
        ("Node.js", "nodedotjs"),
        (".NET", "dotnet"),
        ("C++", "cplusplus"),
        ("AT&T", "atandt"),
        ("Café Ørsted", "cafeorsted"),
        ("Straße", "strasse"),
        ("craft-cms", "craftcms"),
    ])
    func slug(title: String, expected: String) {
        #expect(IconLibrary.slug(title) == expected)
    }

    @Test func matchesTitleThenFileName() {
        #expect(library.match(title: "Craft CMS", fileName: "notes.md")?.slug == "craftcms")
        #expect(library.match(title: "My commands", fileName: "git.md")?.slug == "git")
        #expect(library.match(title: "Untitled", fileName: "craft-cms.md")?.slug == "craftcms")
        #expect(library.match(title: "Misc", fileName: "misc.md") == nil)
    }

    @Test func pickedIconWinsOverMatch() {
        let picked = PageInfo(fileName: "git.md", title: "Git", icon: "github")
        #expect(library.icon(for: picked)?.slug == "github")
        // An unknown picked slug falls back to the automatic match.
        let unknown = PageInfo(fileName: "git.md", title: "Git", icon: "nope")
        #expect(library.icon(for: unknown)?.slug == "git")
    }

    @Test func searchRanksExactThenPrefixThenContains() {
        #expect(library.search("git").map(\.slug) == ["git", "github", "gitlab"])
        #expect(library.search("hub").map(\.slug) == ["github"])
        #expect(library.search("moby").map(\.slug) == ["docker"])
        #expect(library.search("node.js").first?.slug == "nodedotjs")
        #expect(library.search("  ").count == 7)
    }

    @Test func lightColoursGetDarkLogo() {
        #expect(SimpleIcon(slug: "a", title: "A", hex: "ECD53F", path: "").isLight)
        #expect(!SimpleIcon(slug: "b", title: "B", hex: "2496ED", path: "").isLight)
        #expect(!SimpleIcon(slug: "c", title: "C", hex: "181717", path: "").isLight)
    }

    @Test func everyBundledPathParses() throws {
        // The real data file, when the test runs inside the repository.
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CopyPad/Resources/simple-icons.json")
        guard let data = try? Data(contentsOf: url) else { return }
        let bundled = try IconLibrary(data: data)
        #expect(bundled.icons.count > 3000)
        for icon in bundled.icons {
            let result = SVGPath.read(icon.path)
            #expect(result.complete, "\(icon.slug)")
            if case .move = result.elements.first {} else { Issue.record("\(icon.slug) does not start with a move") }
        }
    }
}
