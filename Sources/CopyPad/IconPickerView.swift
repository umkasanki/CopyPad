import CopyPadCore
import SwiftUI

/// The icon picker (SPEC 4.6): a search field, a "Reset to automatic"
/// button and a grid of large icons. One click on an icon picks it.
struct IconPickerView: View {
    /// The slug picked by hand, or empty for the automatic match.
    let selected: String
    let onPick: (String) -> Void

    @State private var query = ""
    /// Search results, worked out when the query changes, not on every render.
    @State private var results: [SimpleIcon] = []
    @FocusState private var searchFocused: Bool

    private let library = IconLibrary.bundled
    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 8)]

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                TextField("Search \(library.icons.count) icons", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .focused($searchFocused)
                Button {
                    onPick("")
                } label: {
                    Label("Reset to automatic", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(ToggleButtonStyle(isOn: false))
                .disabled(selected.isEmpty)
                .help("Use the icon matched from the title or file name")
            }
            if results.isEmpty {
                Text("No icons found")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(results) { icon in
                            cell(icon)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 560, height: 520)
        .onAppear {
            results = library.search(query)
            searchFocused = true
        }
        .onChange(of: query) { results = library.search(query) }
    }

    private func cell(_ icon: SimpleIcon) -> some View {
        let isSelected = icon.slug == selected
        return Button {
            onPick(icon.slug)
        } label: {
            VStack(spacing: 6) {
                PageIconView(title: icon.title, icon: icon, size: 40)
                Text(icon.title)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 80)
            .contentShape(Rectangle()) // the whole cell is clickable
            .background(isSelected ? Color.primary.opacity(0.12) : .clear,
                        in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .help(icon.title)
        .accessibilityLabel(icon.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
