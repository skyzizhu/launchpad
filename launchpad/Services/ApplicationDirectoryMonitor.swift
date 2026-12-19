import CoreServices
import Foundation

/// A root vnode catches immediate installs even if the sandbox denies an event
/// stream. FSEvents also sees nested suites and late writes inside .app bundles.
@MainActor
final class ApplicationDirectoryMonitor {
    private var watches: [DispatchSourceFileSystemObject] = []
    private var stream: FSEventStreamRef?
    private var pending: Task<Void, Never>?
    var onChange: (() -> Void)?

    private final class Callback {
        weak var owner: ApplicationDirectoryMonitor?
        init(_ owner: ApplicationDirectoryMonitor) { self.owner = owner }
    }

    func start(roots: [URL] = AppCatalogService.applicationSearchRootURLs()) {
        stop()
        guard !roots.isEmpty else { return }
        for url in roots {
            let fd = open(url.path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let watch = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd, eventMask: [.write, .delete, .rename, .extend], queue: .main
            )
            watch.setEventHandler { [weak self] in self?.scheduleChange() }
            watch.setCancelHandler { close(fd) }
            watches.append(watch)
            watch.resume()
        }

        let callback = Callback(self)
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(callback).toOpaque(),
            retain: { pointer in
                _ = Unmanaged<Callback>.fromOpaque(pointer!).retain()
                return pointer
            },
            release: { pointer in Unmanaged<Callback>.fromOpaque(pointer!).release() },
            copyDescription: nil
        )
        let created = withExtendedLifetime(callback) {
            FSEventStreamCreate(nil, { _, info, _, _, _, _ in
                guard let info else { return }
                let callback = Unmanaged<Callback>.fromOpaque(info).takeUnretainedValue()
                MainActor.assumeIsolated { callback.owner?.scheduleChange() }
            }, &context, roots.map(\.path) as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.2, FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer))
        }
        guard let created else { return }
        FSEventStreamSetDispatchQueue(created, .main)
        if FSEventStreamStart(created) {
            stream = created
        } else {
            FSEventStreamInvalidate(created)
            FSEventStreamRelease(created)
        }
    }

    func stop() {
        pending?.cancel()
        pending = nil
        watches.forEach { $0.cancel() }
        watches.removeAll()
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            self.stream = nil
        }
    }

    private func scheduleChange() {
        pending?.cancel()
        pending = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            self?.onChange?()
        }
    }

    isolated deinit { stop() }
}
