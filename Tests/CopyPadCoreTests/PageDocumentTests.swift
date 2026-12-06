import Testing
@testable import CopyPadCore

struct PageDocumentTests {
    @Test func fileWithoutFrontMatterIsAllBody() {
        let doc = PageDocument(text: "# Git\n\n```\ngit status\n```\n")
        #expect(doc.frontMatter == nil)
        #expect(doc.body == "# Git\n\n```\ngit status\n```\n")
    }

    @Test func splitsFrontMatterAndBody() {
        let doc = PageDocument(text: "---\ntitle: Docker\nicon: docker\n---\n\n## Start\n")
        #expect(doc["title"] == "Docker")
        #expect(doc["icon"] == "docker")
        #expect(doc.body == "## Start\n")
    }

    @Test func unclosedBlockIsBody() {
        let text = "---\ntitle: Docker\n\nno closing marker\n"
        #expect(PageDocument(text: text).frontMatter == nil)
    }

    @Test func horizontalRuleLaterInFileIsNotFrontMatter() {
        let text = "intro\n---\nmore\n"
        #expect(PageDocument(text: text).frontMatter == nil)
    }

    @Test(arguments: [
        "---\ntitle: Docker\ntags: [cli, dev]\n---\nbody\n",
        "# Plain page\n",
        "",
        "---\r\ntitle: Windows line endings\r\n---\r\nbody\r\n",
    ])
    func unchangedDocumentRoundTripsExactly(text: String) {
        let doc = PageDocument(text: text)
        if text.contains("\r") {
            #expect(PageDocument(text: doc.text) == doc)
        } else {
            #expect(doc.text == text)
        }
    }

    @Test func windowsLineEndingsAreParsedAndKept() {
        let text = "---\r\ntitle: Docker\r\n---\r\n\r\n# Head\r\nls\r\n"
        var doc = PageDocument(text: text)
        #expect(doc["title"] == "Docker")
        #expect(doc.body == "# Head\nls\n")
        #expect(doc.text == text)
        doc.body = "# Head\npwd\n"
        #expect(doc.text == "---\r\ntitle: Docker\r\n---\r\n\r\n# Head\r\npwd\r\n")
    }

    @Test func headingTitleWithWindowsLineEndings() {
        #expect(PageDocument(text: "# Git\r\nls\r\n").title(fileName: "git.md") == "Git")
    }

    @Test(arguments: ["true", "No", "null", "~", "2024", "8.3"])
    func valuesYamlReadsAsNonTextAreQuoted(value: String) {
        var doc = PageDocument(body: "")
        doc["title"] = value
        #expect(doc.text == "---\ntitle: \"\(value)\"\n---\n\n")
        #expect(PageDocument(text: doc.text)["title"] == value)
    }

    @Test func settingTitleKeepsUnknownLines() {
        var doc = PageDocument(text: "---\ntags: [cli]\ntitle: Old\n---\nbody")
        doc["title"] = "New"
        #expect(doc.text == "---\ntags: [cli]\ntitle: New\n---\nbody")
    }

    @Test func settingTitleOnPlainPageAddsBlockAndBlankLine() {
        var doc = PageDocument(text: "## Start\n")
        doc["title"] = "Docker"
        #expect(doc.text == "---\ntitle: Docker\n---\n\n## Start\n")
    }

    @Test func bodyTypedAfterTitleStillGetsBlankLine() {
        var doc = PageDocument(body: "")
        doc["title"] = "Docker"
        doc.body = "docker ps\n"
        #expect(doc.text == "---\ntitle: Docker\n---\n\ndocker ps\n")
    }

    @Test func blankLineAfterBlockIsNotInBodyButIsWrittenBack() {
        let text = "---\ntitle: A\n---\n\n\nbody\n"
        let doc = PageDocument(text: text)
        #expect(doc.body == "\nbody\n")
        #expect(doc.text == text)
    }

    @Test func existingBlockWithoutBlankLineIsKept() {
        var doc = PageDocument(text: "---\ntitle: A\n---\nbody")
        doc["title"] = "B"
        #expect(doc.text == "---\ntitle: B\n---\nbody")
    }

    @Test func removingLastKeyDropsTheBlock() {
        var doc = PageDocument(text: "---\nicon: git\n---\nbody")
        doc["icon"] = nil
        #expect(doc.text == "body")
    }

    @Test(arguments: [
        ("Docker: tips", "\"Docker: tips\""),
        ("#hash", "\"#hash\""),
        ("say \"hi\"", "say \"hi\""),
        ("- dash", "\"- dash\""),
        ("Plain Title", "Plain Title"),
    ])
    func trickyValuesAreQuotedAndReadBack(value: String, written: String) {
        var doc = PageDocument(body: "")
        doc["title"] = value
        #expect(doc.frontMatter?.lines == ["title: \(written)"])
        #expect(PageDocument(text: doc.text)["title"] == value)
    }

    @Test func readsSingleQuotedValues() {
        #expect(PageDocument(text: "---\ntitle: 'It''s'\n---\n")["title"] == "It's")
    }

    @Test func titleFallsBackToHeadingThenFileName() {
        #expect(PageDocument(text: "---\ntitle: Docker\n---\n# Other\n")
            .title(fileName: "d.md") == "Docker")
        #expect(PageDocument(text: "\n\n# Git basics\ntext\n")
            .title(fileName: "git.md") == "Git basics")
        #expect(PageDocument(text: "## Not a level-one heading\n")
            .title(fileName: "ddev.md") == "ddev.md")
        #expect(PageDocument(text: "text first\n# Heading later\n")
            .title(fileName: "x.md") == "x.md")
    }
}
