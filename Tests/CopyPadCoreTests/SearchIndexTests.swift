import Testing
@testable import CopyPadCore

struct SearchIndexTests {
    private let index = SearchIndex(pages: [
        (PageInfo(fileName: "docker.md", title: "Docker", icon: nil), """
        ## Logs

        ```bash
        docker compose logs -f   # follow
        docker ps
        ```
        """),
        (PageInfo(fileName: "git.md", title: "Git", icon: nil), """
        Undo with `git restore .` when needed.

        ```
        # comment rows are not results
        git status
        git log --oneline   # short history
        ```
        """),
        (PageInfo(fileName: "notes.md", title: "Café notes", icon: nil), """
        ```
        brew upgrade
        ```
        """),
    ])

    private func texts(_ query: String) -> [String: [String]] {
        Dictionary(uniqueKeysWithValues: index.search(query).map {
            ($0.page.fileName, $0.commands.map(\.text))
        })
    }

    @Test func everyWordMustMatchIgnoringCase() {
        #expect(texts("DOCKER Compose") == ["docker.md": ["docker compose logs -f"]])
        #expect(texts("docker  ps") == ["docker.md": ["docker ps"]])
        #expect(texts("docker nothing") == [:])
    }

    @Test func commentHeadingAndTitleCount() {
        #expect(texts("history") == ["git.md": ["git log --oneline"]])
        // "logs" is the heading above both Docker commands.
        #expect(texts("logs") == ["docker.md": ["docker compose logs -f", "docker ps"]])
        // The page title lists the whole page, inline code included.
        #expect(texts("git") == ["git.md": ["git restore .", "git status", "git log --oneline"]])
    }

    @Test func commentRowsAreNotResults() {
        #expect(texts("results") == [:])
    }

    @Test func accentsAreIgnored() {
        #expect(texts("cafe") == ["notes.md": ["brew upgrade"]])
    }

    @Test func emptyQueryFindsNothing() {
        #expect(index.search("").isEmpty)
        #expect(index.search("   ").isEmpty)
    }

    @Test func pagesKeepTheirOrder() {
        #expect(index.search("l").map(\.page.fileName) == ["docker.md", "git.md"])
    }

    @Test func resultsKeepTheComment() {
        #expect(index.search("follow").first?.commands.first?.comment == "# follow")
    }
}
