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
    @State private var pickerShown = false

    var body: some View {
        HStack(spacing: 12) {
            if mode == .edit {
                iconButton
                // The placeholder shows the title the page has without one
                // typed: its heading or its file name.
                TextField(editor.displayTitle, text: $editor.title)
                    .textFieldStyle(.plain)
                    .font(.title2)
                    .focused($titleFocused)
            } else {
                PageIconView(title: editor.displayTitle, icon: icon, size: Self.iconSize, plain: true)
                Text(editor.displayTitle)
                    .font(.title2)
                    .lineLimit(1)
            }
            Spacer()
            // One toggle instead of a View | Edit pair: lit while editing.
            Button {
                mode = mode.toggled
            } label: {
                // Icon only; "Edit" stays as the name VoiceOver reads.
                Label("Edit", systemImage: "chevron.left.forwardslash.chevron.right")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(ToggleButtonStyle(isOn: mode == .edit, minWidth: 48))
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

    /// The header's icon circle; the logo inside is a little over half of it.
    private static let iconSize: CGFloat = 36

    /// The icon picked by hand, else the automatic match (SPEC 4.6).
    private var icon: SimpleIcon? {
        IconLibrary.bundled.icon(for: PageInfo(fileName: editor.fileName, title: editor.displayTitle,
                                               icon: editor.icon.isEmpty ? nil : editor.icon))
    }

    /// In Edit mode the icon is a large button that opens the picker.
    private var iconButton: some View {
        Button {
            pickerShown = true
        } label: {
            PageIconView(title: editor.displayTitle, icon: icon, size: Self.iconSize, plain: true)
                .padding(4)
                .background(Color.primary.opacity(pickerShown ? 0.14 : 0.07),
                            in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Choose icon")
        .accessibilityLabel("Choose icon")
        .popover(isPresented: $pickerShown, arrowEdge: .bottom) {
            IconPickerView(selected: editor.icon) { slug in
                editor.icon = slug
                // Saved now so the sidebar shows it at once; a failed save
                // (a conflict, a write error) beeps, its bar tells why.
                if !editor.save() { NSSound.beep() }
                pickerShown = false
            }
        }
    }
}
