import Foundation

/// Builds file names from page titles (SPEC 3.0).
public enum FileNaming {
    /// Lower-cased title with every run of characters other than letters and
    /// digits replaced by a single `-`. "Docker Compose" → "docker-compose".
    public static func slug(_ title: String) -> String {
        var result = ""
        var pendingDash = false
        for character in title.lowercased() {
            if character.isLetter || character.isNumber {
                if pendingDash, !result.isEmpty { result.append("-") }
                pendingDash = false
                result.append(character)
            } else {
                pendingDash = true
            }
        }
        return result.isEmpty ? "untitled" : result
    }

    /// A free `.md` file name for the title. `taken` holds the names already
    /// in the folder; the page's own current name counts as free, so an
    /// unchanged title keeps its file. Comparison ignores case, like the
    /// default macOS file system.
    public static func fileName(forTitle title: String, taken: Set<String>,
                                current: String? = nil) -> String {
        let base = slug(title)
        let occupied = Set(taken.map { $0.lowercased() })
            .subtracting([current?.lowercased()].compactMap { $0 })
        var candidate = base + ".md"
        var number = 2
        while occupied.contains(candidate.lowercased()) {
            candidate = "\(base)-\(number).md"
            number += 1
        }
        return candidate
    }
}
