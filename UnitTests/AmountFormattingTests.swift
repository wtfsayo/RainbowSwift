import XCTest
@testable import RainbowSwift

/// Expected strings were produced by running the RN helpers' formulas with bignumber.js and Intl
/// (handleSignificantDecimals, toSignificantDigits, formatPercentChange, convertAmountToNativeDisplayWorklet,
/// convertRawAmountToDecimalFormat). A mismatch means a balance or price renders differently than in Rainbow.
final class AmountFormattingTests: XCTestCase {
  func testSignificantDecimalsMatchesRainbow() {
    let cases: [(String, Int, String)] = [
      ("1234.5678", 18, "1,234.568"),
      ("0.000123456", 18, "0.000123"),
      ("0.5", 6, "0.50"),
      ("1", 18, "1.00"),
      ("1234567.891", 6, "1,234,567.891"),
      ("0.0000000001", 18, "0.00"),
      ("2.5", 0, "3.00"),
      ("0.00015", 18, "0.00015"),
      ("999.9996", 18, "1,000.00"),
    ]
    for (value, decimals, expected) in cases {
      XCTAssertEqual(AmountFormatting.significantDecimals(Decimal(string: value)!, decimals: decimals), expected, value)
    }
  }

  func testSignificantDigitsMatchesRainbow() {
    let cases: [(String, String)] = [
      ("1.38136", "1.38"), ("-1.38136", "-1.38"), ("12.345", "12.30"), ("123.4", "123.00"),
      ("1234", "1230.00"), ("0.05", "0.05"), ("0.004", "< 0.01"), ("0", "0.00"),
    ]
    for (value, expected) in cases {
      XCTAssertEqual(AmountFormatting.significantDigits(Decimal(string: value)!, minRepresentable: 0.01), expected, value)
    }
  }

  func testPercentChangeMatchesRainbow() {
    XCTAssertEqual(AmountFormatting.percentChange(-1.3813605307180954), "- 1.38%")
    XCTAssertEqual(AmountFormatting.percentChange(5.67), "5.67%")
    XCTAssertEqual(AmountFormatting.percentChange(0.004), "< 0.01%")
    XCTAssertEqual(AmountFormatting.percentChange(123.456), "123.00%")
    XCTAssertEqual(AmountFormatting.percentChange(nil), "-")
  }

  func testNativeUSDMatchesRainbow() {
    let cases: [(String, String)] = [
      ("1234.5", "$1,234.50"), ("0.004", "$0.00"), ("1658.55101337", "$1,658.55"),
      ("1000000", "$1,000,000.00"), ("0.005", "$0.01"),
    ]
    for (value, expected) in cases {
      XCTAssertEqual(AmountFormatting.nativeDisplay(Decimal(string: value)!, currency: .usd), expected, value)
    }
  }

  // Outputs RN's change-wallet sheet shows for these totals (convertAmountToNativeDisplay).
  func testNativeSignificantUSDMatchesRainbow() {
    let cases: [(String, String)] = [
      ("0.0145", "$0.0145"), ("0.00457", "$0.00457"), ("1.01", "$1.01"), ("0", "$0.00"), ("1234.5", "$1,234.50"),
    ]
    for (value, expected) in cases {
      XCTAssertEqual(AmountFormatting.nativeSignificantDisplay(Decimal(string: value)!, currency: .usd), expected, value)
    }
  }

  func testRawAmountConversionIsExact() {
    XCTAssertEqual(AmountFormatting.plainString(AmountFormatting.decimalAmount(raw: "1500000000000000000", decimals: 18)!), "1.5")
    XCTAssertEqual(AmountFormatting.plainString(AmountFormatting.decimalAmount(raw: "123456", decimals: 6)!), "0.123456")
    XCTAssertEqual(AmountFormatting.plainString(AmountFormatting.decimalAmount(raw: "1", decimals: 18)!), "0.000000000000000001")
  }
}
