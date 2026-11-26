import XCTest
import UIKit
@testable import RainbowSwift

final class AssetColorTests: XCTestCase {
  func testVitalikAvatarMatchesRainbowAccent() throws {
    let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "vitalik-ens-avatar", withExtension: "jpg"))
    let color = try XCTUnwrap(AssetColor.dominantColor(imageData: Data(contentsOf: url)))
    let p3 = try XCTUnwrap(UIColor(color).cgColor.converted(to: CGColorSpace(name: CGColorSpace.displayP3)!, intent: .defaultIntent, options: nil))
    let components = try XCTUnwrap(p3.components)
    XCTAssertEqual(Array(components.prefix(3)).map { Int(($0 * 255).rounded()) }, [0xCD, 0xA4, 0x62])
  }
}
