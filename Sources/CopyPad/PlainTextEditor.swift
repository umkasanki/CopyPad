import AppKit
import SwiftUI

/// A plain monospaced text editor. It wraps AppKit's `NSTextView` because
/// SwiftUI's `TextEditor` cannot turn off smart quotes and dashes, which
/// would break commands: `"` must stay `"` and `--` must stay `--` (SPEC 4.4).
struct PlainTextEditor: NSViewRepresentable {
    @Binding var text: String
    @AppStorage(SettingsKey.textSize) private var fontSize = TextSize.standard

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView

        // Plain text only, nothing changed behind the user's back.
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isAutomaticTextCompletionEnabled = false

        textView.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        // Same spacing as View mode, so the text does not jump when the
        // mode changes. The line padding is removed so the inset is exact.
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainerInset = NSSize(width: ContentView.pagePadding, height: 16)
        textView.drawsBackground = false
        scrollView.drawsBackground = false

        textView.string = text
        textView.delegate = context.coordinator
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let textView = scrollView.documentView as! NSTextView
        // The text size setting changed.
        if textView.font?.pointSize != CGFloat(fontSize) {
            textView.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        }
        // Only replace the text when it really changed elsewhere (a file
        // reloaded from disk); otherwise typing would reset the cursor.
        if textView.string != text {
            textView.string = text
            // The old undo steps point into the replaced text; undoing them
            // would garble it. The text came from disk, so there is nothing
            // to undo back to. (The body has its own undo manager, so the
            // title field keeps its history.)
            context.coordinator.undoManager.removeAllActions()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    /// Passes every edit in the text view back to the SwiftUI binding.
    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        private let text: Binding<String>
        /// The body's own undo history, apart from the window's.
        let undoManager = UndoManager()

        init(text: Binding<String>) {
            self.text = text
        }

        func undoManager(for view: NSTextView) -> UndoManager? {
            undoManager
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text.wrappedValue = textView.string
        }
    }
}
