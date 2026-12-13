import Foundation

/// An sRGB colour as six uppercase hex digits ("1A2B3C"), or with a leading "#" (`hash`).
/// Each channel is rounded to the nearest byte; `clamped` first holds it to 0...1.
enum HexColour {
    static func string(red: Double, green: Double, blue: Double, hash: Bool = false, clamped: Bool = true) -> String {
        func byte(_ value: Double) -> Int { Int(((clamped ? min(1, max(0, value)) : value) * 255).rounded()) }
        return String(format: hash ? "#%02X%02X%02X" : "%02X%02X%02X", byte(red), byte(green), byte(blue))
    }
}
