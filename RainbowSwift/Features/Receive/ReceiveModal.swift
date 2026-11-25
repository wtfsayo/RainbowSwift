// Port of src/screens/ReceiveModal.js
// SimpleSheet: black 85%, additional top padding, no scrolling, draggable handle
// `-- centered column
//     |-- QRWrapper: white, padding 24, radius 39, margin 24, black shadow (0, 10, 50, 0.6)
//     |   `-- QRCode: 250 x 250, correction M, black circles (radius cell/3),
//     |       three 7/5/3-cell rounded finders, centered 84px logo, margin -5
//     |-- CopyFloatingEmojis: 50px thumbs-up, distance 250, duration 500ms
//     |   `-- column gap 2: account name 26 bold, address 18 semibold at 60%, bottom 24
//     |-- ShareButton: 200 x 56, radius 28, dark surface, 20 heavy
//     `-- CopyToast: abbreviated address, 3 seconds
import SwiftUI
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

struct ReceiveModal: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var matrix: [[Bool]] = []
  @State private var toastVisible = false
  @State private var copyCount = 0
  @State private var particles: [ReceiveParticle] = []

  var body: some View {
    GeometryReader { _ in
      if let account = app.account {
        let address = AddressValidation.checksumAddress(account.address.lowercased())
        VStack(spacing: 0) {
          ReceiveQR(matrix: matrix)
            .frame(width: 250, height: 250)
            .padding(24)
            .background(.white, in: RoundedRectangle(cornerRadius: 39))
            .shadow(color: .black.opacity(0.6), radius: 50, x: 0, y: 10)
            .padding(24)

          Button {
            UIPasteboard.general.string = address
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            copyCount += 1
            toastVisible = true
            if !reduceMotion {
              particles.append(ReceiveParticle(id: UUID(), start: Date(), x: .random(in: 0...80), index: particles.count))
            }
          } label: {
            VStack(spacing: 2) {
              Text(account.displayName)
                .font(.custom(RainbowWeight.bold.rawValue, size: 26))
                .tracking(0.5)
                .foregroundStyle(.white)
                .lineLimit(1)
              Text(AccountProfile.abbreviateAddress(address, truncationLength: 4, firstSectionLength: 10))
                .font(.custom(RainbowWeight.semibold.rawValue, size: 18))
                .tracking(0.6)
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(height: 28)
                .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .overlay(alignment: .topLeading) {
              TimelineView(.animation(minimumInterval: 1 / 60, paused: particles.isEmpty)) { timeline in
                ForEach(particles) { particle in
                  let progress = CGFloat(min(max(timeline.date.timeIntervalSince(particle.start) / 0.5, 0), 1))
                  let scale = progress < 0.06 ? progress / 0.06 * 1.2 : (progress < 0.2 ? 1.2 - (progress - 0.06) / 0.14 * 0.2 : (1 - progress) / 0.8)
                  Text((particle.index + 1) % 7 == 0 ? "🌈" : "👍")
                    .font(.system(size: 50))
                    .scaleEffect(scale)
                    .offset(x: particle.x + progress * (particle.index % 2 == 0 ? -1 : 1) * 50 * (particle.index % 3 == 0 ? 3 : 2), y: -25 - progress * 250)
                }
              }
              .allowsHitTesting(false)
              .accessibilityHidden(true)
            }
          }
          .buttonStyle(.pressAnimation())
          .accessibilityLabel("\(L.t("wallet.settings.copy_address")), \(address)")

          ShareLink(item: address, subject: Text(L.t("wallet.my_account_address"))) {
            HStack(spacing: 6) {
              Image(systemName: "square.and.arrow.up")
              Text(L.t("button.share"))
            }
            .font(.custom(RainbowWeight.heavy.rawValue, size: 20))
            .tracking(0.6)
            .foregroundStyle(.white)
            .offset(y: -2)
            .frame(width: 200, height: 56)
            .background(RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 28))
            .shadow(color: .black.opacity(0.2), radius: 30, x: 0, y: 10)
          }
          .buttonStyle(.pressAnimation())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
          Toast(text: "􀁣 " + L.t("toasts.copied", ["copiedText": AccountProfile.abbreviateAddress(address, truncationLength: 4, firstSectionLength: 10)]), isVisible: toastVisible)
        }
        .task(id: address) {
          matrix = Self.generateQR(address)
        }
        .task(id: copyCount) {
          guard copyCount > 0 else { return }
          try? await Task.sleep(for: .milliseconds(550))
          guard !Task.isCancelled else { return }
          particles.removeAll()
          try? await Task.sleep(for: .milliseconds(2450))
          guard !Task.isCancelled else { return }
          toastVisible = false
        }
        .accessibilityAction(.escape) { dismiss() }
      }
    }
    .presentationBackground(.black.opacity(0.85))
    .presentationDragIndicator(.visible)
  }

  private static func generateQR(_ address: String) -> [[Bool]] {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(address.utf8)
    filter.correctionLevel = "M"
    guard let image = filter.outputImage,
          let cgImage = CIContext().createCGImage(image, from: image.extent) else { return [] }
    let dimension = cgImage.width
    var pixels = [UInt8](repeating: 255, count: dimension * dimension)
    let rendered = pixels.withUnsafeMutableBytes { buffer -> Bool in
      guard let context = CGContext(data: buffer.baseAddress, width: dimension, height: dimension,
                                    bitsPerComponent: 8, bytesPerRow: dimension,
                                    space: CGColorSpaceCreateDeviceGray(),
                                    bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
      context.interpolationQuality = .none
      context.draw(cgImage, in: CGRect(x: 0, y: 0, width: dimension, height: dimension))
      return true
    }
    guard rendered else { return [] }
    return (0..<dimension).map { row in
      (0..<dimension).map { column in pixels[row * dimension + column] < 128 }
    }
  }
}

