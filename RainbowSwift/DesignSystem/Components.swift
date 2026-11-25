import SwiftUI

// MARK: - Shared UI components

/// Primary action button: accent background, 16pt radius, heavy 17pt label.
struct RainbowButton: View {
  let title: String
  var isLoading = false
  let action: () -> Void

  @State private var pressed = false

  var body: some View {
    Button {
      withAnimation(.easeOut(duration: 0.12)) { pressed = false }
      action()
    } label: {
      Group {
        if isLoading {
          ProgressView().tint(.white)
        } else {
          Text(title).rainbow(.body17Semibold).foregroundColor(.white)
        }
      }
      .frame(maxWidth: .infinity)
      .frame(height: 50)
      .background(pressed ? RColor.accentPressed : RColor.accent)
      .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    .buttonStyle(PressableStyle(pressed: $pressed))
    .disabled(isLoading)
  }
}

/// Secondary action: transparent, white20 stroke.
struct GhostButton: View {
  let title: String
  let action: () -> Void
  @State private var pressed = false

  var body: some View {
    Button(action: action) {
      Text(title)
        .rainbow(.body17Semibold)
        .foregroundColor(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 50)
        .background(RColor.fillSecondary)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    .buttonStyle(PressableStyle(pressed: $pressed))
  }
}

struct PressableStyle: ButtonStyle {
  @Binding var pressed: Bool
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .onChange(of: configuration.isPressed) { _, isOn in
        withAnimation(.easeOut(duration: 0.12)) { pressed = isOn }
      }
      .scaleEffect(pressed ? 0.97 : 1)
      .opacity(pressed ? 0.9 : 1)
  }
}

/// Sheet grab handle.
struct SheetGrabber: View {
  var body: some View {
    Capsule()
      .fill(Color.white.opacity(0.24))
      .frame(width: 36, height: 5)
      .padding(.top, 8)
      .frame(maxWidth: .infinity)
  }
}

/// Rainbow's signature hold-to-confirm button: fills with progress while pressed.
struct HoldToConfirmButton: View {
  let title: String
  let duration: Double
  let onConfirm: () -> Void

  @State private var progress: Double = 0
  @State private var holdTask: Task<Void, Never>?

  var body: some View {
    Text(title)
      .rainbow(.body17Semibold)
      .foregroundColor(.white)
      .frame(maxWidth: .infinity)
      .frame(height: 50)
      .background(
        ZStack(alignment: .leading) {
          Capsule().fill(RColor.accent)
          GeometryReader { geo in
            Capsule().fill(Color.white.opacity(0.35))
              .frame(width: geo.size.width * progress)
          }
        }
      )
      .clipShape(Capsule())
      .gesture(
        DragGesture(minimumDistance: 0)
          .onChanged { _ in startHold() }
          .onEnded { _ in cancelHold() }
      )
  }

  private func startHold() {
    guard holdTask == nil else { return }
    holdTask = Task {
      let start = Date()
      while !Task.isCancelled {
        let elapsed = Date().timeIntervalSince(start) / duration
        if elapsed >= 1 {
          progress = 1
          cancelHold()
          onConfirm()
          return
        }
        withAnimation(.linear(duration: 0.05)) { progress = max(0, elapsed) }
        try? await Task.sleep(for: .milliseconds(30))
      }
    }
  }

  private func cancelHold() {
    holdTask?.cancel()
    holdTask = nil
    withAnimation(.easeOut(duration: 0.15)) { progress = 0 }
  }
}

/// Rainbow logo: concentric rounded arcs.
struct RainbowLogo: View {
  var body: some View {
    ZStack {
      ArcShape(inset: 0).stroke(Color.red50, lineWidth: arcWidth)
      ArcShape(inset: spacing).stroke(Color.orange50, lineWidth: arcWidth)
      ArcShape(inset: spacing * 2).stroke(Color.yellow50, lineWidth: arcWidth)
      ArcShape(inset: spacing * 3).stroke(Color.green50, lineWidth: arcWidth)
      ArcShape(inset: spacing * 4).stroke(Color.blue50, lineWidth: arcWidth)
      ArcShape(inset: spacing * 5).stroke(Color.purple50, lineWidth: arcWidth)
    }
    .frame(width: 120, height: 70)
  }

  private var arcWidth: CGFloat { 11 }
  private var spacing: CGFloat { 12 }

  struct ArcShape: Shape {
    let inset: CGFloat
    func path(in rect: CGRect) -> Path {
      var p = Path()
      let r = rect.insetBy(dx: inset, dy: inset)
      p.addArc(
        center: CGPoint(x: r.midX, y: r.maxY),
        radius: min(r.width, r.height * 2) / 2 - 6,
        startAngle: .degrees(180),
        endAngle: .degrees(360),
        clockwise: false
      )
      return p
    }
  }
}

/// Circular action button used in the home action row.
struct ActionCircleButton: View {
  let systemImage: String
  let label: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(spacing: 6) {
        Image(systemName: systemImage)
          .font(.system(size: 17, weight: .semibold))
          .foregroundColor(.white)
          .frame(width: 52, height: 52)
          .background(Circle().fill(RColor.fillSecondary))
        Text(label)
          .rainbow(.caption13Semibold)
          .foregroundColor(RColor.textSecondary)
      }
    }
    .buttonStyle(.plain)
  }
}
