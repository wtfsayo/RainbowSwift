// Port of src/features/cash/components/CashStatusHalfSheet.tsx
import SwiftUI

struct CashStatusOverlay: View {
  @Environment(\.colorScheme) private var colorScheme
  @Binding var visible: Bool
  let icon: String
  var iconSize: CGFloat = 54
  let iconColor: RForeground
  let title: String
  let description: String
  let primaryLabel: String
  let primaryID: String
  let primaryAction: () -> Void
  var primaryDisabled = false
  var secondaryLabel: String? = nil
  var secondaryID: String? = nil
  var secondaryAction: (() -> Void)? = nil
  var secondaryLoading = false
  var solidPrimary = false
  let identifier: String

  var body: some View {
    GeometryReader { geometry in
    ZStack(alignment: .bottom) {
      if visible {
      // CashStatusHalfSheet.tsx:60-62,70-71,132-133.
      RColor.shellBlackAlpha0_44.ignoresSafeArea()
        .transition(.opacity.animation(.easeInOut(duration: 0.2)))
      VStack(alignment: .leading, spacing: 0) {
        RText(icon, RainbowType(size: iconSize, lineHeight: 64, tracking: 0, weight: .heavy), token: iconColor)
          .frame(height: 64)
        VStack(alignment: .leading, spacing: 24) {
          RText(title, .heading26, weight: .heavy)
          RText(description, RainbowType(size: 17, lineHeight: 23, tracking: 0.37, weight: .bold), token: .labelQuaternary)
        }.padding(.top, 32)
        VStack(spacing: 16) {
          Button(action: primaryAction) {
            RText(primaryLabel, RainbowType(size: 22, lineHeight: 27, tracking: 0, weight: .heavy), token: solidPrimary ? .white : .blue, align: .center)
              .frame(maxWidth: .infinity).frame(height: 48)
              .background(solidPrimary ? RColor.blue : RColor.blue.opacity(0.12), in: Capsule())
              .overlay(Capsule().strokeBorder(solidPrimary ? .clear : RColor.blue.opacity(0.04), lineWidth: 1.66))
          }
          .disabled(primaryDisabled).opacity(primaryDisabled ? 0.5 : 1)
          .accessibilityIdentifier(primaryID)
          if let secondaryLabel, let secondaryAction {
            Button(action: secondaryAction) {
              ZStack(alignment: .trailing) {
                RText(secondaryLabel, RainbowType(size: 22, lineHeight: 27, tracking: 0, weight: .heavy), token: .red, align: .center)
                  .frame(maxWidth: .infinity)
                if secondaryLoading { ProgressView().tint(RColor.Legacy.red).padding(.trailing, 16) }
              }.frame(height: 48)
            }
            .disabled(secondaryLoading).opacity(secondaryLoading ? 0.5 : 1)
            .accessibilityIdentifier(secondaryID ?? "")
          }
        }.padding(.top, 32)
      }
      .id(identifier)
      .transition(.opacity.animation(.easeInOut(duration: 0.16)))
      .padding(.horizontal, 32).padding(.top, 52).padding(.bottom, 20)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(RColor.listPanelBackground, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
      .overlay {
        if colorScheme == .dark {
          RoundedRectangle(cornerRadius: 42, style: .continuous)
            .strokeBorder(RColor.shellBlackAlpha0_4, lineWidth: 2 / 3)
          RoundedRectangle(cornerRadius: 42 - 2 / 3, style: .continuous)
            .strokeBorder(RColor.separatorSecondary, lineWidth: 4 / 3)
            .padding(2 / 3)
        }
      }
      .overlay(alignment: .top) {
        Capsule()
          .fill(colorScheme == .dark ? RColor.cashGrabberP3Dark : RColor.cashGrabberP3Light)
          .frame(width: 36, height: 5).padding(.top, 8)
          .accessibilityHidden(true)
      }
      .accessibilityIdentifier(identifier)
      .padding(.horizontal, 8)
      .padding(.bottom, max(0, 8 - geometry.safeAreaInsets.bottom))
      .transition(.move(edge: .bottom).animation(.interpolatingSpring(mass: 0.8, stiffness: 500, damping: 70)))
      }
    }
    }
    .animation(.easeInOut(duration: 0.2), value: visible)
    .animation(.easeInOut(duration: 0.2), value: identifier)
    .onAppear { visible = true }
    .accessibilityIdentifier("\(identifier)-overlay")
  }
}
