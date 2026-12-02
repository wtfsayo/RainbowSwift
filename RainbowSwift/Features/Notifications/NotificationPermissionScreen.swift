// Port of src/features/notifications/screens/NotificationPermissionScreen.tsx
// NotificationPermissionScreen.tsx:77-115,122-159,174-177; navigation/config.tsx:423-436
// Full screen, dark; background notificationsPromoSheetBackground; top 57.5, bottom safe inset
// ├── mockNotificationsIOS, contain, height 150
// ├── header: horizontal 20, top 44, bottom 64; 30pt heavy centered
// ├── value rows: horizontal 32, gap 38; icon width 42, columns gap 13
// │   └── title 17pt bold; description 15pt/150% medium, stack gap 12, bleed top 3
// └── bottom: horizontal 20, vertical 24, gap 24; white Enable 48 high radius 24; Not Now
// Sheet: 300ms, damping 1, no drag, tap, or gesture dismissal.
import SwiftUI
import UserNotifications

struct NotificationPermissionScreen: View {
  var onDone: () -> Void
  var safeAreaBottom: CGFloat
  @Environment(AppModel.self) private var app
  @State private var requesting = false

  private let rows: [(String, String)] = [
    ("􀋚", "info_row_1"), ("􀋦", "info_row_2"), ("􀜊", "info_row_3")
  ]
  private let prefix = "promos.notifications_launch."

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        Image("notificationsPromoSheetBackground")
          .resizable()
          .scaledToFill()
          .frame(width: geometry.size.width, height: geometry.size.height)
          .clipped()
        VStack(spacing: 0) {
          Image("mockNotificationsIOS")
            .resizable()
            .scaledToFit()
            .frame(height: 150)
          RText(L.t(prefix + "header"), .heading30, weight: .heavy, align: .center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 44)
            .padding(.bottom, 64)
          VStack(alignment: .leading, spacing: 38) {
            ForEach(rows.indices, id: \.self) { index in
              let (icon, key) = rows[index]
              HStack(alignment: .top, spacing: 13) {
                // MaskedView: 30pt bold design-system Text (SF Rounded carries the SF Symbols private-use glyphs) over a
                // 50-high gradient pulled up 10 (marginTop -10), so the glyph sits 10 below the gradient's top.
                // src/features/notifications/screens/NotificationPermissionScreen.tsx:139, expo-linear-gradient.
                LinearGradient(colors: RColor.Gradients.appleBlueTintToAppleBlue.map { $0.reinterpretedAsSRGB() }, startPoint: .topLeading, endPoint: .bottom)
                  .frame(width: 42, height: 50)
                  .mask(alignment: .top) {
                    RText(icon, .heading30, weight: .bold, align: .center).frame(width: 42).padding(.top, 10)
                  }
                  .padding(.top, -10)
                VStack(alignment: .leading, spacing: 12) {
                  RText(L.t(prefix + key + ".title"), .body17, weight: .bold)
                  RText(L.t(prefix + key + ".description"), RainbowType(size: 15, lineHeight: 22.5, tracking: 0.44, weight: .medium), token: .labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, -3)
                .frame(maxWidth: .infinity, alignment: .leading)
              }
              .frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 32)
          Spacer(minLength: 0)
          VStack(spacing: 24) {
            Button {
              guard !requesting else { return }
              requesting = true
              Task {
                let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
                if granted {
                  UIApplication.shared.registerForRemoteNotifications()
                  try? await NotificationSubscriptions.republish(wallets: app.wallets)
                }
                onDone()
              }
            } label: {
              RText(L.t(prefix + "primary_button.permissions_not_enabled"), .heading22, weight: .heavy, color: .black)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .rainbowBackground(.white, in: Capsule())
            }
            .buttonStyle(.pressAnimation(scaleTo: 0.86))
            .accessibilityIdentifier("notification-permission-enable-button")
            Button(action: onDone) {
              RText(L.t(prefix + "secondary_button"), .body17, weight: .heavy, token: .labelTertiary, align: .center)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.pressAnimation(scaleTo: 0.86))
            .accessibilityIdentifier("notification-permission-dismiss-button")
          }
          .padding(.horizontal, 20)
          .padding(.vertical, 24)
        }
        .padding(.top, 57.5)
        .padding(.bottom, safeAreaBottom)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .rainbowColorMode(.dark)
    .environment(\.colorScheme, .dark)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("notification-permission-screen")
  }
}
