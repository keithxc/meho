import Darwin
import Foundation
import NetworkExtension

enum UtunFD {
    private static let sysprotoControl: Int32 = 2
    private static let utunOptIfname: Int32 = 2

    /// Locate the kernel utun file descriptor owned by NEPacketTunnelFlow and return a dup()ed copy.
    static func duplicate(from packetFlow: NEPacketTunnelFlow) -> Int32? {
        if let kvcFD = packetFlow.value(forKeyPath: "socket.fileDescriptor") as? Int32, kvcFD > 0 {
            let copied = Darwin.dup(kvcFD)
            if copied > 0 {
                return copied
            }
        }
        if let scannedFD = scanOpenUtunFD() {
            let copied = Darwin.dup(scannedFD)
            if copied > 0 {
                return copied
            }
        }
        return nil
    }

    private static func scanOpenUtunFD() -> Int32? {
        var nameBuf = [CChar](repeating: 0, count: Int(IFNAMSIZ))
        for fd in Int32(3)..<Int32(1024) {
            var len = socklen_t(nameBuf.count)
            let rc = nameBuf.withUnsafeMutableBufferPointer { ptr -> Int32 in
                guard let base = ptr.baseAddress else { return -1 }
                return getsockopt(fd, sysprotoControl, utunOptIfname, base, &len)
            }
            if rc == 0 {
                let ifName = String(cString: nameBuf)
                if ifName.hasPrefix("utun") {
                    return fd
                }
            }
        }
        return nil
    }
}

enum ExtensionMemory {
    /// Physical memory footprint measured by iOS Jetsam (bytes).
    static func physFootprintBytes() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.stride / MemoryLayout<natural_t>.stride)
        let kerr: kern_return_t = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), intPtr, &count)
            }
        }
        guard kerr == KERN_SUCCESS else { return 0 }
        return info.phys_footprint
    }
}
