import SwiftUI
import UIKit

/** The app's colours, the same as the Android res/values/colors.xml. All are 0xAARRGGBB. */
enum Palette {
    static let textPrimary: UInt32 = 0xFFF3_EFE6
    static let textSecondary: UInt32 = 0xB3F3_EFE6
    static let accent: UInt32 = 0xFFF4_A6B8
    static let accentDark: UInt32 = 0xFF3A_1F2A
    static let track: UInt32 = 0x33F3_EFE6
    /** The progress bar shifts from this calm blue to accent as the level fills. */
    static let progressStart: UInt32 = 0xFF93_B5EC
    static let boardPanel: UInt32 = 0xFF15_1A26
    static let settingsGroup: UInt32 = 0x12F3_EFE6
    static let settingsHairline: UInt32 = 0x1FF3_EFE6
    /** "Stop for now" on the level card: a calm blue beside the warm "Play a little more". */
    static let buttonStop: UInt32 = 0xFFA9_C2E8
    static let buttonStopText: UInt32 = 0xFF1D_2333
    static let sun: UInt32 = 0xFFF3_D27A

    /** Block colours, in Shapes.colors order: sakura, coral, sun, matcha, sea, sky, wisteria. */
    static let blocks: [UInt32] = [
        0xFFF4_A6B8, 0xFFF6_A57E, 0xFFF3_D27A, 0xFFA8_D5A2, 0xFF8C_CFD1, 0xFF93_B5EC, 0xFFB9_A3E3,
    ]

    static func blend(_ a: UInt32, _ b: UInt32, _ f: Double) -> UInt32 {
        func ch(_ shift: UInt32) -> UInt32 {
            let x = Double((a >> shift) & 0xFF)
            let y = Double((b >> shift) & 0xFF)
            return UInt32(min(max(Int(x + (y - x) * f + 0.5), 0), 255))
        }
        return (ch(24) << 24) | (ch(16) << 16) | (ch(8) << 8) | ch(0)
    }

    static func withAlpha(_ c: UInt32, _ alpha: Int) -> UInt32 {
        (UInt32(min(max(alpha, 0), 255)) << 24) | (c & 0x00FF_FFFF)
    }

    static let white: UInt32 = 0xFFFF_FFFF
    static let black: UInt32 = 0xFF00_0000
}

extension UIColor {
    convenience init(argb: UInt32) {
        self.init(
            red: CGFloat((argb >> 16) & 0xFF) / 255,
            green: CGFloat((argb >> 8) & 0xFF) / 255,
            blue: CGFloat(argb & 0xFF) / 255,
            alpha: CGFloat((argb >> 24) & 0xFF) / 255
        )
    }
}

extension Color {
    init(argb: UInt32) {
        self.init(uiColor: UIColor(argb: argb))
    }
}

extension CGColor {
    static func argb(_ c: UInt32) -> CGColor { UIColor(argb: c).cgColor }
}

/** The curves the Android app animates with. */
enum Ease {
    /** Android's OvershootInterpolator. */
    static func overshoot(_ t: Double, tension: Double = 2) -> Double {
        let x = t - 1
        return x * x * ((tension + 1) * x + tension) + 1
    }

    /** Android's DecelerateInterpolator. */
    static func decelerate(_ t: Double, factor: Double = 1) -> Double {
        1 - pow(1 - t, 2 * factor)
    }

    /** Android's AccelerateDecelerateInterpolator. */
    static func accelerateDecelerate(_ t: Double) -> Double {
        cos((t + 1) * Double.pi) / 2 + 0.5
    }
}

extension Font {
    /** The app's type: SF Rounded, which suits the soft blocks. */
    static func zen(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}
