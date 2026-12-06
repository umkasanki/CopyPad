import Foundation

/// A page file split into an optional front matter block and the body
/// (SPEC 3.0). Converting back with `text` reproduces the original file
/// exactly when nothing was changed.
public struct PageDocument: Equatable, Sendable {
    /// The `---` block at the top of the file, or nil when there is none.
    public var frontMatter: FrontMatter?
    /// Everything after the closing `---` line: the text shown in the editor.
    public var body: String
    /// Whether an empty line separates the block from the body. It is not
    /// part of `body`, so the editor does not start with a blank line, but
    /// it is written back so unchanged files stay byte-for-byte the same.
    private var blankLineAfterFrontMatter = false
    /// `"\r\n"` for files with Windows line endings. Inside, lines always end
    /// with `"\n"` (Swift counts `"\r\n"` as one character, so splitting on
    /// `"\n"` would not split such a file at all); `text` puts them back.
    private var lineEnding = "\n"

    public init(frontMatter: FrontMatter? = nil, body: String) {
        self.frontMatter = frontMatter
        self.body = body
    }

    /// Splits file contents. A block counts as front matter only when the
    /// very first line is `---` and a later line is `---` too; otherwise the
    /// whole text is the body.
    public init(text: String) {
        let crlf = text.contains("\r\n")
        let text = crlf ? text.replacingOccurrences(of: "\r\n", with: "\n") : text
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        if lines.count > 1, Self.isMarker(lines[0]),
           let close = lines.dropFirst().firstIndex(where: Self.isMarker) {
            let inner = lines[1..<close].map(String.init)
            var rest = lines[(close + 1)...]
            let blankLine = rest.count > 1 && rest.first!.isEmpty
            if blankLine { rest = rest.dropFirst() }
            self.init(frontMatter: FrontMatter(lines: inner), body: rest.joined(separator: "\n"))
            blankLineAfterFrontMatter = blankLine
        } else {
            self.init(body: text)
        }
        if crlf { lineEnding = "\r\n" }
    }

    /// The full file contents to write to disk.
    public var text: String {
        var result = body
        if let frontMatter, !frontMatter.lines.isEmpty {
            let block = (["---"] + frontMatter.lines + ["---"]).joined(separator: "\n")
            result = block + (blankLineAfterFrontMatter ? "\n\n" : "\n") + body
        }
        return lineEnding == "\n" ? result : result.replacingOccurrences(of: "\n", with: lineEnding)
    }

    /// Reads or writes one front matter value. Setting a value on a page
    /// without front matter creates the block; setting nil removes the key.
    public subscript(key: String) -> String? {
        get { frontMatter?[key] }
        set {
            if frontMatter == nil {
                guard newValue != nil else { return }
                frontMatter = FrontMatter(lines: [])
                blankLineAfterFrontMatter = true
            }
            frontMatter?[key] = newValue
        }
    }

    /// The page title: `title` from the front matter, else the `#` heading on
    /// the first non-empty line of the body, else the file name.
    public func title(fileName: String) -> String {
        if let title = self["title"], !title.isEmpty { return title }
        if let heading = firstHeading { return heading }
        return fileName
    }

    private var firstHeading: String? {
        let firstLine = body.split(separator: "\n").first {
            !$0.trimmingCharacters(in: .whitespaces).isEmpty
        }
        guard let line = firstLine?.trimmingCharacters(in: .whitespaces),
              line.hasPrefix("# ") || line.hasPrefix("#\t")
        else { return nil }
        let heading = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
        return heading.isEmpty ? nil : heading
    }

    private static func isMarker(_ line: Substring) -> Bool {
        line.trimmingCharacters(in: .whitespaces) == "---"
    }
}
