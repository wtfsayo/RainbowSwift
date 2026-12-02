// Port of src/components/rainbow-coin-effect/RainbowCoinEffect.tsx
import SwiftUI
import UIKit

@Observable
private final class CoinMotion {
  var gradientRotation = 0.0
  var tilt = 0.0
  private var velocity = 0.0
  private var target = 360.0
  private var userSpin = false
  private var lastHalfTurn = 0
  private var resumeAt = 0.0
  private var task: Task<Void, Never>?

  func start() {
    stop()
    tilt = 0
    velocity = 0
    target = 360
    userSpin = false
    task = Task { @MainActor in
      var previous = Date.timeIntervalSinceReferenceDate
      let started = previous
      resumeAt = previous + 0.5
      while !Task.isCancelled {
        // RN rainbow-coin-effect/utils.ts:112-120 drives continuous animation with Reanimated.
        do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
        let now = Date.timeIntervalSinceReferenceDate
        let dt = min(now - previous, 0.05)
        previous = now
        gradientRotation = ((now - started) / 12 * 720).truncatingRemainder(dividingBy: 720)
        guard now >= resumeAt else { continue }
        let r1 = (-100 + sqrt(10000 - 4 * 0.4 * 22)) / 0.8
        let r2 = (-100 - sqrt(10000 - 4 * 0.4 * 22)) / 0.8
        let displacement = tilt - target
        let a = (velocity - r2 * displacement) / (r1 - r2)
        let b = displacement - a
        tilt = target + a * exp(r1 * dt) + b * exp(r2 * dt)
        velocity = r1 * a * exp(r1 * dt) + r2 * b * exp(r2 * dt)
        if userSpin {
          let halfTurn = Int(floor(tilt / 180))
          if halfTurn != lastHalfTurn {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            lastHalfTurn = halfTurn
          }
        }
        if abs(tilt - target) < 0.01 && abs(velocity) < 0.01 {
          tilt = target
          velocity = 0
          userSpin = false
          target = tilt + 360
          resumeAt = now + 5
        }
      }
    }
  }

  func spin(extra: Bool) {
    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    let extraTurns = Bool.random() ? 360.0 : 0.0
    target = (floor((tilt - 360) / -360) * -360 - 360 - extraTurns) * (extra ? 2 : 1)
    velocity = 0
    userSpin = true
    resumeAt = 0
    lastHalfTurn = Int(floor(tilt / 180))
  }

  func stop() { task?.cancel(); task = nil }
}


struct RainbowCoinEffect: View {
  let color: Color
  let imageURL: URL
  let size: CGFloat
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @State private var colors: [Color] = []
  @State private var motion = CoinMotion()

  var body: some View {
    // src/components/rainbow-coin-effect/RainbowCoinEffect.tsx:154-160, Skia sweep gradient.
    let gradient = AngularGradient(colors: colors.isEmpty ? [color.reinterpretedAsSRGB(), color.reinterpretedAsSRGB()] : colors,
                                   center: UnitPoint(x: -0.25, y: -1.0 / 6.0),
                                   angle: .degrees(motion.gradientRotation))
    ZStack {
      Circle().fill(gradient).frame(width: size + 4, height: size + 4)
        .blur(radius: 4).opacity(colorScheme == .dark ? 1 : 0.2).offset(y: 2)
      Circle().strokeBorder(gradient, lineWidth: 4).frame(width: size + 4, height: size + 4)
      Circle().fill(color).frame(width: size, height: size)
      AsyncImage(url: imageURL) { image in
        image.resizable().scaledToFill()
      } placeholder: { Color.clear }
      .frame(width: size, height: size).clipShape(Circle())
      .layerEffect(ShaderLibrary.rainbowCoinInnerShadow(.float(size)), maxSampleOffset: .zero)
    }
    .frame(width: size, height: size)
    .rotation3DEffect(.degrees(motion.tilt), axis: (x: 0, y: 1, z: 0), perspective: size / 80)
    .contentShape(Circle().size(width: size + 40, height: size + 40).offset(x: -20, y: -20))
    .onTapGesture { motion.spin(extra: false) }
    .onLongPressGesture { motion.spin(extra: true) }
    .accessibilityLabel("Coin")
    .onAppear { colors = Self.gradientColors(color, dark: colorScheme == .dark); if scenePhase == .active { motion.start() } }
    .onDisappear { motion.stop() }
    .onChange(of: colorScheme) { _, mode in colors = Self.gradientColors(color, dark: mode == .dark) }
    .onChange(of: color) { _, newColor in colors = Self.gradientColors(newColor, dark: colorScheme == .dark) }
    .onChange(of: scenePhase) { _, phase in if phase == .active { motion.start() } else { motion.stop() } }
  }


