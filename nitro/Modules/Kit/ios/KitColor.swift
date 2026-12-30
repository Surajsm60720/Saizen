internal import NitroModules
internal import UIKit

enum KitColor {
  static func uiColor(_ rgba: Double) throws -> UIColor {
    guard let value = UInt32(exactly: rgba) else {
      throw RuntimeError("Invalid color \(rgba): expected an integer between 0 and 0xffffffff in 0xRRGGBBAA format.")
    }
    return UIColor(
      red: CGFloat((value >> 24) & 0xff) / 255,
      green: CGFloat((value >> 16) & 0xff) / 255,
      blue: CGFloat((value >> 8) & 0xff) / 255,
      alpha: CGFloat(value & 0xff) / 255
    )
  }

  static func packed(_ color: UIColor) -> Double {
    var r: CGFloat = 0
    var g: CGFloat = 0
    var b: CGFloat = 0
    var a: CGFloat = 0
    color.getRed(&r, green: &g, blue: &b, alpha: &a)
    let value =
      (UInt32(r * 255) << 24) |
      (UInt32(g * 255) << 16) |
      (UInt32(b * 255) << 8) |
      UInt32(a * 255)
    return Double(value)
  }
}
