import Foundation
import AppKit

struct AppProcess: Identifiable {
    let id: Int32
    let name: String
    let icon: NSImage
    let cpuPercent: Double
    let memoryBytes: UInt64

    var memoryFormatted: String {
        let mb = Double(memoryBytes) / (1024.0 * 1024.0)
        if mb >= 1024 {
            let gb = mb / 1024.0
            return String(format: "%.1f GB", gb)
        } else {
            return String(format: "%.0f MB", mb)
        }
    }
}
