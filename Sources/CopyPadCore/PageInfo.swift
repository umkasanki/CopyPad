import Foundation

/// What the sidebar needs to know about one page file.
public struct PageInfo: Identifiable, Hashable, Sendable {
    /// File name with extension, for example `docker.md`. Unique in the folder.
    public let fileName: String
    /// Title by the rules of SPEC 3.0.
    public let title: String
    /// Simple Icons slug picked by hand, or nil for automatic matching.
    public let icon: String?

    public var id: String { fileName }

    public init(fileName: String, title: String, icon: String?) {
        self.fileName = fileName
        self.title = title
        self.icon = icon
    }
}