private struct ReceiveParticle: Identifiable {
  let id: UUID
  let start: Date
  let x: CGFloat
  let index: Int
}

private struct ReceiveQR: View {
  let matrix: [[Bool]]

  var body: some View {
    Canvas { context, size in
      guard !matrix.isEmpty else { return }
      let count = matrix.count
      let cell = size.width / CGFloat(count)
      let clearSize = floor(87 / cell)
      let middleStart = CGFloat(count) / 2 - clearSize / 2
      let middleEnd = CGFloat(count) / 2 + clearSize / 2 - 1
      for row in 0..<count {
        for column in 0..<count where matrix[row][column] {
          let finder = (row < 7 && column < 7) || (row >= count - 7 && column < 7) || (row < 7 && column >= count - 7)
          let i = CGFloat(row)
          let j = CGFloat(column)
          let clear = i > middleStart && i < middleEnd && j > middleStart && j < middleEnd && i < j + clearSize / 2 && j < i + clearSize / 2 + 1
          if !finder && !clear {
            let radius = cell / 3
            let rect = CGRect(x: i * cell + cell / 2 - radius, y: j * cell + cell / 2 - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect), with: .color(.black))
          }
        }
      }
      for (x, y) in [(0, 0), (count - 7, 0), (0, count - 7)] {
        for layer in 0..<3 {
          let side = cell * CGFloat(7 - layer * 2)
          let rect = CGRect(x: CGFloat(x + layer) * cell, y: CGFloat(y + layer) * cell, width: side, height: side)
          let radius = CGFloat((3 - layer) * 6 + (layer == 0 ? 2 : 0))
          context.fill(Path(roundedRect: rect, cornerRadius: radius), with: .color(layer == 1 ? .white : .black))
        }
      }
    }
    .background(.white)
    .overlay {
      Image("RainbowOG")
        .resizable()
        .frame(width: 84, height: 84)
        .accessibilityHidden(true)
    }
    .accessibilityLabel("Account address QR code")
  }
}
