import Foundation

enum TrashResult: Int {
    case moved, rejected, denied, failed, cancelled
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
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain {
            if ns.code == NSUserCancelledError { return false }
            if ns.code == NSFileWriteNoPermissionError || ns.code == NSFileReadNoPermissionError { return true }
        }
        if ns.domain == NSPOSIXErrorDomain, ns.code == Int(EPERM) || ns.code == Int(EACCES) { return true }
        guard let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError else { return false }
        return needsAccess(underlying)
    }
}
