import AppKit

/// Puts plain text on the clipboard (SPEC 5.1) and plays the copy sound
/// when the setting is on (SPEC 4.3, off by default).
@MainActor
enum ClipboardService {
    static func copy(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        if UserDefaults.standard.bool(forKey: SettingsKey.copySound) {
            // A short, quiet system sound; stopped first so quick copies
            // each get their own click.
            sound?.stop()
            sound?.play()
        }
    }

    private static let sound = NSSound(named: "Tink")
}
