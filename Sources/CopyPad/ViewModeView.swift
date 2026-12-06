import CopyPadCore
import SwiftUI

/// View mode: the page as headings, notes and command rows. One click on a
/// command copies it (SPEC 4.3).
struct ViewModeView: View {
    let text: String

    /// What was copied last; it shows the "Copied" feedback for a second.
    @State private var copied: CopyTarget?
    /// Tells a newer copy from an older one, so an old timer does not hide
    /// the feedback of a newer copy.
    @State private var copyCount = 0

    /// Text size setting (SPEC 4.5).
    @AppStorage(SettingsKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(CommandParser.parse(text).enumerated()), id: \.offset) { index, block in
                    blockView(block, index: index)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, ContentView.pagePadding)
            .padding(.vertical, 16)
        }
    }

    @ViewBuilder
    private func blockView(_ block: Block, index: Int) -> some View {
        switch block {
        case .heading(let level, let pieces):
            Text(Self.headingText(pieces, level: level, textSize: textSize))
                .font(Self.headingFont(level: level, textSize: textSize))
                .padding(.top, 8)
        case .paragraph(let lines):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(lines.enumerated()), id: \.offset) { lineIndex, line in
                    InlineTextView(pieces: line, copied: copiedPiece(block: index, line: lineIndex)) { piece, text in
                        copy(text, as: .piece(block: index, line: lineIndex, piece: piece))
                    }
                }
            }
        case .code(let codeBlock):
            CodeBlockView(block: codeBlock, index: index, copied: copied, onCopy: copy)
        }
    }

    /// Headings grow with the text size; at the default 14 points they are
    /// 22, 17 and 15 points, the system's title sizes.
    private static func headingFont(level: Int, textSize: Double,
                                    design: Font.Design = .default) -> Font {
        switch level {
        case 1: .system(size: textSize + 8, weight: .bold, design: design)
        case 2: .system(size: textSize + 3, weight: .bold, design: design)
        default: .system(size: textSize + 1, weight: .semibold, design: design)
        }
    }

    /// Heading text; inline code is shown in monospace of the same size,
    /// without backticks.
    private static func headingText(_ pieces: [Inline], level: Int,
                                    textSize: Double) -> AttributedString {
        pieces.reduce(into: AttributedString()) { result, piece in
            switch piece {
            case .text(let text):
                result += AttributedString(text)
            case .code(let text):
                var code = AttributedString(text)
                code.font = headingFont(level: level, textSize: textSize, design: .monospaced)
                result += code
            }
        }
    }

    private func copiedPiece(block: Int, line: Int) -> Int? {
        if case .piece(block, line, let piece) = copied { piece } else { nil }
    }

    private func copy(_ text: String, as target: CopyTarget) {
        ClipboardService.copy(text)
        copyCount += 1
        let count = copyCount
        withAnimation(.easeOut(duration: 0.15)) { copied = target }
        Task {
            try? await Task.sleep(for: .seconds(1))
            if copyCount == count {
                withAnimation(.easeOut(duration: 0.3)) { copied = nil }
            }
        }
    }
}

/// Something that can be copied on the page.
enum CopyTarget: Hashable {
    case row(block: Int, row: Int)
    case block(Int)
    case piece(block: Int, line: Int, piece: Int)
}

/// A code block (SPEC 3.2, 4.3). A block of one command is just that row
/// with a copy icon; a longer block has a copy-all icon in its top-right
/// corner, level with the first row.
private struct CodeBlockView: View {
    let block: CodeBlock
    let index: Int
    let copied: CopyTarget?
    let onCopy: (String, CopyTarget) -> Void

    @AppStorage(SettingsKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        Group {
            if let command = singleCommand {
                CommandRowView(command: command, copied: copied == .block(index), showsCopyIcon: true) {
                    onCopy(command.text, .block(index))
                }
            } else {
                rows
                    .overlay(alignment: .topTrailing) {
                        // Hidden while the first row shows its own "Copied".
                        if copied != .row(block: index, row: visibleRows.first?.offset ?? 0),
                           !block.copyText.isEmpty {
                            copyBlockButton
                        }
                    }
            }
        }
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
    }

    /// The command when it is all the block holds (empty lines aside).
    private var singleCommand: Command? {
        let rows = block.rows.filter { $0 != .blank }
        if rows.count == 1, case .command(let command) = rows[0] { return command }
        return nil
    }

