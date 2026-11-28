import Foundation
import SwiftUI
import UIKit
import WalletCore

// Port of useColorForAsset and the patched react-native-palette-full 1.2.0 iOS implementation.
enum AssetColor {
  static func dominantColor(imageURL: URL) async -> Color? {
    await dominantColor(url: imageURL)?.color
  }

  static func dominantColor(imageData: Data) -> Color? {
    dominantRGB(imageData: imageData)?.color
  }

  /// usePersistentDominantColorFromImage.ts:16-38: the measured hex persists (MMKV id DOMINANT_COLOR) keyed by the
  /// unsigned image URL and is read back before measuring; `measuredURL` is the imgix-signed variant that gets fetched.
  static func persistentDominantColor(imageURL: URL, measuredURL: URL? = nil) async -> Color? {
    await persistentRGB(imageURL: imageURL, measuredURL: measuredURL)?.color
  }

  private static let persistentColors = UserDefaults(suiteName: "dominant-color-palette") ?? .standard

  private static func persistentRGB(imageURL: URL, measuredURL: URL? = nil) async -> RGB? {
    let key = imageURL.absoluteString
    if let hex = persistentColors.string(forKey: key), let cached = RGB(hex: hex) { return cached }
    guard let measured = await dominantColor(url: measuredURL ?? imageURL)?.rounded else { return nil }
    persistentColors.set(measured.hex, forKey: key)
    return measured
  }

  static func color(for asset: WalletAsset, fallbackColor: String? = nil, forceETHColor: Bool = false, isDark: Bool) async -> Color {
    await rgb(for: asset, fallbackColor: fallbackColor, forceETHColor: forceETHColor, isDark: isDark).color
  }

  /// GasSpeedButton.tsx:179,489 and useColorForAsset.ts:42-67.
  static func gasChillColor(for asset: WalletAsset?, nftImageURL: URL? = nil, fallbackColor: String? = nil, isDark: Bool) async -> Color {
    let nftFallback: String?
    if let nftImageURL {
      nftFallback = await persistentRGB(imageURL: nftImageURL)?.hex
    } else {
      nftFallback = nil
    }
    let fallback = nftFallback ?? fallbackColor
    return await rgb(for: asset, fallbackColor: fallback, forceETHColor: true, isDark: isDark)
      .chilled(background: RGB(0, 0, 0)).color
  }

  private static func rgb(for asset: WalletAsset?, fallbackColor: String?, forceETHColor: Bool, isDark: Bool) async -> RGB {
    let address = asset?.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
    func adjusted(_ color: RGB) -> RGB { isDark ? color.darkAdjusted : color.lightAdjusted }
    if address == "eth" {
      let color = isDark ? (forceETHColor ? RGB(31, 135, 255) : RGB(37, 41, 46).brightened()) : RGB(37, 41, 46)
      return adjusted(color)
    }
    if let primary = asset?.primaryColor.flatMap(RGB.init(hex:)) {
      return adjusted(primary)
    }
    if let url = asset?.iconURL, let imageColor = await persistentRGB(imageURL: url) {
      return adjusted(imageColor)
    }
    if let fallback = fallbackColor.flatMap(RGB.init(hex:)) {
      return adjusted(fallback)
    }
    if address.isEmpty { return adjusted(isDark ? RGB(224, 232, 255) : RGB(60, 66, 82)) }
    return adjusted(RGB(hex: avatarColors[index(for: address)])!)
  }

  private static let avatarColors = [
    "#FC5C54", "#FFD95A", "#E95D72", "#6A87C8", "#5FD0F3", "#75C06B", "#FFDD86", "#5FC6D4",
    "#FF949A", "#FF8024", "#9BA1A4", "#EC66FF", "#FF8CBC", "#FF9A23", "#C5DADB", "#A8CE63",
    "#71ABFF", "#FFE279", "#B6B1B6", "#FF6780", "#A575FF", "#4D82FF", "#FFB35A"
  ]

  private static func index(for address: String) -> Int {
    guard !address.isEmpty else { return 0 }
    let tail: String
    if address.hasPrefix("0x"), address.dropFirst(2).allSatisfy({ $0.isHexDigit }) {
      tail = String(address.dropFirst(2).suffix(8))
    } else {
      tail = Hash.keccak256(data: Data(address.utf8)).suffix(4).map { String(format: "%02x", $0) }.joined()
    }
    return Int(UInt32(tail, radix: 16) ?? 0) % avatarColors.count
  }

