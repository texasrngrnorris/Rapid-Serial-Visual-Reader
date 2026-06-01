//  ColorHex.swift
//  ReadSVP
//  Created by Alex Boris on 2/22/26.
import SwiftUI

extension Color {
    init?(hexRGBA: String) {
        var s = hexRGBA.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 8, let value = UInt32(s, radix: 16) else { return nil }

        let r = Double((value >> 24) & 0xFF) / 255.0
        let g = Double((value >> 16) & 0xFF) / 255.0
        let b = Double((value >> 8) & 0xFF) / 255.0
        let a = Double(value & 0xFF) / 255.0

        self = Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    func hexRGBAString() -> String? {
        let uiColor = UIColor(self)

        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0

        guard uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }

        let ri = UInt32((r * 255.0).rounded())
        let gi = UInt32((g * 255.0).rounded())
        let bi = UInt32((b * 255.0).rounded())
        let ai = UInt32((a * 255.0).rounded())

        let combined = (ri << 24) | (gi << 16) | (bi << 8) | ai
        return String(format: "#%08X", combined)
    }
}
