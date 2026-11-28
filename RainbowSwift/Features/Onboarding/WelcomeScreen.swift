// Port of src/screens/WelcomeScreen/WelcomeScreen.tsx
// WelcomeScreen.tsx:43-48, 210-247, 267-287; WelcomeScreenRainbowButton.tsx:14-62, 73-94;
// components/rainbows-background/RainbowsBackground.tsx:13-59, SingleRainbow.tsx:18-79.
//
// Box absoluteFill, centered, background colors.white (#12131A)
// ├── RainbowsBackground: 5 images 375×375, centered; each springs (damping 7, stiffness 150) after
// │   69 ms + {0, 20, 40, 60, 80} ms from 0 → (x, y, rotate, scale), opacity = progress
// └── content (scale 1 → 1.2 over 120 ms bezier(.165,.84,.44,1), then spring damping 7 stiffness 250 → 1)
//     height 192, justify space-between, marginBottom 20
//     ├── RainbowText (125×25 path) masked over a 125×32 box whose color cycles
//     │   [#FF494A, #FFAA00, #00A3D9, #00A3D9, #735CFF, #FF494A] linearly over 2500 ms, repeating
//     ├── "Get a new wallet": castle emoji, 230×54, background blueGreyDarkLight #1E2027, text colors.dark,
//     │   ring = animated color behind it (236×60 at -3, -3, radius 30); scale 1 → 1.02 (1000 ms, after 120 ms),
//     │   then 1.02 ↔ 0.98 every 1000 ms
//     └── "I already have one": old_key emoji, 248×56, background #1E2027, text blueGreyDark @ 0.8, no shadow
//     Buttons: ButtonPressAnimation scaleTo 0.9; label size 20 bold, letterSpacing 0.6; emoji 16.25; gap 4
// Terms (absolute, bottom safeBottom / 2 + 32, width 200): 14 semibold, lineHeight 21, blueGreyDark @ 0.5,
//   "Terms of Use" in paleBlue #579DFF → https://rainbow.me/terms-of-use
import SwiftUI

struct WelcomeScreen: View {
  var onCreateWallet: () -> Void
  var onAlreadyHaveWallet: () -> Void

  @Environment(\.openURL) private var openURL
  @Environment(\.colorScheme) private var colorScheme
  @State private var started = false
  @State private var contentScale: CGFloat = 1
  @State private var buttonScale: CGFloat = 1
  @State private var animationStart = Date()

  private static let animationColors: [Color] = [
    Color(rnRed: 255, green: 73, blue: 74),
    Color(rnRed: 255, green: 170, blue: 0),
    Color(rnRed: 0, green: 163, blue: 217),
    Color(rnRed: 0, green: 163, blue: 217),
    Color(rnRed: 115, green: 92, blue: 255),
    Color(rnRed: 255, green: 73, blue: 74),
  ]

  var body: some View {
    GeometryReader { geo in
      ZStack {
        RColor.surfacePrimary.ignoresSafeArea()

        RainbowsBackground(started: started, screenHeight: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom)
          .offset(y: (geo.safeAreaInsets.bottom - geo.safeAreaInsets.top) / 2)

        // screens/WelcomeScreen/WelcomeScreen.tsx:91 suppresses animation in test mode.
        TimelineView(.animation(paused: AppEnvironment.isTest)) { timeline in
          let color = AppEnvironment.isTest ? Self.animationColors[0] : cycleColor(at: timeline.date)
          VStack(spacing: 0) {
            color
              .frame(width: 125, height: 32)
              .mask(alignment: .top) { Image("RainbowText").resizable().renderingMode(.template).frame(width: 125, height: 25) }
            Spacer(minLength: 0)
            WelcomeButton(
              emoji: "🏰",
              title: L.t("wallet.new.get_new_wallet"),
              width: 230,
              height: 54,
              textColor: colorScheme == .dark ? RColor.Legacy.dark : .white,
              ringColor: color,
              action: onCreateWallet
            )
            .scaleEffect(buttonScale)
            .accessibilityIdentifier("new-wallet-button")
            Spacer(minLength: 0)
            WelcomeButton(
              emoji: "🗝️",
              title: L.t("wallet.new.already_have_wallet"),
              width: 248,
              height: 56,
              textColor: RColor.Legacy.blueGreyDark.opacity(0.8),
              ringColor: nil,
              action: onAlreadyHaveWallet
            )
            .accessibilityIdentifier("already-have-wallet-button")
          }
          .frame(height: 192)
          .scaleEffect(contentScale)
          .padding(.bottom, 20)
        }
        .offset(y: (geo.safeAreaInsets.bottom - geo.safeAreaInsets.top) / 2)

        termsOfUse
          .frame(width: 200)
          .position(x: geo.size.width / 2, y: geo.size.height + geo.safeAreaInsets.bottom - (geo.safeAreaInsets.bottom / 2 + 32) - 21)
      }
      .frame(width: geo.size.width, height: geo.size.height)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("welcome-screen")
    .onAppear(perform: startAnimations)
    .onDisappear {
      started = false
      contentScale = 1
      buttonScale = 1
    }
  }

  private var termsOfUse: some View {
    let base = RColor.Legacy.blueGreyDark.opacity(0.5)
    var text = AttributedString(L.t("wallet.new.terms"))
    text.foregroundColor = base
    var link = AttributedString(L.t("wallet.new.terms_link"))
    link.foregroundColor = Color(hex: 0x579DFF)
    link.link = URL(string: "https://rainbow.me/terms-of-use")
    return Text(text + link)
      .font(.custom(RainbowWeight.semibold.rawValue, size: 14))
      .tracking(0.6)
      .lineSpacing(21 - 14 * (FontMetrics.ascent + FontMetrics.descent) / FontMetrics.unitsPerEm)
      .multilineTextAlignment(.center)
      .tint(Color(hex: 0x579DFF))
  }

  private func cycleColor(at date: Date) -> Color {
    let colors = Self.animationColors
    let t = max(0, date.timeIntervalSince(animationStart)).truncatingRemainder(dividingBy: 2.5) / 2.5 * 5
    let i = min(Int(t), 4)
    return colors[i].reanimatedInterpolate(to: colors[i + 1], t: t - Double(i))
  }

  private func startAnimations() {
    animationStart = Date()
    started = true
    withAnimation(.timingCurve(0.165, 0.84, 0.44, 1, duration: 0.12)) { contentScale = 1.2 }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
      guard started else { return }
      withAnimation(.interpolatingSpring(stiffness: 250, damping: 7)) { contentScale = 1 }
      guard !AppEnvironment.isTest else { return }
      withAnimation(.easeInOut(duration: 1)) { buttonScale = 1.02 }
      DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
        guard started else { return }
        withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { buttonScale = 0.98 }
      }
    }
  }
}

