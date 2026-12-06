import Foundation

/// Turns a page body into blocks for View mode (SPEC 3.1, 3.2).
/// Pure functions, no UI.
public enum CommandParser {
    public static func parse(_ text: String) -> [Block] {
        let lines = text.split(omittingEmptySubsequences: false,
                               whereSeparator: \.isNewline).map(String.init)
        var blocks: [Block] = []
        var paragraph: [[Inline]] = []

        func endParagraph() {
            if !paragraph.isEmpty {
                blocks.append(.paragraph(lines: paragraph))
                paragraph = []
            }
        }

        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1

            if let fence = Fence(opening: line) {
                endParagraph()
                var body: [String] = []
                // A fence that is never closed runs to the end of the file.
                while index < lines.count, !fence.isClosed(by: lines[index]) {
                    body.append(lines[index])
                    index += 1
                }
                index += 1 // skip the closing fence
                blocks.append(.code(CodeBlock(rows: codeRows(body))))
            } else if let heading = heading(line) {
                endParagraph()
                blocks.append(heading)
            } else if line.allSatisfy(\.isWhitespace) {
                endParagraph()
            } else {
                paragraph.append(inlines(trimmingTrailingWhitespace(line)))
            }
        }
        endParagraph()
        return blocks
    }

    // MARK: - Headings

    /// `# Title`, `## Title` or `### Title`; a closing `##` is dropped.
    /// Inline `code` in a heading is shown as code but is not copyable.
    static func heading(_ line: String) -> Block? {
        let level = line.prefix(while: { $0 == "#" }).count
        guard (1...3).contains(level) else { return nil }
        let rest = line.dropFirst(level)
        guard rest.first.map({ $0 == " " || $0 == "\t" }) ?? true else { return nil }

        var text = rest.trimmingCharacters(in: .whitespaces)
        let withoutClosing = text.reversed().drop(while: { $0 == "#" })
        if withoutClosing.first.map({ $0 == " " || $0 == "\t" }) ?? true {
            text = String(withoutClosing.reversed()).trimmingCharacters(in: .whitespaces)
        }
        return .heading(level: level, text: inlines(text))
    }

    // MARK: - Code blocks

    /// An opening code fence: three or more backticks or tildes (CommonMark).
    struct Fence {
        let character: Character
        let length: Int

        init?(opening line: String) {
            let rest = line.drop(while: { $0 == " " })
            guard line.count - rest.count <= 3,
                  let first = rest.first, first == "`" || first == "~" else { return nil }
            let run = rest.prefix(while: { $0 == first }).count
            guard run >= 3 else { return nil }
            // The info string of a backtick fence cannot contain backticks,
            // otherwise ```code``` in a sentence would open a block.
            if first == "`", rest.dropFirst(run).contains("`") { return nil }
            character = first
            length = run
        }

        /// Closed by the same character, at least as many, nothing after.
        func isClosed(by line: String) -> Bool {
            let rest = line.drop(while: { $0 == " " })
            guard line.count - rest.count <= 3 else { return false }
            let run = rest.prefix(while: { $0 == character }).count
            return run >= length && rest.dropFirst(run).allSatisfy(\.isWhitespace)
        }
    }

    static func codeRows(_ lines: [String]) -> [CodeRow] {
        var rows: [CodeRow] = []
        var index = 0
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                rows.append(.blank)
                index += 1
            } else if trimmed.hasPrefix("#") {
                rows.append(.comment(trimmed))
                index += 1
            } else {
                // A command, possibly continued over several lines with ` \`.
                var parts: [String] = []
                var comment: String?
                repeat {
                    let split = splitComment(lines[index])
                    parts.append(split.code)
                    comment = split.comment
                    index += 1
                } while comment == nil && continues(parts.last!)
                    && index < lines.count && !isBlankOrComment(lines[index])

                let text = parts.joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                rows.append(.command(Command(text: text, comment: comment)))
            }
        }
        return rows
    }

    /// Splits off a trailing comment: a `#` after two or more spaces or at
    /// least one tab, outside paired quotes (SPEC 3.1).
    static func splitComment(_ line: String) -> (code: String, comment: String?) {
        let chars = Array(line)
        var index = 0
        while index < chars.count {
            let char = chars[index]
            if char == "'" || char == "\"", index == 0 || chars[index - 1] != "\\" {
                // Skip to the closing quote; an unpaired or escaped (\") quote
                // is ordinary text.
                if let close = closingQuote(chars, from: index + 1, quote: char) {
                    index = close + 1
                    continue
                }
            } else if char == "#" {
                var start = index
                var spaces = 0
                var hasTab = false
                while start > 0, chars[start - 1] == " " || chars[start - 1] == "\t" {
                    if chars[start - 1] == "\t" { hasTab = true } else { spaces += 1 }
                    start -= 1
                }
                if start > 0, hasTab || spaces >= 2 {
                    let comment = String(chars[index...]).trimmingCharacters(in: .whitespaces)
                    return (String(chars[..<start]), comment)
                }
            }
            index += 1
        }
        return (line, nil)
    }

    /// The closing quote. Inside double quotes `\"` does not close them, as
    /// in the shell; single quotes have no escapes.
    static func closingQuote(_ chars: [Character], from start: Int, quote: Character) -> Int? {
        var index = start
        while index < chars.count {
            if quote == "\"", chars[index] == "\\" {
                index += 2
                continue
            }
            if chars[index] == quote { return index }
            index += 1
        }
        return nil
    }

    /// The line ends with ` \`: the command goes on to the next line.
    static func continues(_ line: String) -> Bool {
        guard line.hasSuffix("\\") else { return false }
        let before = line.dropLast().last
        return before == " " || before == "\t"
    }

    static func isBlankOrComment(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty || trimmed.hasPrefix("#")
    }

    // MARK: - Inline code

    /// Splits a line into text and inline `code` (CommonMark code spans: the
    /// closing run has as many backticks as the opening one).
    static func inlines(_ line: String) -> [Inline] {
        let chars = Array(line)
        var result: [Inline] = []
        var text = ""
        var index = 0
        while index < chars.count {
            guard chars[index] == "`" else {
                text.append(chars[index])
                index += 1
                continue
            }
            let run = backtickRun(chars, at: index)
            if let close = closingRun(chars, from: index + run, length: run) {
                if !text.isEmpty {
                    result.append(.text(text))
                    text = ""
                }
                var code = String(chars[(index + run)..<close])
                // `` ` x ` `` style: one space on each side is padding.
                if code.count >= 2, code.first == " ", code.last == " ",
                   !code.allSatisfy({ $0 == " " }) {
                    code = String(code.dropFirst().dropLast())
                }
                result.append(.code(code))
                index = close + run
            } else {
                text += String(chars[index..<(index + run)])
                index += run
            }
        }
        if !text.isEmpty { result.append(.text(text)) }
        return result
    }

    private static func backtickRun(_ chars: [Character], at index: Int) -> Int {
        chars[index...].prefix(while: { $0 == "`" }).count
    }

    /// Start of the next run of exactly `length` backticks.
    private static func closingRun(_ chars: [Character], from start: Int, length: Int) -> Int? {
        var index = start
        while index < chars.count {
            if chars[index] == "`" {
                let run = backtickRun(chars, at: index)
                if run == length { return index }
                index += run
            } else {
                index += 1
            }
        }
        return nil
    }

    private static func trimmingTrailingWhitespace(_ line: String) -> String {
        var line = line
        while line.last?.isWhitespace == true { line.removeLast() }
        return line
    }
}
