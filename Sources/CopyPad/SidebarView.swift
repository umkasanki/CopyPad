import CopyPadCore
import SwiftUI

/// The page list (SPEC 4.1). Expanded it shows icon and title; collapsed it
/// is a narrow column of large icons. Every row is one big button, so a
/// single dwell click opens a page.
struct SidebarView: View {
    let store: NotesStore
    let selection: String?
    let collapsed: Bool
    @Binding var searchText: String
    var searchFocused: FocusState<Bool>.Binding
    let onSelect: (String) -> Void
    let onNewPage: () -> Void
    /// "Move to Trash…" in a page's context menu; the caller asks first.
    let onDelete: (String) -> Void
    /// The search button of the collapsed column: expand and search.
    let onSearch: () -> Void
    /// Return in the search field.
    let onSubmitSearch: () -> Void
    /// ⌘Return in the search field.
    let onOpenFirstResult: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Header strip: the window buttons and the sidebar button (both
            // drawn by the window) sit here.
            Color.clear.frame(height: ContentView.headerHeight)
            Divider()
            Group {
                if collapsed {
                    searchButton
                } else {
                    searchField
                }
            }
            .padding([.horizontal, .top], 8)
            // A native List for its drag and drop (SPEC 4.1): while a page is
            // dragged, the rows make room and a line shows where it will land.
            List {
                ForEach(store.pages) { page in
                    VStack(spacing: 4) {
                        row(for: page)
                        // A thin line under the last pinned page.
                        if page.id == lastPinned {
                            Divider().padding(.bottom, 2)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 1, leading: 0, bottom: 1, trailing: 0))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
                .onMove { from, to in
                    guard let index = from.first else { return }
                    store.move(store.pages[index].fileName, toOffset: to)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .padding(.vertical, 7)
            Divider()
            newPageButton
                .padding(8)
        }
        // Collapsed width still fits the three window buttons.
        .frame(width: collapsed ? 88 : 240)
        // Collapsed, the column has no background of its own: the window
        // background shows through, exactly as behind the page.
        .background(collapsed ? AnyShapeStyle(Color.clear) : AnyShapeStyle(.background.secondary))
    }

    /// The last pinned page, if any page is pinned and some are not.
    private var lastPinned: String? {
        guard let index = store.pages.lastIndex(where: { store.isPinned($0.fileName) }),
              index < store.pages.count - 1 else { return nil }
        return store.pages[index].fileName
    }

    private func row(for page: PageInfo) -> some View {
        let isSelected = page.fileName == selection
        let isPinned = store.isPinned(page.fileName)
        // Not a Button: in a List a button takes the mouse-down and the row
        // can no longer be dragged. A tap gesture fires on a click without
        // movement and leaves drags to the List.
        return HStack(spacing: 10) {
            PageIconView(title: page.title, icon: IconLibrary.bundled.icon(for: page),
                         size: PageIconView.size(for: .body),
                         plain: true)
            if !collapsed {
                Text(page.title)
                    .font(.body)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                if isPinned {
                    Image(systemName: "lock.fill")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Pinned")
                }
            }
        }
        // Collapsed there is no room beside the icon: a small lock on
        // its corner.
        .overlay(alignment: .bottomTrailing) {
            if collapsed && isPinned {
                Image(systemName: "lock.fill")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .offset(x: -14, y: -4)
                    .accessibilityLabel("Pinned")
            }
        }
        .padding(.horizontal, collapsed ? 0 : 10)
        .frame(maxWidth: .infinity, minHeight: 48)
        .contentShape(Rectangle()) // the whole row is clickable
        // Collapsed, only the icon is shown, without the highlight plate.
        // One step lighter than the sidebar, as the sidebar is one step
        // lighter than the page: a neutral tint, not the accent colour.
        .background(isSelected && !collapsed ? Color.primary.opacity(0.05) : .clear,
                    in: RoundedRectangle(cornerRadius: 8))
        .onTapGesture { onSelect(page.fileName) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onSelect(page.fileName) }
        .help(page.title) // tooltip: an extra, the title is not hover-only when expanded
        // Rare page operations on right-click (SPEC 2), kept away from the
        // single clicks used every day.
        .contextMenu {
            if isPinned {
                Button("Unpin", systemImage: "lock.open") {
                    store.setPinned(page.fileName, false)
                }
            } else {
                Button("Pin to Top", systemImage: "lock") {
                    store.setPinned(page.fileName, true)
                }
            }
            Divider()
            Button("Move to Trash…", systemImage: "trash", role: .destructive) {
                onDelete(page.fileName)
            }
        }
    }

    /// Search across all pages (SPEC 4.1); the results fill the page area.
    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search", text: $searchText)
                .textFieldStyle(.plain)
                .focused(searchFocused)
                .onSubmit {
                    // If the field handled ⌘Return itself, it still arrives
                    // here: tell it apart by the key's modifiers.
                    if NSApp.currentEvent?.modifierFlags.contains(.command) == true {
                        onOpenFirstResult()
                    } else {
                        onSubmitSearch()
                    }
                }
                .onKeyPress(.return, phases: .down) { press in
                    guard press.modifiers.contains(.command) else { return .ignored }
                    onOpenFirstResult()
                    return .handled
                }
                .onExitCommand { searchText = "" }
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Clear the search")
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 3)
        .frame(height: 34)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
    }

    /// The collapsed column has no room for the field: one click expands
    /// the sidebar with the cursor in the field.
    private var searchButton: some View {
        Button(action: onSearch) {
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Search (⌘F)")
        .accessibilityLabel("Search")
    }

    /// Same look and height as the Edit button, stretched to the sidebar width.
    private var newPageButton: some View {
        Button(action: onNewPage) {
            Label("New Page", systemImage: "plus")
                .labelStyle(collapsed ? AnyLabelStyle(.iconOnly) : AnyLabelStyle(.titleAndIcon))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(ToggleButtonStyle(isOn: false, minWidth: 0))
        .help("New Page")
    }
}

/// Lets the label style switch between two different style types.
private struct AnyLabelStyle: LabelStyle {
    private let make: (Configuration) -> AnyView

    init(_ style: some LabelStyle) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }

    func makeBody(configuration: Configuration) -> some View {
        make(configuration)
    }
}