  private static func gradientColors(_ color: Color, dark: Bool) -> [Color] {
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    func linear(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
    let r = linear(Double(red)), g = linear(Double(green)), b = linear(Double(blue))
    let l = cbrt(max(1e-8, 0.4122214708*r + 0.5363325363*g + 0.0514459929*b))
    let m = cbrt(max(1e-8, 0.2119034982*r + 0.6806995451*g + 0.1073969566*b))
    let s = cbrt(max(1e-8, 0.0883024619*r + 0.2817188376*g + 0.6299787005*b))
    let a = 1.9779984951*l - 2.428592205*m + 0.4505937099*s
    let labB = 0.0259040371*l + 0.7827717662*m - 0.808675766*s
    let hue = (atan2(labB, a) + 2 * .pi).truncatingRemainder(dividingBy: 2 * .pi)
    let complement = (hue + .pi).truncatingRemainder(dividingBy: 2 * .pi)
    let split = Bool.random()
    func interpolate(_ from: Double, _ to: Double, _ t: Double) -> Double {
      let x = (from + 2 * .pi).truncatingRemainder(dividingBy: 2 * .pi)
      let y = (to + 2 * .pi).truncatingRemainder(dividingBy: 2 * .pi)
      var delta = y - x
      if abs(delta) > .pi { delta -= delta.sign == .minus ? -2 * .pi : 2 * .pi }
      return (x + t * delta + 2 * .pi).truncatingRemainder(dividingBy: 2 * .pi)
    }
    let source = Self.oklch(lightness: dark ? 0.75 : 0.8, chroma: dark ? 0.125 : 0.2, hue: hue)
    let points = (0..<6).map { index -> Color in
      let t = Double(index) / 5
      let h: Double
      if split {
        let first = complement - .pi / 6, second = complement + .pi / 6
        let from: Double, to: Double, position: Double
        if t < 0.33 { from = hue; to = first; position = t / 0.33 }
        else if t < 0.66 { from = first; to = second; position = (t - 0.33) / 0.33 }
        else { from = second; to = hue; position = (t - 0.66) / 0.34 }
        h = interpolate(from, to, (1 - cos(position * .pi)) / 2) + Double.random(in: -0.125...0.125)
      } else {
        h = interpolate(hue, complement, 0.5 - 0.5 * cos(t * .pi)) + Double.random(in: -0.1...0.1)
      }
      return Self.oklch(lightness: dark ? 0.75 : 0.8, chroma: dark ? 0.125 : 0.2, hue: min(2 * .pi, max(0, h)))
    }
    return [source] + points + [source]
  }

  private static func oklch(lightness: Double, chroma: Double, hue: Double) -> Color {
    // RN's gamut search receives clamped RGB, so its binary search converges to chroma - 0.001.
    var lo = 0.0, hi = chroma
    while hi - lo > 0.001 { lo = (lo + hi) / 2 }
    let a = lo * cos(hue), b = lo * sin(hue)
    let l = pow(lightness + 0.3963377774*a + 0.2158037573*b, 3)
    let m = pow(lightness - 0.1055613458*a - 0.0638541728*b, 3)
    let s = pow(lightness - 0.0894841775*a - 1.291485548*b, 3)
    func gamma(_ x: Double) -> Double { min(1, max(0, x <= 0.0031308 ? 12.92*x : 1.055*pow(x, 1/2.4) - 0.055)) }
    func rounded(_ x: Double) -> Double { (gamma(x) * 255).rounded() / 255 }
    return Color(red: rounded(4.0767416621*l - 3.3077115913*m + 0.2309699292*s),
                 green: rounded(-1.2684380046*l + 2.6097574011*m - 0.3413193965*s),
                 blue: rounded(-0.0041960863*l - 0.7034186147*m + 1.707614701*s))
  }
}
