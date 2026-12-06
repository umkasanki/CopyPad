import Testing
@testable import CopyPadCore

struct CommandParserTests {
    /// The rows of the only code block in `text`.
    private func rows(_ text: String) -> [CodeRow] {
        let blocks = CommandParser.parse(text)
        guard blocks.count == 1, case .code(let block) = blocks[0] else {
            Issue.record("expected one code block, got \(blocks)")
            return []
        }
        return block.rows
    }

    private func command(_ text: String, _ comment: String? = nil) -> CodeRow {
        .command(Command(text: text, comment: comment))
    }

    // MARK: - Headings and text

    @Test func headingsUpToLevelThree() {
        let blocks = CommandParser.parse("# One\n## Two ##\n### Three\n#### Four\n#nospace")
        #expect(blocks == [
            .heading(level: 1, text: [.text("One")]),
            .heading(level: 2, text: [.text("Two")]),
            .heading(level: 3, text: [.text("Three")]),
            .paragraph(lines: [[.text("#### Four")], [.text("#nospace")]]),
        ])
    }

    @Test func headingKeepsInlineCodeApart() {
        #expect(CommandParser.parse("## Start `ddev`") ==
                [.heading(level: 2, text: [.text("Start "), .code("ddev")])])
    }

    @Test func paragraphsAreSplitByEmptyLines() {
        let blocks = CommandParser.parse("First line\n  - indented item\n\n\nSecond")
        #expect(blocks == [
            .paragraph(lines: [[.text("First line")], [.text("  - indented item")]]),
            .paragraph(lines: [[.text("Second")]]),
        ])
    }

    @Test func inlineCode() {
        let blocks = CommandParser.parse("Run `ddev describe` or `` echo `date` `` now")
        #expect(blocks == [.paragraph(lines: [[
            .text("Run "), .code("ddev describe"), .text(" or "),
            .code("echo `date`"), .text(" now"),
        ]])])
    }

    @Test func unpairedBacktickIsText() {
        #expect(CommandParser.parse("it`s fine") == [.paragraph(lines: [[.text("it`s fine")]])])
    }

    // MARK: - Fences

    @Test func backtickAndTildeFencesWithInfoString() {
        #expect(rows("```bash\nls\n```") == [command("ls")])
        #expect(rows("~~~ sh\nls\n~~~") == [command("ls")])
    }

    @Test func fenceClosesOnlyWithSameCharacterAndEnoughLength() {
        #expect(rows("````\n```\n~~~\nls\n`````") == [command("```"), command("~~~"), command("ls")])
    }

    @Test func unclosedFenceRunsToTheEnd() {
        let blocks = CommandParser.parse("Text\n```\nls\n# Not a heading")
        #expect(blocks == [
            .paragraph(lines: [[.text("Text")]]),
            .code(CodeBlock(rows: [command("ls"), .comment("# Not a heading")])),
        ])
    }

    @Test func backticksInSentenceDoNotOpenABlock() {
        #expect(CommandParser.parse("```inline``` code") ==
                [.paragraph(lines: [[.code("inline"), .text(" code")]])])
    }

    // MARK: - Comments

    @Test(arguments: [
        ("ddev start  # start it", "ddev start", "# start it"),
        ("ddev start\t# tab", "ddev start", "# tab"),
        ("ddev start \t # mixed", "ddev start", "# mixed"),
        ("echo a # one space", "echo a # one space", nil),
        ("open https://x.com/#top", "open https://x.com/#top", nil),
        ("grep '  #' file", "grep '  #' file", nil),
        ("echo \"a  # b\"  # real", "echo \"a  # b\"", "# real"),
        ("echo it's  # note", "echo it's", "# note"),
        ("echo \"a \\\" b  # c\"", "echo \"a \\\" b  # c\"", nil),
        ("echo \\\"x  # note", "echo \\\"x", "# note"),
    ] as [(String, String, String?)])
    func trailingComment(line: String, text: String, comment: String?) {
        #expect(rows("```\n\(line)\n```") == [command(text, comment)])
    }

    @Test func commentOnlyAndBlankRows() {
        #expect(rows("```\n  # note\n\n  ls  \n```") == [.comment("# note"), .blank, command("ls")])
    }

    // MARK: - Continuations

    @Test func continuationIsCopiedAsWritten() {
        let text = "```\ndocker run \\\n    --rm \\\n    alpine  # small\nls\n```"
        #expect(rows(text) == [
            command("docker run \\\n    --rm \\\n    alpine", "# small"),
            command("ls"),
        ])
    }

    @Test func commentAfterBackslashEndsTheCommand() {
        #expect(rows("```\nls \\  # note\npwd\n```") == [command("ls \\", "# note"), command("pwd")])
    }

    @Test func backslashWithoutSpaceIsNotAContinuation() {
        #expect(rows("```\necho a\\\npwd\n```") == [command("echo a\\"), command("pwd")])
    }

    @Test func continuationStopsAtEmptyLineAndFenceEnd() {
        #expect(rows("```\nls \\\n\npwd \\\n```") == [command("ls \\"), .blank, command("pwd \\")])
    }

    // MARK: - Copy block

    @Test func copyBlockLeavesOutCommentsAndEmptyLines() {
        let block = CodeBlock(rows: rows("```\n# setup\nls  # list\n\ndocker run \\\n  alpine\n```"))
        #expect(block.copyText == "ls\ndocker run \\\n  alpine")
    }

    @Test func windowsLineEndings() {
        #expect(rows("```\r\nls  # list\r\npwd\r\n```") == [command("ls", "# list"), command("pwd")])
    }
}
