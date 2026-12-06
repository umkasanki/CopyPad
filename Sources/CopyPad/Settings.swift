import AppKit
import CopyPadCore
import SwiftUI

/// Names and defaults of the settings (SPEC 4.5), kept in `UserDefaults`
/// and read with `@AppStorage`.
enum SettingsKey {
    /// Path of the notes folder; empty means `~/Documents/CopyPad`.
    static let notesFolder = "notesFolder"
    /// `CollapsedSidebar` raw value.
    static let collapsedSidebar = "collapsedSidebar"
    /// Point size of page text and commands.
    static let textSize = "textSize"
    static let copySound = "copySound"
    static let alwaysOnTop = "alwaysOnTop"
    /// File name of the page that was open last (SPEC 4.2).
    static let lastPage = "lastPage"
    /// Page order and pins, per notes folder (`PageArrangementStorage`).
    static let pageArrangement = "pageArrangement"
}

/// What collapsing the sidebar does (SPEC 4.1).
enum CollapsedSidebar: String, CaseIterable, Identifiable {
    case icons
    case hidden

    var id: Self { self }

    var label: String {
        switch self {
        case .icons: "Show icons"
        case .hidden: "Hide completely"
        }
    }
}

/// Text size limits; ⌘+ and ⌘− step by one point.
enum TextSize {
    static let standard: Double = 14
    static let range: ClosedRange<Double> = 10...24

    static func clamped(_ size: Double) -> Double {
        min(max(size, range.lowerBound), range.upperBound)
    }
}

/// The Settings window (CopyPad → Settings…, ⌘,). Grouped like System
/// Settings: each row has a title and a short note. Every
/// control is a button, switch or segmented control: one click, no dragging.
struct SettingsView: View {
    @AppStorage(SettingsKey.notesFolder) private var notesFolder = ""
    @AppStorage(SettingsKey.collapsedSidebar) private var collapsedSidebar = CollapsedSidebar.icons
    @AppStorage(SettingsKey.textSize) private var textSize = TextSize.standard
    @AppStorage(SettingsKey.copySound) private var copySound = false
    @AppStorage(SettingsKey.alwaysOnTop) private var alwaysOnTop = false

    var body: some View {
        Form {
            Section("Notes") {
                SettingRow(title: "Notes folder",
                           note: folderURL.path(percentEncoded: false)) {
                    HStack(spacing: 8) {
                        Button("Choose…", action: chooseFolder)
                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([folderURL])
                        }
                    }
                }
            }

            Section("Appearance") {
                SettingRow(title: "Collapsed sidebar",
                           note: collapsedSidebar == .icons
                               ? "A narrow column of page icons stays visible."
                               : "The sidebar disappears; only the page is shown.") {
                    Picker("Collapsed sidebar", selection: $collapsedSidebar) {
                        ForEach(CollapsedSidebar.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                SettingRow(title: "Text size",
                           note: "Page text and commands. Also ⌘+, ⌘− and ⌘0.") {
                    textSizeControls
                }
                // A live sample, so the size can be judged without leaving.
                Text("ddev craft up   # apply migrations")
                    .font(.system(size: textSize, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section("Behaviour") {
                SettingRow(title: "Copy sound",
                           note: "A quiet click each time a command is copied.") {
                    Toggle("Copy sound", isOn: $copySound)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                SettingRow(title: "Keep window on top",
                           note: "Stays above other windows, handy next to a terminal.") {
                    Toggle("Keep window on top", isOn: $alwaysOnTop)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }
        }
        .formStyle(.grouped)
        .controlSize(.large) // large click targets
        .frame(width: 620)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var textSizeControls: some View {
        HStack(spacing: 10) {
            Button {
                textSize = TextSize.clamped(textSize - 1)
            } label: {
                Image(systemName: "minus").frame(width: 20, height: 20)
            }
            .disabled(textSize <= TextSize.range.lowerBound)
            .help("Smaller (⌘−)")
            Text("\(Int(textSize)) pt")
                .monospacedDigit()
                .frame(minWidth: 44)
            Button {
                textSize = TextSize.clamped(textSize + 1)
            } label: {
                Image(systemName: "plus").frame(width: 20, height: 20)
            }
            .disabled(textSize >= TextSize.range.upperBound)
            .help("Bigger (⌘+)")
            Button("Default") { textSize = TextSize.standard }
                .disabled(textSize == TextSize.standard)
        }
    }

    private var folderURL: URL {
        CopyPadApp.notesFolder
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = folderURL
        panel.prompt = "Use Folder"
        if panel.runModal() == .OK, let url = panel.url {
            notesFolder = url.path(percentEncoded: false)
        }
    }
}

/// One settings row: a title with a short note under it, and the control
/// on the right.
private struct SettingRow<Control: View>: View {
    let title: String
    let note: String
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 16)
            control
        }
        .padding(.vertical, 8)
    }
}

/// Keeps the window above other apps' windows while the setting is on.
/// SwiftUI's `windowLevel` needs macOS 15, so the level is set on the
/// `NSWindow` itself (SPEC 4.5).
struct WindowLevelSetter: NSViewRepresentable {
    let floating: Bool

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        // The view has no window until it is on screen.
        DispatchQueue.main.async { apply(to: view.window) }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        apply(to: view.window)
    }

    private func apply(to window: NSWindow?) {
        window?.level = floating ? .floating : .normal
    }
}
