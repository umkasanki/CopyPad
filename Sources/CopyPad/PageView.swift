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
        // Lets the app save this page, or ask, before it quits (SPEC 8).
        .onAppear { AppDelegate.openEditor = editor }
        .onDisappear {
            if AppDelegate.openEditor === editor { AppDelegate.openEditor = nil }
            // The window closed (or another page replaced this one, which
            // saved it already). Write pending edits now: the editor may be
            // freed before its autosave runs. Edits that cannot be written
            // (a conflict) are kept for when the window comes back, and the
            // app asks about them before quitting.
            if !editor.save() { AppDelegate.unsavedEditor = editor }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch mode {
        case .edit:
            PlainTextEditor(text: $editor.body)
        case .view:
            ViewModeView(text: editor.body)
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
