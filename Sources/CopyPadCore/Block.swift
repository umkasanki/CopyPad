/// One part of a page body, as View mode shows it (SPEC 3.1).
public enum Block: Equatable, Sendable {
    /// A `#`, `##` or `###` heading. Not copyable, inline code included.
    case heading(level: Int, text: [Inline])
    /// Consecutive lines of plain text. Kept line by line, so lists and
    /// indented text keep their shape.
    case paragraph(lines: [[Inline]])
    /// A fenced code block.
    case code(CodeBlock)
}

/// A piece of a plain text line.
public enum Inline: Equatable, Sendable {
    case text(String)
    /// Inline `code`: shown as a chip, copied on click.
    case code(String)
}

/// The rows of a fenced code block.
public struct CodeBlock: Equatable, Sendable {
    public var rows: [CodeRow]

    public init(rows: [CodeRow]) {
        self.rows = rows
    }

    /// What the "Copy block" button copies: every command, one per line,
    /// without comments and empty lines (SPEC 3.2).
    public var copyText: String {
        rows.compactMap { row in
            if case .command(let command) = row { command.text } else { nil }
        }
        .joined(separator: "\n")
    }
}

/// One row of a code block.
public enum CodeRow: Equatable, Sendable {
    /// A command row, copied on click.
    case command(Command)
    /// A line that starts with `#`: shown, not copyable. Includes the `#`.
    case comment(String)
    /// An empty line.
    case blank
}

/// A copyable command: one line, or several joined with ` \`.
public struct Command: Equatable, Sendable {
    /// Exactly what is copied: no trailing comment, no leading or trailing
    /// whitespace. Continuation lines keep their line breaks and indentation.
    public var text: String
    /// The trailing comment, starting with `#`, or nil.
    public var comment: String?

    public init(text: String, comment: String? = nil) {
        self.text = text
        self.comment = comment
    }
}
