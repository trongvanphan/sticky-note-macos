import CoreServices
import Foundation

/// Tells when something in a folder changed, by another process than this one. Also when the folder itself comes or goes.
final class FolderWatch: Sendable {
    private final class Handler: Sendable {
        let action: @MainActor @Sendable () -> Void
        init(_ action: @escaping @MainActor @Sendable () -> Void) { self.action = action }
    }
    nonisolated(unsafe) private let stream: FSEventStreamRef

    /// `nil` when macOS cannot watch it. `action` runs on the main thread, at most once in half a second.
    @MainActor init?(_ folder: URL, _ action: @escaping @MainActor @Sendable () -> Void) {
        let handler = Handler(action)
        // The stream keeps the handler until it is released, so an event that is already on its way finds it.
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(handler).toOpaque(),
            retain: { info in info.map { UnsafeRawPointer(Unmanaged<Handler>.fromOpaque($0).retain().toOpaque()) } },
            release: { info in info.map { Unmanaged<Handler>.fromOpaque($0).release() } }, copyDescription: nil)
        let flags = kFSEventStreamCreateFlagIgnoreSelf | kFSEventStreamCreateFlagWatchRoot | kFSEventStreamCreateFlagNoDefer
        guard let stream = FSEventStreamCreate(nil, { _, info, _, _, _, _ in
            guard let info else { return }
            let handler = Unmanaged<Handler>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { handler.action() }
        }, &context, [folder.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5, FSEventStreamCreateFlags(flags))
        else { return nil }
        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    deinit {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
