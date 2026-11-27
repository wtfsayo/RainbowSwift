// Port of src/features/polymarket/utils/getImageColors.ts and react-native-image-colors 2.5.1 ios/UIImageColors.swift
// UIImageColors: Copyright (c) 2015 Jathu Satkunarajah
// react-native-image-colors: Copyright (c) 2021 Osama Qarem
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.
import UIKit

private struct ImageColorCount {
  let color: Double
  let count: Int
}

private extension Double {
  var imageRed: Double { fmod(floor(self / 1_000_000), 1_000_000) }
  var imageGreen: Double { fmod(floor(self / 1_000), 1_000) }
  var imageBlue: Double { fmod(self, 1_000) }
  var imageIsDark: Bool { imageRed * 0.2126 + imageGreen * 0.7152 + imageBlue * 0.0722 < 127.5 }
  var imageIsBlackOrWhite: Bool {
    (imageRed > 232 && imageGreen > 232 && imageBlue > 232) || (imageRed < 23 && imageGreen < 23 && imageBlue < 23)
  }
  func imageContrasts(_ other: Double) -> Bool {
    let a = 0.2126 * imageRed + 0.7152 * imageGreen + 0.0722 * imageBlue + 12.75
    let b = 0.2126 * other.imageRed + 0.7152 * other.imageGreen + 0.0722 * other.imageBlue + 12.75
    return 1.6 < max(a, b) / min(a, b)
  }
  func imageMinimumSaturation(_ minimum: Double) -> Double {
    let r = imageRed / 255, g = imageGreen / 255, b = imageBlue / 255
    let value = max(r, g, b)
    var chroma = value - min(r, g, b)
    let saturation = value == 0 ? 0 : chroma / value
    if minimum <= saturation { return self }
    var hue: Double
    if chroma == 0 { hue = 0 }
    else if r == value { hue = fmod((g - b) / chroma, 6) }
    else if g == value { hue = 2 + (b - r) / chroma }
    else { hue = 4 + (r - g) / chroma }
    if hue < 0 { hue += 6 }
    chroma = value * minimum
    let x = chroma * (1 - abs(fmod(hue, 2) - 1))
    let channels: (Double, Double, Double)
    switch hue {
    case 0...1: channels = (chroma, x, 0)
    case 1...2: channels = (x, chroma, 0)
    case 2...3: channels = (0, chroma, x)
    case 3...4: channels = (0, x, chroma)
    case 4...5: channels = (x, 0, chroma)
    case 5..<6: channels = (chroma, 0, x)
    default: channels = (0, 0, 0)
    }
    let m = value - chroma
    return floor((channels.0 + m) * 255) * 1_000_000 + floor((channels.1 + m) * 255) * 1_000 + floor((channels.2 + m) * 255)
  }
}

enum ImageColors {
  /// getImageColors.ts explicitly requests `lowest` (50 points), rather than UIImageColors' 250-point default.
  static func primary(url: URL) async -> UIColor? {
    guard let (data, _) = try? await URLSession.shared.data(from: url), let image = UIImage(data: data) else { return nil }
    return primary(image: image, quality: 50)
  }

  private static func primary(image: UIImage, quality: CGFloat) -> UIColor? {
    guard image.size.width > 0, image.size.height > 0 else { return nil }
    let size: CGSize
    if image.size.width < image.size.height {
      size = CGSize(width: quality / (image.size.height / image.size.width), height: quality)
    } else {
      size = CGSize(width: quality, height: quality / (image.size.width / image.size.height))
    }
    UIGraphicsBeginImageContextWithOptions(size, false, 0)
    image.draw(in: CGRect(origin: .zero, size: size))
    let resized = UIGraphicsGetImageFromCurrentImageContext()
    UIGraphicsEndImageContext()
    guard let cgImage = resized?.cgImage, let provider = cgImage.dataProvider, let bytes = provider.data,
          let pixels = CFDataGetBytePtr(bytes) else { return nil }
    let width = cgImage.width, height = cgImage.height
    let counts = NSCountedSet(capacity: width * height)
    for x in 0..<width {
      for y in 0..<height {
        let offset = ((width * y) + x) * 4
        if pixels[offset + 3] >= 127 {
          counts.add(Double(pixels[offset + 2]) * 1_000_000 + Double(pixels[offset + 1]) * 1_000 + Double(pixels[offset]))
        }
      }
    }
    let comparator: Comparator = { a, b in
      let left = a as! ImageColorCount, right = b as! ImageColorCount
      return left.count < right.count ? .orderedDescending : left.count == right.count ? .orderedSame : .orderedAscending
    }
    let threshold = Int(CGFloat(height) * 0.01)
    var sorted = NSMutableArray(capacity: counts.count)
    var enumerator = counts.objectEnumerator()
    while let color = enumerator.nextObject() as? Double {
      let count = counts.count(for: color)
      if threshold < count { sorted.add(ImageColorCount(color: color, count: count)) }
    }
    sorted.sort(comparator: comparator)
    var background = sorted.count > 0 ? sorted[0] as! ImageColorCount : ImageColorCount(color: 0, count: 1)
    if background.color.imageIsBlackOrWhite && sorted.count > 0 {
      for index in 1..<sorted.count {
        let next = sorted[index] as! ImageColorCount
        if Double(next.count) / Double(background.count) <= 0.3 { break }
        if !next.color.imageIsBlackOrWhite { background = next; break }
      }
    }
    sorted = NSMutableArray(capacity: counts.count)
    enumerator = counts.objectEnumerator()
    while let raw = enumerator.nextObject() as? Double {
      let color = raw.imageMinimumSaturation(0.15)
      if color.imageIsDark == !background.color.imageIsDark {
        sorted.add(ImageColorCount(color: color, count: counts.count(for: color)))
      }
    }
    sorted.sort(comparator: comparator)
    var primary = background.color.imageIsDark ? 255_255_255.0 : 0.0
    for case let item as ImageColorCount in sorted where item.color.imageContrasts(background.color) {
      primary = item.color
      break
    }
    return UIColor(red: primary.imageRed / 255, green: primary.imageGreen / 255, blue: primary.imageBlue / 255, alpha: 1)
  }
}
