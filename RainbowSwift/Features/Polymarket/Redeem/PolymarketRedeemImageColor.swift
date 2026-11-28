// Port of src/features/polymarket/utils/getImageColors.ts
import SwiftUI
import UIKit

enum PolymarketRedeemImageColor {
  static func load(url: URL?) async -> PolymarketThemeColor? {
    let measured = if let url { await ImageColors.primary(url: url) } else { nil as UIColor? }
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    measured?.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    let hex = chill(red: Double(red), green: Double(green), blue: Double(blue))
    return PolymarketTeamColors.highContrastColor(hex)
  }

  static func card(url: URL?) async -> PolymarketThemeColor? {
    guard let url, let measured = await ImageColors.primary(url: url) else { return nil }
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    guard measured.getRed(&red, green: &green, blue: &blue, alpha: &alpha), alpha > 0.05 else { return nil }
    let hex = chill(red: Double(red), green: Double(green), blue: Double(blue))
    guard let rgb = UInt32(hex.dropFirst(), radix: 16) else { return nil }
    let r = Double((rgb >> 16) & 255) / 255, g = Double((rgb >> 8) & 255) / 255, b = Double(rgb & 255) / 255
    let high = max(r, g, b), low = min(r, g, b), lightness = (high + low) / 2
    let saturation = high == low ? 0 : (high - low) / (1 - abs(2 * lightness - 1))
    guard saturation >= 0.16, lightness >= 0.12, lightness <= 0.92 else { return nil }
    return PolymarketTeamColors.highContrastColor(hex)
  }

  private static func chill(red: Double, green: Double, blue: Double) -> String {
    var rgb = (red, green, blue)
    if rgb == (0, 0, 0) || rgb == (1, 1, 1) { return RColor.Polymarket.imageFallbackHex }
    func luminance(_ rgb: (Double, Double, Double)) -> Double {
      func linear(_ x: Double) -> Double { x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
      return 0.2126 * linear(rgb.0) + 0.7152 * linear(rgb.1) + 0.0722 * linear(rgb.2)
    }
    let background = luminance((0.2, 0.2, 0.2))
    while ((max(luminance(rgb), background) + 0.05) / (min(luminance(rgb), background) + 0.05) * 100).rounded() / 100 <= 2.5 {
      let color = UIColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
      var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
      color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
      let lightness = b * (1 - s / 2)
      let saturation = lightness == 0 || lightness == 1 ? 0 : (b - lightness) / min(lightness, 1 - lightness)
      let adjustedLightness = min(1, lightness + 0.02)
      let value = adjustedLightness + saturation * min(adjustedLightness, 1 - adjustedLightness)
      let adjusted = UIColor(hue: h, saturation: value == 0 ? 0 : 2 * (1 - adjustedLightness / value), brightness: value, alpha: 1)
      var r: CGFloat = 0, g: CGFloat = 0, bl: CGFloat = 0
      adjusted.getRed(&r, green: &g, blue: &bl, alpha: &a)
      rgb = saturate(Double(r), Double(g), Double(bl))
    }
    return String(format: "#%02x%02x%02x", Int((rgb.0 * 255).rounded()), Int((rgb.1 * 255).rounded()), Int((rgb.2 * 255).rounded()))
  }

  private static func saturate(_ red: Double, _ green: Double, _ blue: Double) -> (Double, Double, Double) {
    func linear(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
    func f(_ x: Double) -> Double { x > 0.008856452 ? pow(x, 1 / 3) : x / 0.12841855 + 0.137931034 }
    let r = linear(red), g = linear(green), b = linear(blue)
    let x = f((0.4124564*r + 0.3575761*g + 0.1804375*b) / 0.950470)
    let y = f(0.2126729*r + 0.7151522*g + 0.0721750*b)
    let z = f((0.0193339*r + 0.1191920*g + 0.9503041*b) / 1.088830)
    let l = max(0, 116*y - 16), a = 500*(x-y), bb = 200*(y-z), chroma = hypot(a, bb)
    let scale = chroma == 0 ? 0 : (chroma + 18 * 0.04) / chroma
    func xyz(_ t: Double) -> Double { t > 0.206896552 ? t*t*t : 0.12841855*(t-0.137931034) }
    func channel(_ n: Double) -> Double {
      let v = n <= 0.00304 ? 12.92*n : 1.055*pow(n, 1/2.4)-0.055
      return (min(1, max(0, v)) * 255).rounded() / 255
    }
    let yy = (l + 16) / 116, xx = 0.950470*xyz(yy+a*scale/500), zz = 1.088830*xyz(yy-bb*scale/200), yyy = xyz(yy)
    return (channel(3.2404542*xx-1.5371385*yyy-0.4985314*zz), channel(-0.969266*xx+1.8760108*yyy+0.041556*zz), channel(0.0556434*xx-0.2040259*yyy+1.0572252*zz))
  }
}