    /// The rows without empty lines at the start and end of the block, so
    /// the first row is always level with the copy icon. Each keeps its
    /// index in the block, which names it in `CopyTarget`.
    private var visibleRows: [(offset: Int, element: CodeRow)] {
        let rows = Array(block.rows.enumerated())
        guard let first = rows.firstIndex(where: { $0.element != .blank }),
              let last = rows.lastIndex(where: { $0.element != .blank }) else { return [] }
        return Array(rows[first...last])
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(visibleRows, id: \.offset) { rowIndex, row in
                switch row {
                case .command(let command):
                    CommandRowView(command: command, copied: copied == .row(block: index, row: rowIndex)) {
                        onCopy(command.text, .row(block: index, row: rowIndex))
                    }
                case .comment(let text):
                    Text(text)
                        .font(.system(size: textSize, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 16) // lines up with the command text
                        .padding(.trailing, CommandRowView.trailingRoom)
                        .padding(.vertical, 4)
                case .blank:
                    Color.clear.frame(height: 8)
                }
            }
        }
    }

    /// Copies every command of the block. Borderless, like the icon of a
    /// one-command block, and as tall as a row, so it sits level with the
    /// first row.
    private var copyBlockButton: some View {
        let blockCopied = copied == .block(index)
        return Button {
            onCopy(block.copyText, .block(index))
        } label: {
            // An invisible row-sized line gives the button a row's height.
            Text(" ")
                .font(.system(size: textSize, design: .monospaced))
                .padding(.vertical, 7)
                .hidden()
                .frame(minWidth: 44)
                .overlay(alignment: .trailing) {
                    if blockCopied {
                        Label("Copied", systemImage: "checkmark")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.primary) // white in dark mode, like the commands
                            .fixedSize()
                    } else {
                        Image(systemName: "doc.on.doc")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.trailing, 16) // same place as the icon of a one-command block
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Copy all commands of this block")
        .accessibilityLabel("Copy block")
    }
}

/// One command: the whole row is the click target (SPEC 4.3). Also used by
/// the search results.
struct CommandRowView: View {
    let command: Command
    let copied: Bool
    /// Show a copy icon at the right end (a block of one command).
    var showsCopyIcon = false
    let onCopy: () -> Void

    @State private var hovering = false
    @AppStorage(SettingsKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        Button(action: onCopy) {
            HStack(alignment: .firstTextBaseline, spacing: 24) {
                Text(command.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                if let comment = command.comment {
                    Text(comment)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .help(comment)
                }
                Spacer(minLength: 0)
            }
            .font(.system(size: textSize, design: .monospaced))
            .padding(.leading, 12)
            // Room for "Copied" at the right end, so it never covers the text.
            .padding(.trailing, Self.trailingRoom)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            // An overlay takes no space, so the row keeps its size when
            // "Copied" appears.
            .overlay(alignment: .trailing) {
                trailingMark.padding(.trailing, 12)
            }
            .background(RoundedRectangle(cornerRadius: 6).fill(background))
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(command.text)
        .accessibilityHint("Copies the command")
    }

    static let trailingRoom: CGFloat = 96

    /// "Copied" after a click; the copy icon in a block of one command.
    @ViewBuilder
    private var trailingMark: some View {
        if copied {
            Label("Copied", systemImage: "checkmark")
                .font(.callout.weight(.medium))
                .foregroundStyle(.primary) // white in dark mode, like the commands
                .transition(.opacity)
        } else if showsCopyIcon {
            Image(systemName: "doc.on.doc")
                .font(.callout.weight(.medium))
                .foregroundStyle(hovering ? .primary : .secondary)
        }
    }

    private var background: Color {
        if copied { return .primary.opacity(0.14) }
        return hovering ? .primary.opacity(0.07) : .clear
    }
}

/// A line of plain text with inline `code` chips; a click on a chip copies
/// it. Chips are links inside one Text, so long lines wrap naturally.
private struct InlineTextView: View {
    let pieces: [Inline]
    /// Index of the chip that was just copied.
    let copied: Int?
    let onCopy: (Int, String) -> Void

    @AppStorage(SettingsKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        Text(attributed)
            .font(.system(size: textSize))
            .foregroundStyle(.secondary)
            .tint(.primary)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { url in
                if let index = Int(url.host() ?? ""), case .code(let text) = pieces[index] {
                    onCopy(index, text)
                }
                return .handled
            })
    }

    private var attributed: AttributedString {
        var result = AttributedString()
        for (index, piece) in pieces.enumerated() {
            switch piece {
            case .text(let text):
                result += AttributedString(text)
            case .code(let text):
                // Thin spaces give the chip a little room inside its background.
                var chip = AttributedString("\u{2009}\(text)\u{2009}")
                chip.font = .system(size: textSize - 1, design: .monospaced)
                chip.backgroundColor = copied == index ? .primary.opacity(0.25) : .primary.opacity(0.1)
                chip.link = URL(string: "copypad-copy://\(index)")
                result += chip
            }
        }
        return result
    }
}
