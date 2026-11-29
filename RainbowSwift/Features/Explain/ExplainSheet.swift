// Port of src/screens/ExplainSheet.tsx
// SlackSheet: 415 + handle + safe bottom + extraHeight; padding 19, gap 15
// |- 47px emoji or 40px coin -> centered heavy title -> centered legacy body
// `- optional Read More, Got it: big actions, height 60
import SwiftUI

struct ExplainContent: Identifiable {
  enum Artwork {
    case none, emoji(String), coin(symbol: String, icon: URL?), network(URL?)
    case networks([URL?]), tokenPair(ExplainToken?, ExplainToken?)
  }

  struct Badge {
    let text: String
    let color: Color
  }

  enum Action {
    case gotIt, primaryWithBack(title: String, invokesContinue: Bool), compactBack(title: String)
  }

  let id = UUID()
  let title: String
  let text: String
  var artwork: Artwork = .none
  var extraHeight: CGFloat = 0
  var link: URL? = nil
  var secondaryText: String? = nil
  var badge: Badge? = nil
  var action: Action = .gotIt
}

struct ExplainNetwork {
  let name: String
  let icon: URL?
}

struct ExplainToken {
  let symbol: String
  let icon: URL?
}

func explainFragments(_ key: String, url: String, args: [String: String] = [:]) -> String {
  L.t("\(key).fragment1", args) + "[" + L.t("\(key).fragment2", args) + "](" + url + ")" + L.t("\(key).fragment3", args)
}

struct ExplainSheet: View {
  let content: ExplainContent
  var onContinue: (() -> Void)? = nil

  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL

  var body: some View {
    if case let .compactBack(title) = content.action {
      VStack(spacing: 0) {
        Text(content.title)
          .font(.custom(RainbowWeight.heavy.rawValue, size: 22))
          .foregroundStyle(RColor.label)
          .multilineTextAlignment(.center)
          .frame(height: 55)
        ScrollView { bodyText(content.text) }
          .frame(maxHeight: 187)
        Button(title) { dismiss() }
          .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
          .foregroundStyle(RColor.Legacy.appleBlue)
          .frame(maxWidth: .infinity).frame(height: 52)
          .background(RColor.Legacy.appleBlue.opacity(0.04), in: RoundedRectangle(cornerRadius: 18))
          .padding(.top, 20)
      }
      .padding(.vertical, 44).padding(.horizontal, 32)
      .background(RColor.surfacePrimaryElevated)
    } else {
      ScrollView {
        VStack(spacing: 15) {
          logo
          Text(content.title).font(.custom(RainbowWeight.heavy.rawValue, size: 22)).foregroundStyle(RColor.label).multilineTextAlignment(.center)
          if let badge = content.badge {
            Text(badge.text)
              .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
              .foregroundStyle(badge.color)
              .padding(.horizontal, 12).frame(height: 40)
              .overlay(Capsule().stroke(badge.color.opacity(0.06), lineWidth: 2))
          }
          bodyText(content.text)
          if let secondary = content.secondaryText { bodyText(secondary) }
          if let link = content.link {
            Button(L.t("explain.read_more")) { openURL(link) }.font(.custom(RainbowWeight.heavy.rawValue, size: 17))
              .foregroundStyle(RColor.secondary80).frame(maxWidth: .infinity).frame(height: 60)
              .background(RColor.fill, in: RoundedRectangle(cornerRadius: 18)).buttonStyle(.pressAnimation())
          }
          Button {
            dismiss()
            if case .primaryWithBack(_, true) = content.action { onContinue?() }
          } label: {
            Text(actionTitle).frame(maxWidth: .infinity).frame(height: 60)
          }
          .font(.custom(RainbowWeight.heavy.rawValue, size: 17)).foregroundStyle(hasBackButton ? RColor.secondary80 : RColor.Legacy.appleBlue)
          .background((hasBackButton ? RColor.secondary80 : RColor.Legacy.appleBlue).opacity(0.04), in: RoundedRectangle(cornerRadius: 18)).buttonStyle(.pressAnimation())
          if hasBackButton {
            Button(L.t("button.go_back_lowercase")) { dismiss() }.font(.custom(RainbowWeight.heavy.rawValue, size: 17))
              .foregroundStyle(RColor.Legacy.appleBlue).frame(maxWidth: .infinity).frame(height: 60)
              .background(RColor.Legacy.appleBlue.opacity(0.06), in: RoundedRectangle(cornerRadius: 18)).buttonStyle(.pressAnimation())
          }
        }.padding(19).frame(maxWidth: .infinity)
      }
      .background(RColor.surfacePrimaryElevated)
    }
  }

  private var hasBackButton: Bool {
    switch content.action {
    case .primaryWithBack: true
    case .gotIt, .compactBack: false
    }
  }

  private var actionTitle: String {
    switch content.action {
    case let .primaryWithBack(title, _), let .compactBack(title): title
    case .gotIt: L.t("button.got_it")
    }
  }

  @ViewBuilder private var logo: some View {
    switch content.artwork {
    case .none: EmptyView()
    case let .emoji(emoji):
      if !emoji.isEmpty { Text(emoji).font(.system(size: 40)).frame(height: 47) }
    case let .coin(symbol, icon): RainbowCoinIcon(icon: icon, symbol: symbol)
    case let .network(icon): networkIcon(icon)
    case let .networks(icons):
      HStack(spacing: -12) {
        ForEach(Array(icons.enumerated()), id: \.offset) { _, icon in networkIcon(icon) }
      }
    case let .tokenPair(input, output):
      HStack(spacing: 35) {
        if let input { RainbowCoinIcon(icon: input.icon, symbol: input.symbol) }
        HStack(spacing: -6) {
          RText("􀯻", .deprecated16, weight: .semibold, token: .secondary60)
          RText("􀯻", .deprecated16, weight: .semibold, token: .secondary40)
        }
        if let output { RainbowCoinIcon(icon: output.icon, symbol: output.symbol) }
      }.padding(.bottom, 10)
    }
  }

  private func networkIcon(_ url: URL?) -> some View {
    AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
      .frame(width: 40, height: 40).clipShape(Circle())
  }

  private func bodyText(_ text: String) -> some View {
    Text((try? AttributedString(markdown: text)) ?? AttributedString(text)).font(.custom(RainbowWeight.medium.rawValue, size: 17)).tracking(0.6)
      .foregroundStyle(RColor.secondary60).multilineTextAlignment(.center)
      .tint(RColor.Legacy.appleBlue)
      .padding(.horizontal, 23).padding(.bottom, 15).frame(maxWidth: 376)
  }
}

extension View {
  func explainSheet(item: Binding<ExplainContent?>, onContinue: (() -> Void)? = nil) -> some View {
    panModalSheet(item: item, longFormHeight: .fixed(432 + (UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
      .first(where: \.isKeyWindow)?.safeAreaInsets.bottom ?? 0) + (item.wrappedValue?.extraHeight ?? 0)),
      handleStyle: .slackBlur) { ExplainSheet(content: $0, onContinue: onContinue) }
  }
}
