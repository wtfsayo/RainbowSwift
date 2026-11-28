import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins

// Port of src/components/blur/BlurGradient.tsx and react-native-blur-view's
// ios/view/{BaseBlurView,VariableBlurView}.swift.
struct RainbowBlurView: UIViewRepresentable {
  struct Variable: Equatable {
    var start: UnitPoint
    var end: UnitPoint
    var feather: CGFloat
  }

  var style: UIBlurEffect.Style
  var intensity: CGFloat
  var saturation: CGFloat = 1
  var variable: Variable? = nil

  func makeUIView(context: Context) -> RainbowBlurSurface {
    RainbowBlurSurface(style: style, intensity: intensity, saturation: saturation, variable: variable)
  }

  func updateUIView(_ view: RainbowBlurSurface, context: Context) {
    view.update(style: style, intensity: intensity, saturation: saturation, variable: variable)
  }
}

final class RainbowBlurSurface: UIView {
  private let surface = UIView()
  private let transparentInput = UIView()
  private let effect: UIVisualEffectView
  private var blur: NSObject?
  private let saturationFilter = RainbowBlurSurface.filter("colorSaturate")
  private let imageContext = CIContext()
  private var style: UIBlurEffect.Style
  private var intensity: CGFloat
  private var saturation: CGFloat
  private var variable: RainbowBlurView.Variable?
  private var maskSize = CGSize.zero

  init(style: UIBlurEffect.Style, intensity: CGFloat, saturation: CGFloat, variable: RainbowBlurView.Variable?) {
    self.style = style
    self.intensity = intensity
    self.saturation = saturation
    self.variable = variable
    self.effect = UIVisualEffectView(effect: UIBlurEffect(style: style))
    super.init(frame: .zero)
    clipsToBounds = true
    let pixel = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    transparentInput.layer.contents = pixel
    addSubview(surface)
    surface.addSubview(transparentInput)
    surface.addSubview(effect)
    configureFilter()
    NotificationCenter.default.addObserver(self, selector: #selector(refreshFilters),
                                           name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
  deinit { NotificationCenter.default.removeObserver(self) }

  func update(style: UIBlurEffect.Style, intensity: CGFloat, saturation: CGFloat, variable: RainbowBlurView.Variable?) {
    let modeChanged = (self.variable == nil) != (variable == nil)
    let maskChanged = self.intensity != intensity || self.variable != variable
    if self.style != style {
      self.style = style
      effect.effect = UIBlurEffect(style: style)
    }
    self.intensity = intensity
    self.saturation = saturation
    self.variable = variable
    if modeChanged { configureFilter() }
    if maskChanged { maskSize = .zero; setNeedsLayout() }
    applyFilters()
  }

  private func configureFilter() {
    blur = Self.filter(variable == nil ? "gaussianBlur" : "variableBlur")
    blur?.setValue(true, forKey: "inputNormalizeEdges")
    effect.subviews.dropFirst().forEach { $0.isHidden = variable != nil }
    applyFilters()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    surface.frame = bounds
    effect.frame = surface.bounds
    let scale = max(window?.screen.scale ?? traitCollection.displayScale, 1)
    transparentInput.frame = surface.bounds.insetBy(dx: -2 / scale, dy: -2 / scale)
    guard let variable, bounds.width > 0, bounds.height > 0, bounds.size != maskSize else { return }
    let p0 = CGPoint(x: (1 - variable.end.x) * bounds.width, y: (1 - variable.end.y) * bounds.height)
    let p1 = CGPoint(x: (1 - variable.start.x) * bounds.width, y: (1 - variable.start.y) * bounds.height)
    let dx = p1.x - p0.x, dy = p1.y - p0.y
    let length = hypot(dx, dy)
    let dimension = abs(dx) >= abs(dy) ? bounds.width : bounds.height
    let radius = min(intensity, dimension / 3)
    let feather = min(variable.feather, max(0, dimension / 3 - radius))
    let gradient = CIFilter.linearGradient()
    gradient.point0 = p0
    gradient.point1 = p1
    gradient.color0 = length == 0 ? .clear : .black
    gradient.color1 = .clear
    guard let image = gradient.outputImage else { return }
    let softened = image.clampedToExtent().applyingGaussianBlur(sigma: feather)
    let extensionSize = round(feather * 1.25)
    let xExtension = length == 0 ? 0 : round(abs(dx / length * extensionSize))
    let yExtension = length == 0 ? 0 : round(abs(dy / length * extensionSize))
    var rect = bounds.integral
    if dx >= 0 { rect.size.width += xExtension } else { rect.origin.x -= xExtension }
    if dy >= 0 { rect.size.height += yExtension } else { rect.origin.y -= yExtension }
    guard let mask = imageContext.createCGImage(softened, from: rect.integral) else { return }
    maskSize = bounds.size
    blur?.setValue(radius, forKey: "inputRadius")
    blur?.setValue(mask, forKey: "inputMaskImage")
    applyFilters()
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    applyFilters()
    setNeedsLayout()
  }

  override func tintColorDidChange() {
    super.tintColorDidChange()
    applyFilters()
  }

  @objc private func refreshFilters() { applyFilters() }

  private func findBackdrop(in view: UIView) -> CALayer? {
    if let type = NSClassFromString("CABackdropLayer"), view.layer.isKind(of: type) { return view.layer }
    for child in view.subviews {
      if let layer = findBackdrop(in: child) { return layer }
    }
    return nil
  }

  private func applyFilters() {
    guard let backdrop = findBackdrop(in: effect), let blur, let saturationFilter else {
      effect.subviews.forEach { $0.isHidden = false }
      surface.layer.filters = []
      return
    }
    if let screen = window?.screen { backdrop.setValue(screen.scale, forKey: "scale") }
    if variable == nil { blur.setValue(intensity, forKey: "inputRadius") }
    saturationFilter.setValue(saturation, forKey: "inputAmount")
    backdrop.filters = []
    surface.layer.filters = []
    if variable == nil {
      backdrop.filters = [blur, saturationFilter]
    } else {
      surface.layer.filters = [blur, saturationFilter]
    }
  }

  private static func filter(_ type: String) -> NSObject? {
    guard let filterClass = NSClassFromString("CAFilter") as? NSObject.Type else { return nil }
    return filterClass.perform(NSSelectorFromString("filterWithType:"), with: type)?.takeUnretainedValue() as? NSObject
  }
}
