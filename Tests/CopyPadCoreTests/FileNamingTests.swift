import Testing
@testable import CopyPadCore

struct FileNamingTests {
    @Test(arguments: [
        ("Docker Compose", "docker-compose"),
        ("  Git: tips & tricks!  ", "git-tips-tricks"),
        ("PHP 8.3", "php-8-3"),
        ("Ελληνικά", "ελληνικά"),
        ("", "untitled"),
        ("!!!", "untitled"),
    ])
    func slug(title: String, expected: String) {
        #expect(FileNaming.slug(title) == expected)
    }

    @Test func addsNumberOnClashIgnoringCase() {
        let taken: Set = ["Docker.md", "docker-2.md"]
        #expect(FileNaming.fileName(forTitle: "Docker", taken: taken) == "docker-3.md")
    }

    @Test func ownCurrentNameCountsAsFree() {
        let taken: Set = ["docker.md", "git.md"]
        #expect(FileNaming.fileName(forTitle: "Docker", taken: taken,
                                    current: "docker.md") == "docker.md")
    }
}
