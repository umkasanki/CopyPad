import AppKit
import CopyPadCore
import SwiftUI

@main
struct CopyPadApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @AppStorage(SettingsKey.textSize) private var textSize = TextSize.standard

    /// `~/Documents/CopyPad`, unless the Notes folder setting says
    /// otherwise. It can also be passed at launch, for a test folder:
    /// `open CopyPad.app --args -notesFolder /some/path`.
    static var notesFolder: URL {
        guard let path = UserDefaults.standard.string(forKey: SettingsKey.notesFolder),
              !path.isEmpty else { return NotesStore.defaultFolder }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    var body: some Scene {
        // The main window, and the Settings window (SPEC 4.5).
        Window("CopyPad", id: "main") {
            RootView()
        }
        // No visible title bar: the sidebar and the page draw their own header
        // strips up to the top edge, with the window buttons on the sidebar's.
        .windowStyle(.hiddenTitleBar)
        .commands {
            // Text size in the View menu; keyboard extras for the setting.
            CommandGroup(after: .sidebar) {
                Button("Bigger Text") { textSize = TextSize.clamped(textSize + 1) }
                    .keyboardShortcut("+", modifiers: .command)
                    .disabled(textSize >= TextSize.range.upperBound)
                Button("Smaller Text") { textSize = TextSize.clamped(textSize - 1) }
                    .keyboardShortcut("-", modifiers: .command)
                    .disabled(textSize <= TextSize.range.lowerBound)
                Button("Default Text Size") { textSize = TextSize.standard }
                    .keyboardShortcut("0", modifiers: .command)
                Divider()
            }
        }

        Settings {
            SettingsView()
        }
    }
}

/// Opens the notes folder, and opens it again when the setting changes.
private struct RootView: View {
    /// The notes folder, with its page order and pins kept in the settings.
    static func openStore() throws -> NotesStore {
        let folder = CopyPadApp.notesFolder
        return try NotesStore(folder: folder,
                              arrangementStorage: .userDefaults(key: SettingsKey.pageArrangement,
                                                                folder: folder))
    }

    @AppStorage(SettingsKey.notesFolder) private var notesFolder = ""
    /// Nil when the folder cannot be opened or created.
    @State private var store = try? RootView.openStore()

    var body: some View {
        Group {
            if let store {
                ContentView(store: store)
                    .id(store.folder) // a fresh window state for a new folder
            } else {
                FolderErrorView(folder: CopyPadApp.notesFolder)
            }
        }
        .onChange(of: notesFolder) {
            // Write the open page to the old folder before leaving it.
            AppDelegate.openEditor?.save()
            store = try? RootView.openStore()
        }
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

/// Saves the open page when the app quits. If its edits cannot be written
/// (a conflict or a failed save), asks before quitting (SPEC 8: no data loss).
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The page on screen; set by `PageView`.
    @MainActor static weak var openEditor: PageEditor?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Read the 4.7 MB icon data off the main thread, so the first
        // sidebar render does not wait for it.
        Task.detached(priority: .userInitiated) { _ = IconLibrary.bundled }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let editor = Self.openEditor, !editor.save() else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Unsaved changes"
        alert.informativeText = "The open page has edits that could not be saved. "
            + "Quit anyway and lose them?"
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Quit Anyway")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
}
