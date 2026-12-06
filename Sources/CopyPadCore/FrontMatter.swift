import Foundation

/// The lines between the `---` markers. Only simple `key: value` lines are
/// understood; every other line is kept exactly as written (SPEC 3.0).
public struct FrontMatter: Equatable, Sendable {
    public private(set) var lines: [String]

    public init(lines: [String]) {
        self.lines = lines
    }

    public subscript(key: String) -> String? {
        get {
            guard let index = index(of: key) else { return nil }
            return Self.unquote(Self.rawValue(of: lines[index]))
        }
        set {
            let index = index(of: key)
            switch (index, newValue) {
            case let (index?, value?):
                lines[index] = "\(key): \(Self.quoteIfNeeded(value))"
            case let (nil, value?):
                lines.append("\(key): \(Self.quoteIfNeeded(value))")
            case let (index?, nil):
                lines.remove(at: index)
            case (nil, nil):
                break
            }
        }
    }

    private func index(of key: String) -> Int? {
        lines.firstIndex { $0.hasPrefix(key + ":") }
    }

    private static func rawValue(of line: String) -> String {
        let afterColon = line[line.index(after: line.firstIndex(of: ":")!)...]
        return afterColon.trimmingCharacters(in: .whitespaces)
    }

    /// Values that YAML would misread (or that look odd unquoted) are written
    /// in double quotes, so other tools read the same value as the app.
    private static func quoteIfNeeded(_ value: String) -> String {
        let special = CharacterSet(charactersIn: "\"'[]{}>|*&!%@`#,?-")
        let needsQuotes = value.isEmpty
            || value.contains(": ") || value.contains(" #") || value.hasSuffix(":")
            || value.first!.unicodeScalars.allSatisfy(special.contains)
            || value != value.trimmingCharacters(in: .whitespaces)
            || readsAsNonText(value)
        guard needsQuotes else { return value }
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    /// Plain words YAML reads as a boolean, null or number, not as text.
    private static func readsAsNonText(_ value: String) -> Bool {
        let words: Set = ["true", "false", "yes", "no", "on", "off", "y", "n", "null", "~"]
        return words.contains(value.lowercased()) || Double(value) != nil
    }

    private static func unquote(_ raw: String) -> String {
        if raw.count >= 2, raw.hasPrefix("\""), raw.hasSuffix("\"") {
            return String(raw.dropFirst().dropLast())
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\\\", with: "\\")
        }
        if raw.count >= 2, raw.hasPrefix("'"), raw.hasSuffix("'") {
            return String(raw.dropFirst().dropLast())
                .replacingOccurrences(of: "''", with: "'")
        }
        return raw
    }
}
