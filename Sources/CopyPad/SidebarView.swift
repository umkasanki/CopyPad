import CopyPadCore
import SwiftUI

/// The page list (SPEC 4.1). Expanded it shows icon and title; collapsed it
/// is a narrow column of large icons. Every row is one big button, so a
/// single dwell click opens a page.
struct SidebarView: View {
    let store: NotesStore
    let selection: String?
    let collapsed: Bool
    let onSelect: (String) -> Void
    let onNewPage: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Header strip: the window buttons and the sidebar button (both
            // drawn by the window) sit here.
            Color.clear.frame(height: ContentView.headerHeight)
            Divider()
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(store.pages) { page in
                        row(for: page)
                    }
                }
                .padding(8)
            }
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

    private func row(for page: PageInfo) -> some View {
        let isSelected = page.fileName == selection
        return Button {
            onSelect(page.fileName)
        } label: {
            HStack(spacing: 10) {
                PageIconView(title: page.title, icon: IconLibrary.bundled.icon(for: page), size: 32,
                             plain: true)
                if !collapsed {
                    Text(page.title)
                        .font(.body)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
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
        }
        .buttonStyle(.plain)
        .help(page.title) // tooltip: an extra, the title is not hover-only when expanded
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
