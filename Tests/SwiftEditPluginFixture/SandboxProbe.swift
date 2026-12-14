import Darwin
import SwiftEditPluginProtocol

/// Reports whether the process can read the user's documents and open a TCP connection.
enum SandboxProbe {
    static func run(port: Int) -> PluginValue {
        let home = String(cString: getpwuid(getuid()).pointee.pw_dir)
        let folder = opendir(home + "/Documents")
        let documentsDenied = folder == nil && (errno == EPERM || errno == EACCES)
        if let folder { closedir(folder) }

        return [
            "documents": documentsDenied ? "denied" : "allowed",
            "network": connectionDenied(port: port) ? "denied" : "allowed",
        ]
    }

    private static func connectionDenied(port: Int) -> Bool {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(descriptor) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = UInt16(port).bigEndian
        let status = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return status != 0 && (errno == EPERM || errno == EACCES)
    }
}
