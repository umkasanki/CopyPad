import CopyPadCore
import SwiftUI

/// The main window: sidebar on the left, the selected page on the right.
struct ContentView: View {
    let store: NotesStore

    /// The open page. Kept across renames, so typing a title that renames
    /// the file does not reset the view or lose the cursor.
    @State private var editor: PageEditor?
    /// The open page was just created: focus its title field.
    @State private var isNewPage = false
    @State private var mode: PageMode = .view
    @AppStorage("sidebarCollapsed") private var sidebarCollapsed = false
    @AppStorage(SettingsKey.collapsedSidebar) private var collapsedMode = CollapsedSidebar.icons
    @AppStorage(SettingsKey.alwaysOnTop) private var alwaysOnTop = false
    @AppStorage(SettingsKey.lastPage) private var lastPage = ""
    @State private var searchText = ""
    @FocusState private var searchFocused: Bool
    /// Return and ⌘Return in the search field, passed on to the results.
    @State private var copyFirstRequest = 0
    @State private var openFirstRequest = 0
    /// The page waiting for "Move to Trash" to be confirmed.
    @State private var pageToDelete: String?

    /// Height of the header strips; matches the window's toolbar area, so the
    /// window buttons and the sidebar button sit centred in the sidebar's strip.
    static let headerHeight: CGFloat = 52
    /// Horizontal space between the page's edges and its content: header,
    /// bars and text all start at the same distance from the edge.
    static let pagePadding: CGFloat = 24

