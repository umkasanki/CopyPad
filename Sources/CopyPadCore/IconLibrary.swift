import Foundation

/// One logo of the Simple Icons set.
public struct SimpleIcon: Hashable, Sendable, Identifiable {
    public let slug: String
    public let title: String
    /// Brand colour as six hex digits, for example `2496ED`.
    public let hex: String
    /// SVG path data in a 24×24 box.
    public let path: String
    /// Other names the brand is known by, used by search.
    public let aliases: [String]

    public var id: String { slug }

    public init(slug: String, title: String, hex: String, path: String, aliases: [String] = []) {
        self.slug = slug
        self.title = title
        self.hex = hex
        self.path = path
        self.aliases = aliases
    }

    /// Brand colour as red, green and blue from 0 to 1.
    public var rgb: (red: Double, green: Double, blue: Double) {
        let value = UInt32(hex, radix: 16) ?? 0
        return (Double((value >> 16) & 0xFF) / 255,
                Double((value >> 8) & 0xFF) / 255,
                Double(value & 0xFF) / 255)
    }

    /// Relative luminance of the brand colour, 0 (black) to 1 (white), WCAG 2.
    public var luminance: Double {
        func linear(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let (r, g, b) = rgb
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// True for light brand colours, which need a dark logo on top. The
    /// threshold is the one the Simple Icons website uses for its previews.
    public var isLight: Bool { luminance > 0.4 }
}

/// The bundled Simple Icons set (SPEC 4.6): lookup by slug, automatic
/// match of a page to a logo, and search for the picker. No UI code.
public final class IconLibrary: Sendable {
    /// Simple Icons release the data was built from.
    public let version: String
    /// Every icon, sorted by title.
    public let icons: [SimpleIcon]
    private let bySlug: [String: SimpleIcon]

    public static let empty = IconLibrary(version: "", icons: [])

    public init(version: String, icons: [SimpleIcon]) {
        self.version = version
        self.icons = icons
        self.bySlug = Dictionary(icons.map { ($0.slug, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Reads the compact data file:
    /// `{"version": "…", "icons": [[slug, title, hex, path, [aliases]], …]}`.
    /// Malformed entries are skipped.
    public convenience init(data: Data) throws {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = root["icons"] as? [[Any]] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let icons = rows.compactMap { row -> SimpleIcon? in
            guard row.count >= 4,
                  let slug = row[0] as? String, let title = row[1] as? String,
                  let hex = row[2] as? String, let path = row[3] as? String else { return nil }
            let aliases = row.count > 4 ? (row[4] as? [String] ?? []) : []
            return SimpleIcon(slug: slug, title: title, hex: hex, path: path, aliases: aliases)
        }
        self.init(version: root["version"] as? String ?? "", icons: icons)
    }

    public func icon(slug: String) -> SimpleIcon? {
        bySlug[slug]
    }

    /// The icon of a page: the one picked by hand if it exists, else the
    /// automatic match.
    public func icon(for page: PageInfo) -> SimpleIcon? {
        if let slug = page.icon, let icon = icon(slug: slug) { return icon }
        return match(title: page.title, fileName: page.fileName)
    }

    /// Automatic match (SPEC 4.6): the slug of the title, then of the file
    /// name without `.md`. "Craft CMS" and `craft-cms.md` both give
    /// `craftcms`.
    public func match(title: String, fileName: String) -> SimpleIcon? {
        let name = fileName.lowercased().hasSuffix(".md") ? String(fileName.dropLast(3)) : fileName
        for candidate in [title, name] {
            let slug = Self.slug(candidate)
            if !slug.isEmpty, let icon = bySlug[slug] { return icon }
        }
        return nil
    }

    /// Simple Icons' rule for turning a title into a slug: lower case,
    /// `+` → `plus`, `.` → `dot`, `&` → `and`, a few letters spelled out,
    /// accents dropped, anything else that is not a letter or digit removed.
    public static func slug(_ title: String) -> String {
        var text = title.lowercased()
        let replacements: [(String, String)] = [
            ("+", "plus"), (".", "dot"), ("&", "and"),
            ("đ", "d"), ("ħ", "h"), ("ı", "i"), ("ĸ", "k"), ("ŀ", "l"),
            ("ł", "l"), ("ß", "ss"), ("ŧ", "t"), ("ø", "o"),
        ]
        for (from, to) in replacements {
            text = text.replacingOccurrences(of: from, with: to)
        }
        text = text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
        return String(text.unicodeScalars.filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) }
            .map(Character.init))
    }

    /// Icons for the picker's search field, best first: exact matches, then
    /// names that start with the query, then names that contain it. Slug,
    /// title and aliases all count. An empty query gives every icon.
    public func search(_ query: String) -> [SimpleIcon] {
        let needle = query.trimmingCharacters(in: .whitespaces)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        guard !needle.isEmpty else { return icons }
        let needleSlug = Self.slug(needle)

        var ranked: [(rank: Int, icon: SimpleIcon)] = []
        for icon in icons {
            let names = ([icon.title] + icon.aliases)
                .map { $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
            let rank: Int
            if names.contains(needle) || icon.slug == needleSlug {
                rank = 0
            } else if names.contains(where: { $0.hasPrefix(needle) })
                        || (!needleSlug.isEmpty && icon.slug.hasPrefix(needleSlug)) {
                rank = 1
            } else if names.contains(where: { $0.contains(needle) })
                        || (!needleSlug.isEmpty && icon.slug.contains(needleSlug)) {
                rank = 2
            } else {
                continue
            }
            ranked.append((rank, icon))
        }
        // Stable: within a rank, icons stay sorted by title.
        return ranked.enumerated()
            .sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }
            .map(\.element.icon)
    }
}
