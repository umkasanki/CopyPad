import CopyPadCore
import SwiftUI

@main
struct CopyPadApp: App {
    /// The notes folder. Nil when it cannot be opened or created.
    @State private var store = try? NotesStore(folder: Self.notesFolder)

    /// `~/Documents/CopyPad`, unless the `notesFolder` setting says
    /// otherwise. Settings (Milestone 6) will write it; until then it can be
    /// passed at launch: `open CopyPad.app --args -notesFolder /some/path`.
    static var notesFolder: URL {
        UserDefaults.standard.string(forKey: "notesFolder")
            .map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? NotesStore.defaultFolder
    }

    var body: some Scene {
        // A single main window (SPEC section 4: no extra windows in v1).
        Window("CopyPad", id: "main") {
            if let store {
                ContentView(store: store)
            } else {
                FolderErrorView(folder: Self.notesFolder)
            }
        }
        // No visible title bar: the sidebar and the page draw their own header
        // strips up to the top edge, with the window buttons on the sidebar's.
        .windowStyle(.hiddenTitleBar)
    }
}

/// Shown instead of the main view when the notes folder cannot be opened.
private struct FolderErrorView: View {
    let folder: URL

    var body: some View {
        ContentUnavailableView(
            "Cannot open the notes folder",
            systemImage: "folder.badge.questionmark",
            description: Text(folder.path)
        )
        .frame(minWidth: 600, minHeight: 400)
    }
}
