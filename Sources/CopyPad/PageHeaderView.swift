import CopyPadCore
import SwiftUI

/// Icon, title and the Edit button (SPEC 4.2). In Edit mode the title
/// is a text field; in View mode it is plain text, so a stray dwell click
/// cannot start editing it.
struct PageHeaderView: View {
    @Bindable var editor: PageEditor
    @Binding var mode: PageMode
    let focusTitle: Bool

    @FocusState private var titleFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            PageIconView(title: editor.displayTitle, icon: nil, size: 28)
            if mode == .edit {
                // The placeholder shows the title the page has without one
                // typed: its heading or its file name.
                TextField(editor.displayTitle, text: $editor.title)
                    .textFieldStyle(.plain)
                    .font(.title2)
                    .focused($titleFocused)
            } else {
                Text(editor.displayTitle)
                    .font(.title2)
                    .lineLimit(1)
            }
            Spacer()
            // One toggle instead of a View | Edit pair: lit while editing.
            Button {
                mode = mode.toggled
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .buttonStyle(ToggleButtonStyle(isOn: mode == .edit))
            .keyboardShortcut("e", modifiers: .command)
            .help(mode == .edit ? "Stop editing (⌘E)" : "Edit this page (⌘E)")
            .accessibilityAddTraits(mode == .edit ? .isSelected : [])
        }
        .padding(.horizontal, ContentView.pagePadding)
        .frame(height: ContentView.headerHeight)
        .onAppear {
            if focusTitle { titleFocused = true }
        }
    }
}
