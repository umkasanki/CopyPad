import Foundation

/// The order of the pages in the sidebar and which of them are pinned
/// (SPEC 4.1). Pages are known by file name. No UI code.
///
/// Names stay in the lists after their file disappears: an editor that saves
/// by writing a new file and renaming it makes the file vanish for a moment,
/// and that must not send the page to the bottom. Only `remove` and `rename`
/// take names out.
public struct PageArrangement: Codable, Equatable, Sendable {
    /// Every page the arrangement knows, top to bottom. Pinned pages keep
    /// their place here too; `arrange` lifts them above the rest.
    public private(set) var order: [String]
    /// Pinned pages; they stay at the top of the list.
    public private(set) var pinned: Set<String>

    public init(order: [String] = [], pinned: Set<String> = []) {
        self.order = order
        self.pinned = pinned
    }

    public func isPinned(_ fileName: String) -> Bool {
        pinned.contains(fileName)
    }

    /// Adds the pages it does not know yet at the bottom, in the order they
    /// come in. Returns true when something was added.
    @discardableResult
    public mutating func add(_ fileNames: [String]) -> Bool {
        let known = Set(order)
        let new = fileNames.filter { !known.contains($0) }
        order += new
        return !new.isEmpty
    }

    /// The pages in sidebar order: pinned first, then the others, each group
    /// in the order of `order`. Pages it does not know go last, as given.
    public func arrange(_ pages: [PageInfo]) -> [PageInfo] {
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return pages.enumerated()
            .sorted { a, b in
                let pinA = isPinned(a.element.fileName), pinB = isPinned(b.element.fileName)
                if pinA != pinB { return pinA }
                let rankA = rank[a.element.fileName] ?? Int.max
                let rankB = rank[b.element.fileName] ?? Int.max
                return rankA != rankB ? rankA < rankB : a.offset < b.offset
            }
            .map(\.element)
    }

    /// Drag and drop: moves `fileName` to `offset` in `visible` (the list
    /// as the sidebar shows it). `offset` counts gaps between pages, before
    /// the move: 0 is the top, `visible.count` the bottom. Dropped among the
    /// pinned pages it is pinned, among the others unpinned; dropped right
    /// on the border between the two it keeps its state.
    public mutating func move(_ fileName: String, toOffset offset: Int, in visible: [String]) {
        var list = visible
        guard let from = list.firstIndex(of: fileName),
              (0...list.count).contains(offset) else { return }
        list.remove(at: from)
        let to = offset > from ? offset - 1 : offset
        list.insert(fileName, at: to)
        let pinnedOthers = list.filter { $0 != fileName && isPinned($0) }.count
        if to < pinnedOthers {
            pinned.insert(fileName)
        } else if to > pinnedOthers {
            pinned.remove(fileName)
        }
        // Pages not on screen (their file is gone for now) keep their
        // relative order after the visible ones.
        let shown = Set(list)
        order = list + order.filter { !shown.contains($0) }
    }

    public mutating func setPinned(_ fileName: String, _ isPinned: Bool) {
        if isPinned {
            pinned.insert(fileName)
        } else {
            pinned.remove(fileName)
        }
    }

    /// The page was renamed: it keeps its place and its pin.
    public mutating func rename(_ old: String, to new: String) {
        guard old != new else { return }
        // A stale entry of the new name (a page deleted outside the app)
        // must not lend its place or its pin to this page.
        order.removeAll { $0 == new }
        pinned.remove(new)
        if let index = order.firstIndex(of: old) {
            order[index] = new
        } else {
            order.append(new)
        }
        if pinned.remove(old) != nil { pinned.insert(new) }
    }

    /// The page was deleted.
    public mutating func remove(_ fileName: String) {
        order.removeAll { $0 == fileName }
        pinned.remove(fileName)
    }
}

/// Where a folder's arrangement is kept between launches. The app keeps it
/// in its settings, one entry per notes folder; tests keep it in memory.
public struct PageArrangementStorage: Sendable {
    public let load: @Sendable () -> PageArrangement?
    public let save: @Sendable (PageArrangement) -> Void

    public init(load: @escaping @Sendable () -> PageArrangement?,
                save: @escaping @Sendable (PageArrangement) -> Void) {
        self.load = load
        self.save = save
    }

    /// Nothing is kept: every launch starts in alphabetical order.
    public static let none = PageArrangementStorage(load: { nil }, save: { _ in })

    /// `UserDefaults`, under `key`, as a dictionary from folder path to the
    /// folder's arrangement in JSON.
    public static func userDefaults(key: String, folder: URL) -> PageArrangementStorage {
        let path = folder.standardizedFileURL.path(percentEncoded: false)
        return PageArrangementStorage(
            load: {
                guard let all = UserDefaults.standard.dictionary(forKey: key),
                      let data = all[path] as? Data else { return nil }
                return try? JSONDecoder().decode(PageArrangement.self, from: data)
            },
            save: { arrangement in
                guard let data = try? JSONEncoder().encode(arrangement) else { return }
                var all = UserDefaults.standard.dictionary(forKey: key) ?? [:]
                all[path] = data
                UserDefaults.standard.set(all, forKey: key)
            })
    }
}
