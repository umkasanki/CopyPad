/// The two modes of a page (SPEC 4.2).
enum PageMode: String, CaseIterable, Identifiable {
    case view = "View"
    case edit = "Edit"

    var id: Self { self }

    var toggled: PageMode { self == .view ? .edit : .view }
}
