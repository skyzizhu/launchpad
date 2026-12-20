import Foundation

// Keep the existing service identity so established Dock permissions stay valid.
enum LauncherHelperConnection {
    static func connection() -> NSXPCConnection {
        let connection = NSXPCConnection(serviceName: "com.iashes.launchpad.DockBadgeReader")
        connection.remoteObjectInterface = NSXPCInterface(with: LauncherHelperProtocol.self)
        connection.setCodeSigningRequirement("anchor apple generic and identifier \"com.iashes.launchpad.DockBadgeReader\" and certificate leaf[subject.OU] = \"5X9FV29QBX\"")
        return connection
    }
}
