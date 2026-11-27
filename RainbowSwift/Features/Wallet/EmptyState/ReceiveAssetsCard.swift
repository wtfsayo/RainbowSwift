// Port of src/components/cards/ReceiveAssetsCard.tsx
import SwiftUI

// Port of <ReceiveAssetsCard> (src/components/cards/ReceiveAssetsCard.tsx), RECEIVE_CARD_HEIGHT 174.
//
// GenericCard type stretch (padding 20, radius 24, surfacePrimaryElevated, shadow 18px)
// └── Stack space 36
//     ├── Inline alignHorizontal justify
//     │   ├── Stack space 16
//     │   │   ├── Text 22pt heavy label — "Receive assets"
//     │   │   └── Box maxWidth 210 → Text 15pt semibold labelSecondary, 2 lines —
//     │   │       "You can also long press your\naddress above to copy it."
//     │   └── ButtonPressAnimation scaleTo 0.8 → IconOrb accent, icon U+100582, shadow accent
//     └── TintButton height 36 — "U+100405 Copy Address" (copy + success haptic + toast)
struct ReceiveAssetsCard: View {
  let accent: Color
  let isAccentLoaded: Bool
  let onPressQRCode: () -> Void
  let onPressCopy: () -> Void

  @State private var spawnCount = 0
  @State private var rainbows: [ReceiveRainbow] = []
  @State private var clearTask: Task<Void, Never>?

  var body: some View {
    GenericCard(type: .stretch) {
      VStack(alignment: .leading, spacing: 36) {
        HStack(alignment: .top) {
          VStack(alignment: .leading, spacing: 16) {
            if isAccentLoaded {
              RText(L.t("cards.receive.receive_assets"), .heading22, weight: .heavy, token: .label)
              RText(L.t("cards.receive.description"), .sub15, weight: .semibold,
                    token: .labelSecondary, numberOfLines: 2)
                .frame(maxWidth: 210, alignment: .leading)
            } else {
              ReceiveSkeleton(width: 170, height: 16)
              VStack(alignment: .leading, spacing: 10) {
                ReceiveSkeleton(width: 200, height: 10)
                ReceiveSkeleton(width: 180, height: 10)
              }
            }
          }
          Spacer(minLength: 0)
          if isAccentLoaded {
            Button(action: onPressQRCode) {
              IconOrb(color: accent, icon: "\u{100582}", hasShadow: true)
            }
            .buttonStyle(.pressAnimation(scaleTo: 0.8))
            .accessibilityLabel(L.t("button.my_qr_code"))
          } else {
            ReceiveSkeleton(width: 36, height: 36)
          }
        }
        if isAccentLoaded {
          TintButton(title: "\u{100405} \(L.t("cards.receive.copy_address"))", accent: accent, height: 36) {
            spawnEmoji()
            onPressCopy()
          }
          .overlay(alignment: .topLeading) {
            ForEach(rainbows) { rainbow in
              ReceiveFloatingRainbow(rainbow: rainbow)
            }
          }
          .accessibilityIdentifier("copy-address-button")
        } else {
          ReceiveSkeleton(width: nil, height: 36)
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("receive-card")
    .onDisappear {
      clearTask?.cancel()
      spawnCount = 0
      rainbows.removeAll()
    }
  }

  private func spawnEmoji() {
    clearTask?.cancel()
    let index = spawnCount
    spawnCount += 1
    if spawnCount.isMultiple(of: 7) {
      rainbows.append(ReceiveRainbow(index: index, x: .random(in: 0...80), started: Date()))
    }
    clearTask = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(550))
      guard !Task.isCancelled else { return }
      spawnCount = 0
      rainbows.removeAll()
    }
  }
}

private struct ReceiveRainbow: Identifiable {
  let id = UUID()
  let index: Int
  let x: CGFloat
  let started: Date
}

private struct ReceiveFloatingRainbow: View {
  let rainbow: ReceiveRainbow

  var body: some View {
    TimelineView(.animation) { timeline in
      let progress = min(max(timeline.date.timeIntervalSince(rainbow.started) / 0.5, 0), 1)
      let distance = progress * 250
      let scale = interpolate(distance, points: [(0, 0), (15, 1.2), (30, 1.1), (50, 1), (250, 0)])
      let rotation = interpolate(distance, points: [(0, 0), (62.5, -2), (250.0 / 3, 0), (125, 2), (250, 0)])
      let horizontal = progress * 50 * (rainbow.index.isMultiple(of: 2) ? -1 : 1)
        * (rainbow.index.isMultiple(of: 3) ? 3 : 2)
      Text("🌈")
        .font(.system(size: 50))
        .offset(x: horizontal, y: -distance)
        .scaleEffect(scale)
        .rotationEffect(.degrees(rotation))
        .offset(x: rainbow.x)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
  }

  private func interpolate(_ value: Double, points: [(Double, Double)]) -> Double {
    for index in 1..<points.count where value <= points[index].0 {
      let (x0, y0) = points[index - 1]
      let (x1, y1) = points[index]
      return y0 + (y1 - y0) * (value - x0) / (x1 - x0)
    }
    return points.last!.1
  }
}

private struct ReceiveSkeleton: View {
  let width: CGFloat?
  let height: CGFloat
  @State private var moving = false

  var body: some View {
    GeometryReader { geometry in
      Capsule().fill(RColor.Legacy.skeleton)
        .overlay {
          LinearGradient(colors: [.clear, RColor.Legacy.shimmer, .clear], startPoint: .leading, endPoint: .trailing)
            .frame(width: geometry.size.width)
            .offset(x: moving ? geometry.size.width * 1.5 : -geometry.size.width * 1.5)
            .clipShape(Capsule())
        }
        .clipped()
    }
    .frame(width: width, height: height)
    .onAppear {
      withAnimation(.timingCurve(0.76, 0, 0.24, 1, duration: 2.5).repeatForever(autoreverses: false)) { moving = true }
    }
  }
}
