import SwiftUI

// Shared by the app and its widgets (both targets compile this folder).

/// A color stored the Android way: 0xAARRGGBB. Keeping this format makes backups compatible.
typealias ARGB = UInt32

extension Color {
    nonisolated init(argb: ARGB) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xFF) / 255.0,
            green: Double((argb >> 8) & 0xFF) / 255.0,
            blue: Double(argb & 0xFF) / 255.0,
            opacity: Double((argb >> 24) & 0xFF) / 255.0
        )
    }
}
