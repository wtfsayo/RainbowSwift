import SwiftUI

// Port of design-system <Text> (src/design-system/components/Text + typography/typography.ts).
//
// Rainbow's Text is capsize-trimmed: the layout box spans cap-height top to baseline,
// not the full line box. Every spacing value in the RN source (marginTop: 10 between
// rows, paddingTop: 9, etc.) is measured between these trimmed boxes, so spacing only
// matches if text is trimmed the same way.
//
// Font metrics: SF Pro Rounded, verified with CoreText against the bundled .otf files
// and identical to `fontMetrics` in typography.ts.
enum FontMetrics {
  static let ascent: CGFloat = 1950
  static let descent: CGFloat = 494
  static let capHeight: CGFloat = 1443
  static let unitsPerEm: CGFloat = 2048

  static func capHeight(_ size: CGFloat) -> CGFloat { capHeight / unitsPerEm * size }
}

/// Trims a single SwiftUI Text from its natural line box (ascent + descent, leading 0)
/// to the capsize box (cap-height → baseline). Multi-line text gets `lineHeight` leading.
struct CapsizeTrim: ViewModifier {
  let size: CGFloat
  let lineHeight: CGFloat

  func body(content: Content) -> some View {
    let natural = (FontMetrics.ascent + FontMetrics.descent) / FontMetrics.unitsPerEm * size
    let top = (FontMetrics.ascent - FontMetrics.capHeight) / FontMetrics.unitsPerEm * size
    let bottom = FontMetrics.descent / FontMetrics.unitsPerEm * size
    content
      .lineSpacing(max(0, lineHeight - natural))
      .padding(.top, -top)
      .padding(.bottom, -bottom)
  }
}

/// `<Text size weight color align numberOfLines>` from the design system.
struct RText: View {
  @Environment(\.colorMode) private var colorMode
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.rainbowAccentColor) private var accent
  let text: String
  let type: RainbowType
  var weight: RainbowWeight?
  private var color: Color?
  private var token: RForeground
  private var resolvedColor: ((RColorMode, RAccentColor?) -> Color)?
  var numberOfLines: Int?
  var align: TextAlignment = .leading

  init(
    _ text: String,
    _ type: RainbowType,
    weight: RainbowWeight? = nil,
    token: RForeground = .label,
    numberOfLines: Int? = nil,
    align: TextAlignment = .leading
  ) {
    self.text = text
    self.type = type
    self.weight = weight
    self.token = token
    self.color = nil
    self.resolvedColor = nil
    self.numberOfLines = numberOfLines
    self.align = align
  }

  init(
    _ text: String,
    _ type: RainbowType,
    weight: RainbowWeight? = nil,
    color: Color,
    numberOfLines: Int? = nil,
    align: TextAlignment = .leading
  ) {
    self.text = text
    self.type = type
    self.weight = weight
    self.color = color
    self.token = .label
    self.resolvedColor = nil
    self.numberOfLines = numberOfLines
    self.align = align
  }

  init(
    _ text: String,
    _ type: RainbowType,
    weight: RainbowWeight? = nil,
    resolvedColor: @escaping (RColorMode, RAccentColor?) -> Color,
    numberOfLines: Int? = nil,
    align: TextAlignment = .leading
  ) {
    self.text = text
    self.type = type
    self.weight = weight
    self.color = nil
    self.token = .label
    self.resolvedColor = resolvedColor
    self.numberOfLines = numberOfLines
    self.align = align
  }

  var body: some View {
    Text(text)
      .font(.custom((weight ?? type.weight).rawValue, size: type.size))
      .tracking(type.tracking)
      .foregroundColor(color ?? resolvedColor?(colorMode ?? (colorScheme == .dark ? .dark : .light), accent) ?? token.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light), accent: accent))
      .lineLimit(numberOfLines)
      .truncationMode(.tail)
      .multilineTextAlignment(align)
      .modifier(CapsizeTrim(size: type.size, lineHeight: type.lineHeight))
  }
}
