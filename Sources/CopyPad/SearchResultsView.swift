import CopyPadCore
import SwiftUI

/// Search results in the page area (SPEC 4.1): matching commands grouped by
/// page. A click on a row copies it, as in View mode; each group has a
/// large Open button. It covers the open page, which stays alive below.
struct SearchResultsView: View {
    let store: NotesStore
    let query: String
    /// Extra space at the start of the header (see `ContentView.headerInset`).
    let headerInset: CGFloat
    /// Goes up when Return is pressed in the search field: copy the first result.
    let copyFirstRequest: Int
    /// Goes up when ⌘Return is pressed: open the first result's page.
    let openFirstRequest: Int
    let onOpen: (String) -> Void
    let onClear: () -> Void

    @State private var index = SearchIndex(pages: [])
    /// The row that was just copied: page file name and command.
    @State private var copied: RowID?
    /// Tells a newer copy from an older one (as in `ViewModeView`).
    @State private var copyCount = 0

    /// Named by the command, not its position, so the mark stays on the
    /// copied command when the results change under it.
    private struct RowID: Hashable {
        let fileName: String
        let command: String
    }

    var body: some View {
        let groups = index.search(query)
        VStack(spacing: 0) {
            header(groups)
                .padding(.leading, headerInset)
            Divider()
            if groups.isEmpty {
                ContentUnavailableView.search(text: query)
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(groups) { group in
                            groupView(group)
                        }
                    }
                    .padding(.horizontal, ContentView.pagePadding)
                    .padding(.vertical, 16)
                }
            }
        }
        .background(.background) // hides the page below
        .onAppear(perform: rebuild)
        // Files changed on disk, or the pages were reordered or pinned: the
        // results follow the sidebar order.
        .onChange(of: store.diskRevision) { rebuild() }
        .onChange(of: store.pages) { rebuild() }
        .onChange(of: copyFirstRequest) {
            if let group = groups.first, let command = group.commands.first {
                copy(command, as: RowID(fileName: group.id, command: command.text))
            }
        }
        .onChange(of: openFirstRequest) {
            if let group = groups.first { onOpen(group.id) }
        }
    }

    private func header(_ groups: [SearchIndex.Group]) -> some View {
        let count = groups.reduce(0) { $0 + $1.commands.count }
        return HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(groups.isEmpty ? "No results"
                 : "\(count) \(count == 1 ? "command" : "commands") on "
                   + "\(groups.count) \(groups.count == 1 ? "page" : "pages")")
                .font(.title2)
                .lineLimit(1)
            Spacer()
            Button(action: onClear) {
                Label("Clear Search", systemImage: "xmark")
            }
            .buttonStyle(ToggleButtonStyle(isOn: false))
            .help("Clear the search and go back to the page (Esc)")
        }
        .padding(.horizontal, ContentView.pagePadding)
        .frame(height: ContentView.headerHeight)
    }

    private func groupView(_ group: SearchIndex.Group) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                PageIconView(title: group.page.title,
                             icon: IconLibrary.bundled.icon(for: group.page), size: 24, plain: true)
                Text(group.page.title)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Button {
                    onOpen(group.id)
                } label: {
                    Label("Open", systemImage: "arrow.right")
                }
                .buttonStyle(ToggleButtonStyle(isOn: false))
                .help("Open \(group.page.title)")
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(group.commands.enumerated()), id: \.offset) { _, command in
                    let id = RowID(fileName: group.id, command: command.text)
                    CommandRowView(command: command, copied: copied == id) {
                        copy(command, as: id)
                    }
                }
            }
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
        }
    }

    /// Built from the pages the store already read, so no file is read
    /// again; done when files change, not on every keystroke.
    private func rebuild() {
        index = SearchIndex(pages: store.pageBodies)
    }

    private func copy(_ command: Command, as id: RowID) {
        ClipboardService.copy(command.text)
        copyCount += 1
        let count = copyCount
        withAnimation(.easeOut(duration: 0.15)) { copied = id }
        Task {
            try? await Task.sleep(for: .seconds(1))
            if copyCount == count {
                withAnimation(.easeOut(duration: 0.3)) { copied = nil }
            }
        }
    }
}
