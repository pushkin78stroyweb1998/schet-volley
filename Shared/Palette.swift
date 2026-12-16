import SwiftUI

extension Color {
  init(rgb n: Int) {
    self.init(
      .sRGB, red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255,
      blue: Double(n & 255) / 255, opacity: 1)
  }
}
struct Palette {
  let name: String, dark: Bool, base: Int, panel: Int, ink: Int, a: Int, b: Int
  static let all = [
    Palette(
      name: "Паркет", dark: true, base: 0x0F1218, panel: 0x1B2029, ink: 0xF3F5F8, a: 0xFF7A1A,
      b: 0x3B8BFF),
    Palette(
      name: "Пляж", dark: false, base: 0xF6EFE3, panel: 0xFFFBF4, ink: 0x2A2420, a: 0xCF461E,
      b: 0x087889),
    Palette(
      name: "Ночь", dark: true, base: 0, panel: 0x18181D, ink: 0xFFFFFF, a: 0xC6FF3D, b: 0xFF3DCB),
    Palette(
      name: "Светлая", dark: false, base: 0xF2F4F8, panel: 0xFFFFFF, ink: 0x0F172A, a: 0xCE313B,
      b: 0x2563EB),
    Palette(
      name: "Сборная", dark: true, base: 0x0A1B3D, panel: 0x132A56, ink: 0xF5F8FF, a: 0xFF4757,
      b: 0xF5F7FA),
  ]
  static let extras = [
    0xFF7A1A, 0x3B8BFF, 0xC6FF3D, 0xFF3DCB, 0xCE313B, 0x087889, 0xFFFFFF, 0xFFCC00,
  ]
  var bg: Color { Color(rgb: base) }
  var card: Color { Color(rgb: panel) }
  var fg: Color { Color(rgb: ink) }
  func shade(_ i: Int, _ custom: Int = -1) -> Int {
    Self.extras.indices.contains(custom) ? Self.extras[custom] : (i == 0 ? a : b)
  }
  static func text(_ color: Int) -> Color {
    func value(_ n: Int) -> Double {
      let x = Double(n & 255) / 255
      return x < 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * value(color >> 16) + 0.7152 * value(color >> 8) + 0.0722 * value(color) > 0.179
      ? .black : .white
  }
}
