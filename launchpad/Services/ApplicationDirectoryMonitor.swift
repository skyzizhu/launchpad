//
//  ApplicationDirectoryMonitor.swift
//  OrbitPad
//
//  Watches common macOS application directories so OrbitPad can rescan soon
//  after apps are installed, removed, or moved.
//

import Foundation

final class ApplicationDirectoryMonitor {
    private struct Watch {
        let descriptor: CInt
        let source: DispatchSourceFileSystemObject
    }

    private let queue = DispatchQueue(label: "com.iashes.orbitpad.app-directory-monitor")
    private var watches: [Watch] = []
    private var pendingWorkItem: DispatchWorkItem?
    var onChange: (() -> Void)?

    func start() {
        stop()
        for url in Self.watchURLs() where FileManager.default.fileExists(atPath: url.path) {
            let descriptor = open(url.path, O_EVTONLY)
            guard descriptor >= 0 else { continue }

            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: descriptor,
                eventMask: [.write, .delete, .rename, .extend, .attrib],
                queue: queue
            )
            source.setEventHandler { [weak self] in
                self?.scheduleChange()
            }
            source.setCancelHandler {
                close(descriptor)
            }
            watches.append(Watch(descriptor: descriptor, source: source))
            source.resume()
        }
    }

    func stop() {
        pendingWorkItem?.cancel()
        pendingWorkItem = nil
        watches.forEach { $0.source.cancel() }
        watches.removeAll()
    }

    private func scheduleChange() {
        pendingWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            DispatchQueue.main.async {
                self?.onChange?()
            }
        }
        pendingWorkItem = work
        queue.asyncAfter(deadline: .now() + 0.7, execute: work)
    }

    private static func watchURLs() -> [URL] {
        var urls = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications/Utilities", isDirectory: true),
        ]
        urls.append(
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Applications", isDirectory: true)
        )
        return urls
    }

    deinit {
        stop()
    }
}
