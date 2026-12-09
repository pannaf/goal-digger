import SwiftUI

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255,
                  opacity: alpha)
    }
}

extension View {
    /// Liquid Glass panel on iOS 26+, translucent material fallback otherwise.
    @ViewBuilder
    func glassPanel<S: Shape>(_ shape: S) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
    }
}

/// Modern athletic palette: near-black + one electric accent.
enum GD {
    static let bg       = Color(hex: 0x0A0A0B)
    static let surface  = Color(hex: 0x151517)
    static let surface2 = Color(hex: 0x1F1F23)
    static let volt     = Color(hex: 0xC6FF00)
    static let sub      = Color(hex: 0x8A8A8F)
}
