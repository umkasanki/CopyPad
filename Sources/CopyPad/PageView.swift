import AppKit
import CopyPadCore
import SwiftUI

/// One page: the header, a conflict bar when needed, and the content.
struct PageView: View {
    let store: NotesStore
    @Bindable var editor: PageEditor
    @Binding var mode: PageMode
    /// Extra space at the start of the header (see `ContentView.headerInset`).
    let headerInset: CGFloat
    /// Put the cursor in the title field when the page appears (new page).
    let focusTitle: Bool

    var body: some View {
        VStack(spacing: 0) {
            PageHeaderView(editor: editor, mode: $mode, focusTitle: focusTitle)
                .padding(.leading, headerInset)
            Divider()
            if editor.hasExternalChange {
                ConflictBar(editor: editor)
                Divider()
            } else if let error = editor.lastError {
                ErrorBar(message: error)
                Divider()
            }
            content
        }
        .onChange(of: store.diskRevision) { editor.diskDidChange() }
        // Save what was typed before the app quits (SPEC 8: no data loss).
        .onReceive(NotificationCenter.default.publisher(
            for: NSApplication.willTerminateNotification)) { _ in
            editor.save()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch mode {
        case .edit:
            PlainTextEditor(text: $editor.body)
        case .view:
            // Temporary until Milestone 3 (rendering and click to copy).
            ScrollView {
                Text(editor.body)
                    .font(.system(size: 14, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, ContentView.pagePadding)
                    .padding(.vertical, 16)
            }
        }
    }
}

/// "File changed outside CopyPad" with the two large answers (SPEC 4.4).
private struct ConflictBar: View {
    let editor: PageEditor

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text("File changed outside CopyPad")
            Spacer()
            Button("Use Disk Version", action: editor.useDiskVersion)
            Button("Keep Mine", action: editor.keepMine)
                .buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
        .padding(.horizontal, ContentView.pagePadding)
        .padding(.vertical, 8)
        .background(.yellow.opacity(0.12))
    }
}

/// Shown when the last save failed, so typed text is never lost silently.
private struct ErrorBar: View {
    let message: String

    var body: some View {
        Label("Could not save: \(message)", systemImage: "xmark.octagon.fill")
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, ContentView.pagePadding)
            .padding(.vertical, 8)
            .background(.red.opacity(0.12))
    }
}
