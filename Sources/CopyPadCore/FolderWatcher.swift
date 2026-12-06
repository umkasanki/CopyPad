import CoreServices
import Foundation

/// Calls `onChange` on the main thread soon after anything inside a folder
/// changes: files added, removed, renamed or edited in place. Uses FSEvents,
/// which also catches the "write a temp file, then swap it in" saves that
/// most editors do (SPEC 5.1).
final class FolderWatcher: @unchecked Sendable {
    // `stream` is only touched in init and deinit, so no locking is needed.
    private var stream: FSEventStreamRef?
    private let onChange: @MainActor @Sendable () -> Void

    init(folder: URL, onChange: @escaping @MainActor @Sendable () -> Void) {
        self.onChange = onChange

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            let watcher = Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue()
            // The stream is scheduled on the main queue (below).
            MainActor.assumeIsolated { watcher.onChange() }
        }
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer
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

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