    var body: some View {
        HStack(spacing: 0) {
            if !sidebarHidden {
                SidebarView(store: store, selection: editor?.fileName,
                            collapsed: sidebarCollapsed,
                            searchText: $searchText, searchFocused: $searchFocused,
                            onSelect: openFromSidebar, onNewPage: createPage,
                            onDelete: { pageToDelete = $0 },
                            onSearch: startSearch,
                            onSubmitSearch: { copyFirstRequest += 1 },
                            onOpenFirstResult: { openFirstRequest += 1 })
                Divider()
            }
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The page under the results takes no clicks or shortcuts
                // (⌘E would switch its mode unseen).
                .disabled(isSearching)
                .overlay {
                    if isSearching {
                        SearchResultsView(store: store, query: searchText,
                                          headerInset: headerInset,
                                          copyFirstRequest: copyFirstRequest,
                                          openFirstRequest: openFirstRequest,
                                          onOpen: openFromSearch,
                                          onClear: { searchText = "" })
                    }
                }
        }
        // ⌘F: an extra (SPEC 2); the field and the search button are the way.
        .background {
            Button("Search", action: startSearch)
                .keyboardShortcut("f", modifiers: .command)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .ignoresSafeArea(.container, edges: .top) // draw up to the top edge
        .frame(minWidth: 700, minHeight: 450)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { sidebarCollapsed.toggle() }
                } label: {
                    Label(sidebarCollapsed ? "Show Sidebar" : "Hide Sidebar",
                          systemImage: "sidebar.left")
                        .labelStyle(.iconOnly)
                }
                .help(sidebarCollapsed ? "Show Sidebar" : "Hide Sidebar")
                .keyboardShortcut("s", modifiers: [.command, .control])
            }
        }
        .alert("Move \(pageToDelete ?? "") to the Trash?",
               isPresented: Binding(get: { pageToDelete != nil },
                                    set: { if !$0 { pageToDelete = nil } })) {
            Button("Move to Trash", role: .destructive) {
                if let name = pageToDelete { delete(name) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can put it back from the Trash in Finder.")
        }
        // "Keep the window on top" setting (SPEC 4.5).
        .background(WindowLevelSetter(floating: alwaysOnTop))
        .onAppear {
            // The page that was open last, else the first one (SPEC 4.2).
            guard editor == nil else { return }
            // The window was closed with edits that could not be saved:
            // show that page again, with its conflict bar.
            if let unsaved = AppDelegate.unsavedEditor,
               unsaved.store.folder.standardizedFileURL == store.folder.standardizedFileURL {
                AppDelegate.unsavedEditor = nil
                editor = unsaved
                return
            }
            if store.pages.contains(where: { $0.fileName == lastPage }) {
                open(lastPage)
            } else if let first = store.pages.first {
                open(first.fileName)
            }
        }
        .onChange(of: editor?.fileName) {
            // Also follows renames, so the renamed page opens next time.
            if let name = editor?.fileName { lastPage = name }
        }
        .onChange(of: store.pages) { checkOpenPageStillExists() }
        // Autosave also runs when switching mode (SPEC 4.4).
        .onChange(of: mode) { editor?.save() }
        // The results cover the page: write its edits first. If they cannot
        // be written (a conflict or a failed save), keep the page and its
        // bar in sight instead of hiding them.
        .onChange(of: isSearching) {
            if isSearching, editor?.save() == false {
                NSSound.beep()
                searchText = ""
            }
        }
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// The search button and ⌘F: expand the sidebar if needed and put the
    /// cursor in the field.
    private func startSearch() {
        if sidebarCollapsed {
            withAnimation(.easeInOut(duration: 0.2)) { sidebarCollapsed = false }
        }
        // The field appears with the expanded sidebar; focus it after that.
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            searchFocused = true
        }
    }

    /// A click on a page in the sidebar also ends a search.
    private func openFromSidebar(_ fileName: String) {
        searchText = ""
        open(fileName)
    }

    /// Open in the results: show the page and clear the search (SPEC 4.1).
    private func openFromSearch(_ fileName: String) {
        searchText = ""
        searchFocused = false
        open(fileName)
    }

    @ViewBuilder
    private var detail: some View {
        if let editor {
            PageView(store: store, editor: editor, mode: $mode,
                     headerInset: headerInset, focusTitle: isNewPage)
                .id(ObjectIdentifier(editor)) // fresh view state for every page
        } else {
            VStack(spacing: 0) {
                HStack {
                    Text("CopyPad").font(.headline)
                    Spacer()
                }
                .padding(.leading, Self.pagePadding + headerInset)
                .frame(height: Self.headerHeight)
                Divider()
                ContentUnavailableView {
                    Label("No page selected", systemImage: "doc.text")
                } actions: {
                    Button("New Page", systemImage: "plus", action: createPage)
                        .controlSize(.extraLarge)
                }
                .frame(maxHeight: .infinity) // keeps the header at the top
            }
        }
    }

    /// Collapsed with the "Hide completely" setting: no sidebar at all.
    private var sidebarHidden: Bool {
        sidebarCollapsed && collapsedMode == .hidden
    }

    /// When the sidebar is collapsed, the sidebar button no longer fits next
    /// to the window buttons and sits at the start of the page header, so the
    /// header content moves right to make room for it. With the sidebar
    /// hidden, the window buttons are in the page header too (SPEC 4).
    private var headerInset: CGFloat {
        guard sidebarCollapsed else { return 0 }
        return sidebarHidden ? 136 : 48
    }

    /// Pages always open in View mode (SPEC 4.2). Unsaved edits of the
    /// previous page are written first (SPEC 4.4).
    private func open(_ fileName: String) {
        guard fileName != editor?.fileName, savePreviousPage() else { return }
        editor = try? PageEditor(store: store, fileName: fileName)
        isNewPage = false
        mode = .view
    }

    /// The open file disappeared: deleted or renamed by another app. Some
    /// editors save by moving the file away and writing a new one, so it is
    /// checked again a moment later before anything is done.
    private func checkOpenPageStillExists() {
        guard let editor, !store.pages.contains(where: { $0.fileName == editor.fileName })
        else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            store.reload()
            guard self.editor === editor,
                  !store.pages.contains(where: { $0.fileName == editor.fileName }) else { return }
            if editor.isDirty {
                // Unsaved edits: keep the page and write them back under its
                // name rather than lose them.
                editor.save()
                return
            }
            self.editor = nil
            if let first = store.pages.first { open(first.fileName) }
        }
    }

    /// Moves a page to the Trash (SPEC 4.1). The open page's edits go to the
    /// Trash with it; it is closed only once the move worked, so a failed
    /// move keeps the page and its edits.
    private func delete(_ fileName: String) {
        let openEditor = editor?.fileName == fileName ? editor : nil
        do {
            try store.trash(fileName)
        } catch {
            NSSound.beep()
            return
        }
        if let openEditor {
            openEditor.close() // no late save may write the file back
            editor = nil
        }
        if editor == nil, let first = store.pages.first {
            open(first.fileName)
        }
    }

    /// A new page opens in Edit mode with the cursor in the title (SPEC 4.1).
    private func createPage() {
        guard savePreviousPage(), let name = try? store.createPage() else { return }
        editor = try? PageEditor(store: store, fileName: name)
        isNewPage = true
        mode = .edit
    }

    /// Saves the open page before another one replaces it. When its edits
    /// cannot be written (a conflict or a failed save), the page stays open
    /// with its conflict or error bar, and the click only beeps.
    private func savePreviousPage() -> Bool {
        guard let editor, !editor.save() else { return true }
        NSSound.beep()
        return false
    }
}
