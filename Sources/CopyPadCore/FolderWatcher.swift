import CoreServices
import Foundation

/// Calls `onChange` on the main thread soon after a page in a folder
/// changes: `.md` files added, removed, renamed or edited in place. Uses
/// FSEvents, which also catches the "write a temp file, then swap it in"
/// saves that most editors do (SPEC 5.1). Changes elsewhere in the folder
/// tree (`.git`, subfolders, other files) are ignored, so a `git pull` or an
/// iCloud sync does not make the app re-read every page again and again.
final class FolderWatcher: @unchecked Sendable {
    // `stream` is only touched in init and deinit, so no locking is needed.
    private var stream: FSEventStreamRef?
    private let onChange: @MainActor @Sendable () -> Void
    /// The folder's path in the form `samePath` compares.
    private let folderPath: String

    init(folder: URL, onChange: @escaping @MainActor @Sendable () -> Void) {
        self.onChange = onChange
        folderPath = folder.resolvingSymlinksInPath().path(percentEncoded: false)

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let watcher = Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue()
            let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
            let relevant = (0..<count).contains { index in
                watcher.isRelevant(path: index < paths.count ? paths[index] : nil, flags: flags[index])
            }
            guard relevant else { return }
            // The stream is scheduled on the main queue (below).
            MainActor.assumeIsolated { watcher.onChange() }
        }
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer
                | kFSEventStreamCreateFlagUseCFTypes
                // Also report the folder itself being moved or deleted.
                | kFSEventStreamCreateFlagWatchRoot
        )
        stream = FSEventStreamCreate(
            nil, callback, &context, [folder.path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.2, // seconds to group bursts of events into one call
            flags
        )
        if let stream {
            FSEventStreamSetDispatchQueue(stream, .main)
            FSEventStreamStart(stream)
        }
    }

    /// A page file directly in the folder, or an event that asks for a full
    /// rescan (events were dropped, or the folder itself moved).
    private func isRelevant(path: String?, flags: FSEventStreamEventFlags) -> Bool {
        let rescan = FSEventStreamEventFlags(
            kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagUserDropped
                | kFSEventStreamEventFlagKernelDropped | kFSEventStreamEventFlagRootChanged)
        if flags & rescan != 0 { return true }
        guard let path else { return true }
        // The folder itself changed (renamed, deleted, re-created).
        if Self.samePath(path, folderPath) { return true }
        let url = URL(fileURLWithPath: path)
        let parent = url.deletingLastPathComponent().path(percentEncoded: false)
        let name = url.lastPathComponent
        return Self.samePath(parent, folderPath)
            && !name.hasPrefix(".") && name.lowercased().hasSuffix(".md")
    }

    /// Paths compared without a trailing slash and without the `/private`
    /// that FSEvents puts in front of `/tmp`, `/var` and `/etc` (resolving
    /// symlinks removes it instead). Letter case is ignored, as the default
    /// macOS file system does.
    static func samePath(_ a: String, _ b: String) -> Bool {
        func normalized(_ path: String) -> String {
            var path = path.lowercased()
            if path.count > 1, path.hasSuffix("/") { path.removeLast() }
            if path.hasPrefix("/private/") { path.removeFirst("/private".count) }
            return path
        }
        return normalized(a) == normalized(b)
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
