import Foundation

/// Search across all pages (SPEC 4.1): finds the commands that match a
/// query, grouped by page. Built once from the page texts, then asked again
/// for every keystroke. No UI code.
public struct SearchIndex: Sendable {
    /// The commands of one page that match.
    public struct Group: Identifiable, Equatable, Sendable {
        public let page: PageInfo
        public let commands: [Command]
        public var id: String { page.fileName }
    }

    private struct Entry: Sendable {
        let command: Command
        /// Folded text of the command, its comment, the heading above it and
        /// the page title: every query word has to occur in it.
        let haystack: String
    }

    private let pages: [(page: PageInfo, entries: [Entry])]

    /// `pages` in the order the results should follow (the sidebar order),
    /// each with its body (the file without front matter).
    public init(pages: [(page: PageInfo, body: String)]) {
        self.pages = pages.map { page, body in
            (page, Self.entries(of: CommandParser.parse(body), title: page.title))
        }
    }

    /// Pages with the commands that contain every word of the query,
    /// ignoring case and accents. A word may be found in the command, its
    /// comment, the heading above it or the page title, so "docker logs"
    /// finds `docker compose logs` and "git" lists the whole Git page.
    /// Pages keep their order and commands their order on the page; an
    /// empty query finds nothing.
    public func search(_ query: String) -> [Group] {
        let words = Self.fold(query).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return [] }
        return pages.compactMap { page, entries in
            let commands = entries
                .filter { entry in words.allSatisfy { entry.haystack.contains($0) } }
                .map(\.command)
            return commands.isEmpty ? nil : Group(page: page, commands: commands)
        }
    }

    /// Every copyable thing of a page in reading order: command rows of
    /// code blocks and inline `code` in text, each with its heading.
    private static func entries(of blocks: [Block], title: String) -> [Entry] {
        var heading = ""
        var result: [Entry] = []
        func add(_ command: Command) {
            let parts = [command.text, command.comment ?? "", heading, title]
            result.append(Entry(command: command, haystack: fold(parts.joined(separator: "\n"))))
        }
        for block in blocks {
            switch block {
            case .heading(_, let pieces):
                heading = pieces.map { piece in
                    switch piece {
                    case .text(let text), .code(let text): text
                    }
                }.joined()
            case .paragraph(let lines):
                for case .code(let text) in lines.joined() {
                    add(Command(text: text))
                }
            case .code(let codeBlock):
                for case .command(let command) in codeBlock.rows {
                    add(command)
                }
            }
        }
        return result
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