  private static func dominantColor(url: URL) async -> RGB? {
    if url.isFileURL {
      guard let data = try? Data(contentsOf: url) else { return nil }
      return dominantRGB(imageData: data)
    }
    guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
    return dominantRGB(imageData: data)
  }

  private static func dominantRGB(imageData: Data) -> RGB? {
    guard let image = UIImage(data: imageData) else { return nil }
    let decoded: UIImage
    if imageData.starts(with: [0xff, 0xd8, 0xff]) {
      decoded = image.preparingForDisplay() ?? image
    } else {
      let format = UIGraphicsImageRendererFormat.preferred()
      let alpha = image.cgImage?.alphaInfo
      format.opaque = alpha == .none || alpha == .noneSkipFirst || alpha == .noneSkipLast
      format.scale = image.scale
      decoded = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
        image.draw(in: CGRect(origin: .zero, size: image.size))
      }
    }
    guard let cgImage = decoded.cgImage, let swatches = Palette.swatches(cgImage) else { return nil }
    let vibrant = swatches[0]
    // Rainbow's patch writes dark-muted to the vibrantLight key after light-vibrant.
    let lightVibrant = swatches[5] ?? swatches[2]
    let fallback = swatches[1] ?? lightVibrant ?? swatches[3] ?? swatches[4]
    guard let chosen = vibrant ?? fallback else { return nil }
    if let vibrant {
      let chill = vibrant.chilled()
      if vibrant.deltaE(chill) < 13 { return chill }
      if let fallback, fallback != vibrant {
        let chilledFallback = fallback.chilled()
        if chilledFallback == fallback { return chilledFallback }
      }
      return chill
    }
    return chosen.chilled()
  }
}

private struct RGB: Equatable {
  var r: Double
  var g: Double
  var b: Double

  init(_ r: Double, _ g: Double, _ b: Double) {
    self.r = min(255, max(0, r)); self.g = min(255, max(0, g)); self.b = min(255, max(0, b))
  }

  init?(hex: String) {
    let text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    guard text.hasPrefix("#") else { return nil }
    let digits = String(text.dropFirst())
    guard [3, 4, 6, 8].contains(digits.count), let value = UInt64(digits, radix: 16) else { return nil }
    if digits.count <= 4 {
      let n = digits.count == 4 ? value >> 4 : value
      self.init(Double((n >> 8) & 15) * 17, Double((n >> 4) & 15) * 17, Double(n & 15) * 17)
    } else {
      let n = digits.count == 8 ? value >> 8 : value
      self.init(Double((n >> 16) & 255), Double((n >> 8) & 255), Double(n & 255))
    }
  }

