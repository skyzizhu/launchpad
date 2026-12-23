import Foundation

enum TrashResult: Int {
    case moved, rejected, denied, failed, cancelled, inUse, readOnly, unavailable, automationDenied

    // Only a failed local recycle may be handed to Finder. Never retry
    // cancellation, an unsafe target, or an already completed operation.
    var canRequestFinder: Bool { self == .denied || self == .failed }

    /// Finder can wrap a Cocoa, POSIX or Apple Event error in an operation error.
    static func failure(_ error: Error) -> Self {
        var current: NSError? = error as NSError
        var result = Self.failed
        for _ in 0..<8 {
            guard let cause = current else { break }
            switch (cause.domain, cause.code) {
            case (NSCocoaErrorDomain, NSUserCancelledError), (NSOSStatusErrorDomain, -128),
                 (NSPOSIXErrorDomain, Int(ECANCELED)):
                return .cancelled
            case (NSCocoaErrorDomain, NSFileWriteNoPermissionError),
                 (NSCocoaErrorDomain, NSFileReadNoPermissionError),
                 (NSPOSIXErrorDomain, Int(EPERM)), (NSPOSIXErrorDomain, Int(EACCES)),
                 (NSOSStatusErrorDomain, -54):
                if result == .failed { result = .denied }
            case (NSCocoaErrorDomain, NSFileWriteVolumeReadOnlyError), (NSPOSIXErrorDomain, Int(EROFS)):
                result = .readOnly
            case (NSPOSIXErrorDomain, Int(EBUSY)), (NSOSStatusErrorDomain, -47):
                result = .inUse
            default: break
            }
            current = cause.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return result
    }

    static func recycleResult(for source: URL, destinations: [URL: URL], error: Error?) -> Self {
        // A missing entry indicates failure even if Finder supplied no error.
        if destinations.keys.contains(where: { $0.standardizedFileURL.path == source.standardizedFileURL.path }) {
            return .moved
        }
        return error.map(failure) ?? .failed
    }
}

/// Snapshot the bundle before presenting confirmation. Neither the path nor
/// the bundle identifier alone can distinguish an update at the same URL.
struct TrashTarget: Codable, Equatable {
    let path: String
    let identifier: String
    let device: UInt64
    let inode: UInt64

    var url: URL { URL(filePath: path, directoryHint: .isDirectory) }

    init?(url: URL, identifier: String) {
        guard url.isFileURL, url.pathExtension.lowercased() == "app",
              !url.path.hasPrefix("/System/"), url.path != "/Applications/Safari.app",
              identifier != "com.apple.Safari", identifier != "com.iashes.launchpad",
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeDirectory,
              let device = attributes[.systemNumber] as? NSNumber,
              let inode = attributes[.systemFileNumber] as? NSNumber else { return nil }
        path = url.standardizedFileURL.path
        self.identifier = identifier
        self.device = device.uint64Value
        self.inode = inode.uint64Value
    }

    func matches(_ candidate: URL) -> Bool {
        TrashTarget(url: candidate, identifier: identifier) == self
    }

    /// The service constructs its own allowlist. Neither the application roots
    /// nor an alternate operation can be supplied over XPC.
    func validatedURL(in roots: [URL]) -> URL? {
        let candidate = url
        guard candidate.standardizedFileURL.path == path,
              candidate.resolvingSymlinksInPath().path == path,
              roots.contains(where: { path.hasPrefix($0.standardizedFileURL.path + "/") }),
              !candidate.deletingLastPathComponent().pathComponents.contains(where: {
                  $0.lowercased().hasSuffix(".app")
              }),
              let bundle = Bundle(url: candidate),
              (bundle.bundleIdentifier ?? "") == identifier,
              let executable = bundle.executableURL,
              executable.standardizedFileURL.path.hasPrefix(path + "/"),
              FileManager.default.isExecutableFile(atPath: executable.path),
              matches(candidate) else { return nil }
        return candidate
    }

    static func needsAccess(_ error: Error) -> Bool {
        TrashResult.failure(error) == .denied
    }
}
