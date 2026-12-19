import Foundation
import IOKit

/// Watch the multitouch service, not generic Bluetooth connections. This also
/// catches a Magic Trackpad switching between its cable and Bluetooth.
@MainActor
final class TrackpadDeviceMonitor {
    private var port: IONotificationPortRef?
    private var notifications = [io_iterator_t]()

    var isMonitoring: Bool { port != nil }

    func start() {
        guard port == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)
        for name in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            let result = IOServiceAddMatchingNotification(
                port, name, IOServiceMatching("AppleMultitouchDevice"), { _, iterator in
                    guard TrackpadDeviceMonitor.drain(iterator) else { return }
                    Task { @MainActor in TrackpadGestureService.shared.deviceListChanged() }
                }, nil, &iterator)
            guard result == KERN_SUCCESS else { stop(); return }
            notifications.append(iterator)
            // The initial enumeration arms this iterator. The caller already
            // performs its own initial scan.
            _ = Self.drain(iterator)
        }
    }

    func stop() {
        for iterator in notifications { IOObjectRelease(iterator) }
        notifications.removeAll()
        if let port { IONotificationPortDestroy(port) }
        port = nil
    }

    nonisolated private static func drain(_ iterator: io_iterator_t) -> Bool {
        var changed = false
        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { return changed }
            IOObjectRelease(service)
            changed = true
        }
    }

    // Magic Mouse advertises the same multi-touch HID usage as a trackpad.
    // Identify mouse families by their driver preferences, not product names.
    static func mouseFamilies() -> Set<Int32> {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleMultitouchDevice"),
                                           &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var families = Set<Int32>()
        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { return families }
            defer { IOObjectRelease(service) }
            func property(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            guard let preferences = property("MultitouchPreferences") as? [String: Any],
                  preferences.keys.contains(where: { $0.hasPrefix("Mouse") }),
                  !preferences.keys.contains(where: { $0.hasPrefix("Trackpad") }),
                  let family = property("Family ID") as? NSNumber else { continue }
            families.insert(family.int32Value)
        }
    }
}