  /// getDominantColor returns a hex string that RN renders in its default Display P3 space.
  var color: Color { Color(rnRed: r, green: g, blue: b) }
  var rounded: RGB { RGB(r.rounded(), g.rounded(), b.rounded()) }
  var hex: String { String(format: "#%02x%02x%02x", Int(r.rounded()), Int(g.rounded()), Int(b.rounded())) }
  var luminance: Double {
    func linear(_ n: Double) -> Double { let x = n / 255; return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
  }
  func contrast(_ other: RGB) -> Double {
    let a = luminance, b = other.luminance
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)
  }
  var darkAdjusted: RGB {
    contrast(RGB(18, 19, 26)) < 1.5 || luminance < 0.11 ? brightened() : self
  }
  var lightAdjusted: RGB {
    let contrast = 1.05 / (luminance + 0.05)
    guard contrast < 2.125 else { return self }
    let (l, a, b) = lab
    let reduction = min(28, max(0, (2.125 - contrast) * (hypot(a, b) < 8 ? 32 : 24)))
    return RGB.fromLab(l - reduction, a, b).rounded
  }
  func brightened() -> RGB {
    let lab = lab
    return RGB.fromLab(lab.0 + 36, lab.1, lab.2).saturated(0.3).rounded
  }
  func saturated(_ amount: Double) -> RGB {
    let (l, a, b) = lab
    let c = hypot(a, b)
    guard c > 0 else { return RGB.fromLab(l, 0, 0) }
    let scale = max(0, c + 18 * amount) / c
    return RGB.fromLab(l, a * scale, b * scale)
  }
  var lab: (Double, Double, Double) {
    func linear(_ n: Double) -> Double { let x = n / 255; return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
    func f(_ n: Double) -> Double { n > 0.008856452 ? pow(n, 1 / 3) : n / 0.12841855 + 0.137931034 }
    let r = linear(r), g = linear(g), b = linear(b)
    let x = f((0.4124564*r + 0.3575761*g + 0.1804375*b) / 0.950470)
    let y = f(0.2126729*r + 0.7151522*g + 0.0721750*b)
    let z = f((0.0193339*r + 0.1191920*g + 0.9503041*b) / 1.088830)
    return (max(0, 116*y - 16), 500*(x-y), 200*(y-z))
  }
  static func fromLab(_ l: Double, _ a: Double, _ b: Double) -> RGB {
    func xyz(_ t: Double) -> Double { t > 0.206896552 ? t*t*t : 0.12841855*(t-0.137931034) }
    func rgb(_ n: Double) -> Double { 255 * (n <= 0.00304 ? 12.92*n : 1.055*pow(n, 1/2.4)-0.055) }
    let y = (l+16)/116, x = 0.950470*xyz(y+a/500), z = 1.088830*xyz(y-b/200), yy = xyz(y)
    return RGB(rgb(3.2404542*x-1.5371385*yy-0.4985314*z), rgb(-0.969266*x+1.8760108*yy+0.041556*z), rgb(0.0556434*x-0.2040259*yy+1.0572252*z))
  }
  var hsl: (Double, Double, Double) {
    let r = r/255, g = g/255, b = b/255, hi = max(r,g,b), lo = min(r,g,b), d = hi-lo, l = (hi+lo)/2
    guard d != 0 else { return (0, 0, l) }
    let s = d / (1-abs(2*l-1))
    var h = hi == r ? (g-b)/d : hi == g ? (b-r)/d+2 : (r-g)/d+4
    h = (h*60).truncatingRemainder(dividingBy: 360); if h < 0 { h += 360 }
    return (h,s,l)
  }
  static func fromHSL(_ h: Double, _ s: Double, _ l: Double) -> RGB {
    let l = min(1,max(0,l)), c = (1-abs(2*l-1))*s, x = c*(1-abs((h/60).truncatingRemainder(dividingBy: 2)-1)), m = l-c/2
    let v: (Double,Double,Double)
    switch h { case ..<60: v = (c,x,0); case ..<120: v = (x,c,0); case ..<180: v = (0,c,x); case ..<240: v = (0,x,c); case ..<300: v = (x,0,c); default: v = (c,0,x) }
    return RGB((v.0+m)*255,(v.1+m)*255,(v.2+m)*255)
  }
  func chilled(background: RGB = RGB(51,51,51)) -> RGB {
    if rounded == RGB(0,0,0) || rounded == RGB(255,255,255) { return RGB(82,91,102) }
    var result = self
    while (result.contrast(background)*100).rounded()/100 <= 2.5 {
      let (h,s,l) = result.hsl
      result = RGB.fromHSL(h,s,l+0.02).saturated(0.04).rounded
    }
    return result
  }
  func deltaE(_ other: RGB) -> Double {
    let (l1,a1,b1) = lab, (l2,a2,b2) = other.lab
    let c1 = hypot(a1,b1), c2 = hypot(a2,b2)
    let sl = l1 < 16 ? 0.511 : 0.040975*l1/(1+0.01765*l1)
    let sc = 0.0638*c1/(1+0.0131*c1)+0.638
    var h = c1 < 0.000001 ? 0 : atan2(b1,a1)*180 / .pi
    if h < 0 { h += 360 }
    let t = (164...345).contains(h) ? 0.56+abs(0.2*cos(.pi*(h+168)/180)) : 0.36+abs(0.4*cos(.pi*(h+35)/180))
    let c4 = pow(c1,4), f = sqrt(c4/(c4+1900)), sh = sc*(f*t+1-f)
    let dl = (l1-l2)/sl, dc = (c1-c2)/sc, da = a1-a2, db = b1-b2
    return sqrt(dl*dl+dc*dc+(da*da+db*db-(c1-c2)*(c1-c2))/(sh*sh))
  }
}

private enum Palette {
  private struct Box {
    var colors: [Int]
    var population: Int
    var volume: Int
    var dimension: Int
    init(_ colors: [Int], _ hist: [Int]) {
      self.colors = colors
      population = colors.reduce(0) { $0 + hist[$1] }
      let channels = (0..<3).map { shift in colors.map { ($0 >> (shift*5)) & 31 } }
      let lengths = channels.map { ($0.max() ?? 0) - ($0.min() ?? 0) }
      volume = lengths.reduce(1) { $0 * ($1+1) }
      dimension = lengths[2] >= lengths[1] && lengths[2] >= lengths[0] ? 2 : lengths[1] >= lengths[0] ? 1 : 0
    }
    func split(_ hist: [Int]) -> (Box, Box)? {
      guard colors.count > 1 else { return nil }
      func key(_ n: Int) -> Int {
        let r = n >> 10, g = (n >> 5) & 31, b = n & 31
        return dimension == 2 ? n : dimension == 1 ? (g << 10 | r << 5 | b) : (b << 10 | g << 5 | r)
      }
      let sorted = colors.sorted { key($0) < key($1) }
      var count = 0, point = 0
      for (i, color) in sorted.enumerated() { count += hist[color]; if count >= population/2 { point = i; break } }
      guard point + 1 < sorted.count else { return nil }
      return (Box(Array(sorted[...point]), hist), Box(Array(sorted[(point+1)...]), hist))
    }
    func swatch(_ hist: [Int]) -> (RGB, Int) {
      var r = 0, g = 0, b = 0
      for n in colors { r += (n >> 10)*hist[n]; g += ((n >> 5) & 31)*hist[n]; b += (n & 31)*hist[n] }
      return (RGB(Double((r/population)*255/31), Double((g/population)*255/31), Double((b/population)*255/31)), population)
    }
  }
  static func swatches(_ image: CGImage) -> [RGB?]? {
    let width = image.width, height = image.height
    guard width > 0, height > 0 else { return nil }
    var pixels = [UInt8](repeating: 0, count: width*height*4)
    let ok = pixels.withUnsafeMutableBytes { bytes -> Bool in
      guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height)); return true
    }
    guard ok else { return nil }
    var hist = [Int](repeating: 0, count: 32768)
    for i in stride(from: 0, to: pixels.count, by: 4) { hist[Int(pixels[i] >> 3) << 10 | Int(pixels[i+1] >> 3) << 5 | Int(pixels[i+2] >> 3)] += 1 }
    let colors = hist.indices.filter { hist[$0] > 0 }
    guard !colors.isEmpty else { return nil }
    var boxes = colors.count <= 16 ? colors.map { Box([$0], hist) } : [Box(colors, hist)]
    while boxes.count < 16 && colors.count > 16 {
      let box = boxes.removeFirst()
      guard let (left,right) = box.split(hist) else { break }
      for item in [right,left] {
        let i = boxes.firstIndex { item.volume > $0.volume } ?? boxes.count
        boxes.insert(item, at: i)
      }
    }
    let all = boxes.map { $0.swatch(hist) }, maxPopulation = all.map { $0.1 }.max() ?? 1
    // vibrant, muted, light vibrant, light muted, dark vibrant, dark muted
    let targets: [(Double,Double,Double,Double,Double,Double)] = [
      (0.35,1,1,0.3,0.5,0.7), (0,0.3,0.4,0.3,0.5,0.7),
      (0.35,1,1,0.55,0.74,1), (0,0.3,0.4,0.55,0.74,1),
      (0.35,1,1,0,0.26,0.45), (0,0.3,0.4,0,0.26,0.45)
    ]
    return targets.map { target in
      var best: RGB?, bestScore = 0.0
      for (color,population) in all {
        let (_,s,l) = color.hsl
        if l == 0 || l == 1 { continue }
        guard s >= target.0 && s <= target.2 && l >= target.3 && l <= target.5 else { continue }
        let score = 0.24*(1-abs(s-target.1)) + 0.52*(1-abs(l-target.4)) + 0.24*Double(population)/Double(maxPopulation)
        if bestScore == 0 || score > bestScore { best = color; bestScore = score }
      }
      return best
    }
  }
}