// MARK: - WelcomeScreenRainbowButton

private struct WelcomeButton: View {
  let emoji: String
  let title: String
  let width: CGFloat
  let height: CGFloat
  let textColor: Color
  let ringColor: Color?
  let action: () -> Void
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    Button(action: action) {
      HStack(spacing: 4) {
        Text(emoji).font(.system(size: 16.25)).padding(.bottom, 1.5)
        Text(title)
          .font(.custom(RainbowWeight.bold.rawValue, size: 20))
          .tracking(0.6)
          .foregroundColor(textColor)
      }
      .padding(.bottom, 2)
      .frame(width: width, height: height)
      .background(Capsule().fill(ringColor != nil && colorScheme != .dark ? RColor.Legacy.dark : RColor.Legacy.blueGreyDarkLight))
      .background {
        if let ringColor {
          ZStack {
            Capsule()
              .fill(colorScheme == .dark ? RColor.Legacy.dark : .white)
              .shadow(color: RColor.Legacy.dark.opacity(colorScheme == .dark ? 0 : 1), radius: 30, x: 0, y: 10)
              .opacity(0.2)
            Capsule()
              .fill(ringColor)
              .shadow(color: ringColor.opacity(colorScheme == .dark ? 0 : 0.4), radius: 15, x: 0, y: 5)
          }
          .frame(width: width + 6, height: height + 6)
        }
      }
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.9))
    .accessibilityLabel(title)
  }
}

// MARK: - RainbowsBackground / SingleRainbow

private struct RainbowsBackground: View {
  let started: Bool
  let screenHeight: CGFloat

  private struct Detail {
    let id: String
    let delay: Double
    let rotate: Double
    let scale: CGFloat
    let x: CGFloat
    let y: CGFloat
  }

  private var rainbows: [Detail] {
    let h = screenHeight
    return [
      Detail(id: "greyneon", delay: 0, rotate: 150, scale: 0.5066666667, x: -116, y: -202),
      Detail(id: "neon", delay: 20, rotate: 394.75, scale: 0.3333333333, x: 149, y: h < 725 ? 380 * (h / 725) : 380),
      Detail(id: "pixel", delay: 40, rotate: 360, scale: 0.6666666667, x: 173, y: h < 800 ? -263 * (h / 800) : -263),
      Detail(id: "light", delay: 60, rotate: -33, scale: 0.2826666667, x: -172, y: 180),
      Detail(id: "liquid", delay: 80, rotate: 75, scale: h < 800 ? 0.42248 * (h / 800) : 0.42248, x: 40, y: h < 800 ? 215 * (h / 800) : 215),
    ]
  }

  var body: some View {
    ZStack {
      ForEach(rainbows, id: \.id) { rainbow in
        SingleRainbow(name: rainbow.id, delay: rainbow.delay, rotate: rainbow.rotate, scale: rainbow.scale,
                      x: rainbow.x, y: rainbow.y, started: started)
      }
    }
    .allowsHitTesting(false)
  }
}

private struct SingleRainbow: View {
  let name: String
  let delay: Double
  let rotate: Double
  let scale: CGFloat
  let x: CGFloat
  let y: CGFloat
  let started: Bool

  @State private var progress: CGFloat = 0

  var body: some View {
    Image(name)
      .resizable()
      .frame(width: 375, height: 375)
      .scaleEffect(scale * progress)
      .rotationEffect(.degrees(rotate * Double(progress)))
      .offset(x: x * progress, y: y * progress)
      .opacity(Double(min(max(progress, 0), 1)))
      .onChange(of: started, initial: true) { _, isStarted in
        guard isStarted else { return }
        withAnimation(.interpolatingSpring(stiffness: 150, damping: 7).delay((69 + delay) / 1000)) { progress = 1 }
      }
  }
}
