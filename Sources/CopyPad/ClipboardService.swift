import AppKit

/// Puts plain text on the clipboard (SPEC 5.1). The optional copy sound
/// comes with the settings (Milestone 6).
@MainActor
enum ClipboardService {
    static func copy(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
