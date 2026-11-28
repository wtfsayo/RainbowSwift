// Port of src/features/ens/components/registration/SelectableButton.tsx
// SelectableButton: height 30, radius 12, border 2, inset 8, text 16/22 heavy
// +-- AdditionalRecords: inset 19/24; wrapping gap 10
// +-- IntroMarquee: height 90/100, avatar 80 (body background, shadow 15px light), inset 12, label 12/14 secondary50, gap 13
// +-- SelectENSSheet: title 18/21, top 6, gap 24; rows 40 (accent secondary06), gap 10, spacing 19
// +-- Registration masks and placeholders (RegistrationAvatar, RegistrationCover, TextRecordsForm skeleton, SearchInput,
//     ENSAssignRecordsSheet bottom actions), image selection (menu, picker, NFT sheet) and the Pinata upload follow the
//     marked sections below, each with its own slot tree
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import OSLog

struct ENSRecordField: Identifiable {
  let key: String
  let label: String
  let placeholder: String
  let limit: Int
  var id: String { key }

  static var all: [ENSRecordField] { [
    .init(key: "name", label: L.t("profiles.create.name"), placeholder: L.t("profiles.create.name_placeholder"), limit: 50),
    .init(key: "description", label: L.t("profiles.create.bio"), placeholder: L.t("profiles.create.bio_placeholder"), limit: 160),
    .init(key: "url", label: L.t("profiles.create.website"), placeholder: L.t("profiles.create.website_placeholder"), limit: 100),
    .init(key: "com.twitter", label: L.t("profiles.create.twitter"), placeholder: L.t("profiles.create.username_placeholder"), limit: 16),
    .init(key: "email", label: L.t("profiles.create.email"), placeholder: L.t("profiles.create.email_placeholder"), limit: 50),
    .init(key: "com.instagram", label: L.t("profiles.create.instagram"), placeholder: L.t("profiles.create.username_placeholder"), limit: 30),
    .init(key: "com.discord", label: L.t("profiles.create.discord"), placeholder: L.t("profiles.create.username_placeholder"), limit: 50),
    .init(key: "com.github", label: L.t("profiles.create.github"), placeholder: L.t("profiles.create.username_placeholder"), limit: 20),
    .init(key: "BTC", label: L.t("profiles.create.btc"), placeholder: L.t("profiles.create.wallet_placeholder", ["coin": L.t("profiles.create.btc")]), limit: 42),
    .init(key: "com.snapchat", label: L.t("profiles.create.snapchat"), placeholder: L.t("profiles.create.username_placeholder"), limit: 16),
    .init(key: "org.telegram", label: L.t("profiles.create.telegram"), placeholder: L.t("profiles.create.username_placeholder"), limit: 30),
    .init(key: "com.reddit", label: L.t("profiles.create.reddit"), placeholder: L.t("profiles.create.username_placeholder"), limit: 30),
    .init(key: "notice", label: L.t("profiles.create.notice"), placeholder: L.t("profiles.create.notice_placeholder"), limit: 100),
    .init(key: "keywords", label: L.t("profiles.create.keywords"), placeholder: L.t("profiles.create.keywords_placeholder"), limit: 100),
    .init(key: "LTC", label: L.t("profiles.create.ltc"), placeholder: L.t("profiles.create.wallet_placeholder", ["coin": L.t("profiles.create.ltc")]), limit: 64),
    .init(key: "DOGE", label: L.t("profiles.create.doge"), placeholder: L.t("profiles.create.wallet_placeholder", ["coin": L.t("profiles.create.doge")]), limit: 34),
    .init(key: "contenthash", label: L.t("profiles.create.content"), placeholder: L.t("profiles.create.content_placeholder"), limit: 256)
  ] }

  static var editorTextKeys: [String] {
    all.map(\.key).filter { ENSCoinRecord.types[$0] == nil && $0 != "contenthash" }
      + ["avatar", "header", "me.rainbow.displayName", "content"]
  }

  static var profileTextKeys: [String] {
    all.map(\.key).filter { ENSCoinRecord.types[$0] == nil && $0 != "contenthash" }
      + ["avatar", "header", "me.rainbow.displayName"]
  }

  static var profileTags: [String] {
    all.map(\.key).filter { $0 != "description" && $0 != "contenthash" }
      .flatMap { $0 == "name" ? [$0, "me.rainbow.displayName"] : [$0] }
  }

  static let profileLinks = [
    "com.twitter": "https://x.com/", "com.github": "https://github.com/",
    "com.instagram": "https://instagram.com/", "com.reddit": "https://reddit.com/",
    "org.telegram": "https://t.me/"
  ]
  static let profileLabels = [
    "url": "website", "com.twitter": "twitter", "com.github": "github",
    "com.instagram": "instagram", "com.reddit": "reddit", "org.telegram": "telegram"
  ]
  static let profileIcons = [
    "com.twitter": "X", "com.github": "GitHub", "com.instagram": "Instagram",
    "com.snapchat": "Snapchat", "com.discord": "Discord", "com.reddit": "Reddit",
    "org.telegram": "Telegram", "BTC": "BTC", "LTC": "LTC", "DOGE": "DOGE"
  ]

  func validationError(_ value: String) -> String? {
    guard !value.isEmpty else { return nil }
    switch key {
    case "BTC", "LTC", "DOGE":
      return (try? ENSCoinRecord.encode(key: key, value: value)) == nil ? L.t("profiles.create.invalid_asset", ["coin": key]) : nil
    case "contenthash":
      return (try? ENSContenthash.contenthash(value)) == nil ? L.t("profiles.create.invalid_content_hash") : nil
    case "email":
      return value.range(of: #"^\S+@\S+\.\S+$"#, options: .regularExpression) == nil ? L.t("profiles.create.invalid_email") : nil
    case "url":
      return value.range(of: #"[-a-zA-Z0-9@:%._+~#=]{1,256}\.[a-zA-Z0-9()]{1,6}\b([-a-zA-Z0-9()@:%_+.~#?&//=]*)"#, options: .regularExpression) == nil ? L.t("profiles.create.invalid_website") : nil
    case "com.twitter", "com.instagram", "com.discord", "com.github", "com.snapchat", "org.telegram", "com.reddit":
      let patterns = ["com.twitter": #"^\w*$"#, "com.instagram": #"^[\w.]*$"#, "com.discord": #"^\w+#[0-9]{4}$"#,
                      "com.github": #"^[\w.-]*$"#, "com.snapchat": #"^[\w.]*$"#, "org.telegram": #"^[\w#.]*$"#, "com.reddit": #"^[\w#.]*$"#]
      return value.range(of: patterns[key]!, options: .regularExpression) == nil ? L.t("profiles.create.invalid_username", ["app": label]) : nil
    default: return nil
    }
  }
}

struct ENSRecordChips: View {
  @Binding var selected: Set<String>
  @Binding var showAdditional: Bool

  var body: some View {
    ENSWrappingLayout(spacing: 10) {
      ForEach(Array(ENSRecordField.all.prefix(9))) { field in
        ENSSelectableChip(label: field.label, selected: selected.contains(field.key)) { toggle(field.key) }
      }
      ENSSelectableChip(label: "􀍠", selected: ENSRecordField.all.dropFirst(9).contains { selected.contains($0.key) }) {
        showAdditional = true
      }
    }
  }

  private func toggle(_ key: String) {
    if selected.contains(key) { selected.remove(key) } else { selected.insert(key) }
  }
}

struct ENSAdditionalRecordsSheet: View {
  @Binding var selected: Set<String>

  var body: some View {
    ScrollView {
      ENSWrappingLayout(spacing: 10) {
        ForEach(ENSRecordField.all) { field in
          ENSSelectableChip(label: field.label, selected: selected.contains(field.key)) {
            if selected.contains(field.key) { selected.remove(field.key) } else { selected.insert(field.key) }
          }
        }
      }.padding(.horizontal, 19).padding(.vertical, 24)
    }
    .rainbowBackground(.body)
    .accessibilityIdentifier("ens-additional-records-sheet")
  }
}

private struct ENSSelectableChip: View {
  let label: String
  let selected: Bool
  let action: () -> Void
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var inheritedMode
  @Environment(\.rainbowAccentColor) private var accent
  var body: some View {
    Button(action: action) {
      RText(label, .deprecated16, weight: .heavy, token: selected ? .accent : .secondary30)
        .padding(.horizontal, 8).frame(height: 30)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke((selected ? RForeground.accent : RForeground.secondary06).resolve(mode: inheritedMode ?? (scheme == .dark ? .dark : .light), accent: accent), lineWidth: 2))
    }.buttonStyle(.pressAnimation())
  }
}

private struct ENSWrappingLayout: Layout {
  let spacing: CGFloat
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? 0
    return CGSize(width: width, height: positions(subviews, width: width).height)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let layout = positions(subviews, width: bounds.width)
    for (index, point) in layout.points.enumerated() {
      subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
    }
  }
  private func positions(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], height: CGFloat) {
    var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
    var points: [CGPoint] = []
    for view in subviews {
      let size = view.sizeThatFits(.unspecified)
      if x > 0 && x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
      points.append(CGPoint(x: x, y: y))
      x += size.width + spacing
      rowHeight = max(rowHeight, size.height)
    }
    return (points, y + rowHeight)
  }
}

struct ENSIntroMarquee: View {
  let small: Bool
  let onSelect: (String) -> Void
  @State private var accounts: [ENSMarqueeAccount] = ENSMarqueeAccount.cached ?? ENSMarqueeAccount.initial
  @State private var epoch = Date()
  @State private var dragOffset: CGFloat = 0
  @GestureState private var dragging: CGFloat = 0
  @State private var contentWidth: CGFloat = 0
  @State private var pausedAt: Date?

  private var marqueeItems: some View {
    HStack(spacing: 0) {
      ForEach(accounts) { account in
        Button { onSelect(account.name) } label: {
          VStack(spacing: 13) {
            ENSAvatarCircle(url: URL(string: account.avatar), size: 80)
            RText(account.name, RainbowType(size: 12, lineHeight: 14, tracking: 0.6, weight: .semibold), token: .secondary50, numberOfLines: 1)
          }.padding(.horizontal, 12)
        }.buttonStyle(.pressAnimation(scaleTo: 0.8))
      }
    }
    .fixedSize()
  }

  var body: some View {
    TimelineView(.animation(paused: pausedAt != nil)) { timeline in
      let now = pausedAt ?? timeline.date
      let elapsed = now.timeIntervalSince(epoch)
      let distance = dragOffset + dragging - CGFloat(elapsed * 15)
      let offset = contentWidth > 0 ? distance.truncatingRemainder(dividingBy: contentWidth) : 0
      HStack(spacing: 0) {
        marqueeItems
          .background(GeometryReader { geometry in
            Color.clear.onAppear { contentWidth = geometry.size.width }
              .onChange(of: geometry.size.width) { _, width in contentWidth = width }
          })
        marqueeItems.accessibilityHidden(true)
        marqueeItems.accessibilityHidden(true)
      }
      .offset(x: offset > 0 ? offset - contentWidth : offset)
      .frame(maxWidth: .infinity, alignment: .leading)
      .clipped()
      .simultaneousGesture(
        DragGesture(minimumDistance: 6)
          .updating($dragging) { value, state, _ in state = value.translation.width }
          .onChanged { _ in if pausedAt == nil { pausedAt = Date() } }
          .onEnded { value in
            if let pausedAt { epoch = epoch.addingTimeInterval(Date().timeIntervalSince(pausedAt)) }
            dragOffset += value.translation.width
            pausedAt = nil
          }
      )
    }
    .frame(height: small ? 90 : 100)
    .task {
      do {
        let fetched = try await ENSMarqueeAccount.fetch()
        if !fetched.isEmpty { accounts = fetched }
      } catch {
        Logger(subsystem: Bundle.main.bundleIdentifier ?? "RainbowSwift", category: "ENS").error("Marquee fetch failed: \(error.localizedDescription, privacy: .public)")
      }
    }
    .accessibilityIdentifier("ens-names-marquee")
  }
}

private struct ENSMarqueeAccount: Codable, Identifiable {
  let name: String
  let avatar: String
  var id: String { name }
  static var cached: [ENSMarqueeAccount]? {
    WalletDataCache.load([ENSMarqueeAccount].self, name: "ens-marquee", address: "global", version: 2, maxAge: 4 * 7 * 24 * 60 * 60)
  }

  static let initial = ["nickbytes.eth", "vitalik.eth", "achal.eth", "sassal.eth", "alisha.eth", "moxey.eth", "pug.eth", "simona.eth", "shaq.eth", "nick.eth", "ped.eth", "maaria.eth", "jstn.eth", "notben.eth", "sarahguo.eth", "osdnk.eth", "skillet.eth", "worm.eth"].map {
    ENSMarqueeAccount(name: $0, avatar: "https://metadata.ens.domains/mainnet/avatar/\($0)?v=1.0")
  }

  static func fetch() async throws -> [ENSMarqueeAccount] {
    struct Envelope: Decodable {
      struct Payload: Decodable { struct Marquee: Decodable { let accounts: [ENSMarqueeAccount] }; let ensMarquee: Marquee? }
      let data: Payload?
    }
    guard let url = URL(string: Env.metadataBaseURL + "/v1/graph") else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["query": "query getEnsMarquee { ensMarquee { accounts { name address avatar } } }"])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
    let accounts = try JSONDecoder().decode(Envelope.self, from: data).data?.ensMarquee?.accounts ?? []
    WalletDataCache.save(accounts, name: "ens-marquee", address: "global", version: 2)
    return accounts
  }
}

struct SelectENSSheet: View {
  let names: [String]
  var primaryName: String? = nil
  let onSelect: (String) -> Void
  @Environment(\.dismiss) private var dismiss

  private var sorted: [String] {
    names.sorted { a, b in
      if a == primaryName { return b != primaryName }
      if b == primaryName { return false }
      return a.localizedStandardCompare(b) == .orderedAscending
    }
  }
  var body: some View {
    VStack(spacing: 24) {
      RText(L.t("profiles.select_ens_name"), RainbowType(size: 18, lineHeight: 21, tracking: 0.6, weight: .heavy), token: .primary)
        .padding(.top, 6)
      ScrollView {
        LazyVStack(spacing: 19) {
          ForEach(sorted, id: \.self) { name in
            Button {
              onSelect(name)
              dismiss()
            } label: {
              HStack(spacing: 10) {
                ENSSelectAvatar(url: URL(string: "https://metadata.ens.domains/mainnet/avatar/\(name)?v=1.0"))
                RText(name, .deprecated16, weight: .bold, token: .primary, numberOfLines: 1)
                Spacer()
              }
            }.buttonStyle(.pressAnimation(scaleTo: 0.95))
          }
        }.padding(.horizontal, 19).padding(.bottom, 50)
      }
    }.background(RColor.surfacePrimary)
  }
}

// MARK: - Body-background and avatar shadow helpers

/// `BackgroundProvider color="body (Deprecated)"` (design-system/components/BackgroundProvider/BackgroundProvider.tsx:23-48):
/// resolves the body color for the inherited mode, hands it to the child, and sets that background's color mode.
private struct ENSBodyBackground<Content: View>: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var inheritedMode
  @ViewBuilder let content: (Color) -> Content

  var body: some View {
    let mode = inheritedMode ?? (scheme == .dark ? .dark : .light)
    let background = RBackground.body.resolve(mode: mode, accent: nil)
    content(background.color).environment(\.colorMode, background.mode)
  }
}

/// design-system/layout/shadow.ts:222-225 `'15px light (Deprecated)'`: ios [{ x 0, y 5, blur 15, opacity 0.15 }] with the
/// last layer colored `shadowFar` (palettes.ts:668-675: light #25292E, dark grey100 black); iOS radius = blur / 2
/// (components/private/ApplyShadow/IOSShadow.tsx).
private struct ENSAvatarShadow: ViewModifier {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var inheritedMode

  func body(content: Content) -> some View {
    let mode = inheritedMode ?? (scheme == .dark ? .dark : .light)
    content.shadow(color: RForeground.shadowFar.resolve(mode: mode).opacity(0.15), radius: 7.5, x: 0, y: 5)
  }
}

// RN `Box background="body (Deprecated)" borderRadius={size / 2} shadow="15px light (Deprecated)"` wrapping an `ImgixImage`
// (registration/IntroMarquee.tsx:97-106, ENSConfirmRegisterSheet.tsx:338-354, RegistrationAvatar.tsx:143-160)
// ENSAvatarCircle
// +-- Circle body background (shadow 15px light)
// +-- AsyncImage clipped to the circle (transparent until loaded)
struct ENSAvatarCircle: View {
  let url: URL?
  let size: CGFloat

  var body: some View {
    ENSBodyBackground { fill in
      Circle().fill(fill)
        .frame(width: size, height: size)
        .modifier(ENSAvatarShadow())
        .overlay {
          AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
            .frame(width: size, height: size)
            .clipShape(Circle())
        }
    }
  }
}

/// `useForegroundColor('accent')` for the inherited mode and accent.
private struct ENSAccentReader<Content: View>: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var inheritedMode
  @Environment(\.rainbowAccentColor) private var accent
  @ViewBuilder let content: (Color) -> Content

  var body: some View {
    content(RForeground.accent.resolve(mode: inheritedMode ?? (scheme == .dark ? .dark : .light), accent: accent))
  }
}

// MARK: - AvatarCoverPhotoMaskSvg

/// Port of src/components/svg/AvatarCoverPhotoMaskSvg.tsx: the 96x29 viewBox path rendered in a 96x32 frame
/// (`xMidYMid meet`, scale 1, so the artwork is centered vertically with 1.5 of slack above and below).
/// The arch is the body-colored notch cut into the cover photo around the avatar's top edge; the 5-high
/// strip below it continues the notch into the body background.
struct ENSAvatarCoverPhotoMask: Shape {
  func path(in rect: CGRect) -> Path {
    let scale = min(rect.width / 96, rect.height / 32)
    let originX = rect.midX - 48 * scale
    let originY = rect.midY - 14.5 * scale
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: originX + x * scale, y: originY + y * scale) }
    var path = Path()
    path.move(to: point(9.22449, 23.5))
    path.addLine(to: point(0, 23.5))
    path.addLine(to: point(0, 28.5))
    path.addLine(to: point(96, 28.5))
    path.addLine(to: point(96, 23.5))
    path.addLine(to: point(86.7755, 23.5))
    path.addCurve(to: point(82.6939, 21.051), control1: point(85.0671, 23.5), control2: point(83.4978, 22.5584))
    path.addCurve(to: point(13.3061, 21.051), control1: point(67.8912, -6.70409), control2: point(28.1088, -6.70408))
    path.addCurve(to: point(9.22449, 23.5), control1: point(12.5022, 22.5584), control2: point(10.9329, 23.5))
    path.closeSubpath()
    return path
  }
}

// MARK: - RegistrationAvatar

// Port of src/features/ens/components/registration/RegistrationAvatar.tsx
// ENSRegistrationAvatar: 70 x 70 (:29, :126)
// +-- AvatarCoverPhotoMask: BackgroundProvider body, 96 x 32, top -6, centered (:127-131)
// +-- isLoading: Skeleton circle 70 (:132-135)
// +-- ENSSelectImageControl: ContextMenu when showMenu else ButtonPressAnimation (:137-141, :123)
//     +-- avatar url: body background, shadow 15px light, image 70 (:143-160)
//     +-- no url: accent @ 0x10 alpha circle, accent glyph 18/27 heavy (:142, :161-167)
struct ENSRegistrationAvatar: View {
  let url: URL?
  var isLoading = false
  let actions: ENSImageActions
  private let size: CGFloat = 70

  var body: some View {
    Color.clear
      .frame(width: size, height: size)
      .background(alignment: .top) {
        ENSBodyBackground { fill in
          ENSAvatarCoverPhotoMask().fill(fill).frame(width: 96, height: 32).offset(y: -6)
        }
      }
      .overlay {
        if isLoading {
          Skeleton { Circle() }.frame(width: size, height: size)
        } else {
          ENSSelectImageControl(
            kind: .avatar,
            actions: actions,
            hasImage: url != nil,
            testID: "use-select-image-avatar"
          ) {
            if let url {
              ENSAvatarCircle(url: url, size: size)
            } else {
              ENSAccentReader { accent in
                ZStack {
                  Circle().fill(accent.opacity(ENSRegistrationCover.accentTintAlpha))
                  RText(" 􀣵 ", RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy), token: .accent)
                }.frame(width: size, height: size)
              }
            }
          }
        }
      }
  }
}

// MARK: - RegistrationCover

// Port of src/features/ens/components/registration/RegistrationCover.tsx
// ENSRegistrationCover: height 126
// +-- isLoading: Skeleton rectangle 126 (:121-129)
// +-- ENSSelectImageControl: ContextMenu when showMenu else ButtonPressAnimation scale 1 (:131-137, :119)
//     +-- accent @ 0x10 alpha fill (:137-150)
//     |   +-- no url, uploading or image loading: centered accent label 18/27 heavy "<glyph> Add Cover | Uploading" (:151-155)
//     +-- url and not uploading: image 126, covers the fill; load end clears the loading label (:158-169)
// iOS draws RadialGradient colors [accent+'10', accent+'33'] with stops [0.6, 0] (:144-145), no center/radius, so
// react-native-radial-gradient's defaults apply (SRSRadialGradientLayer.m: center = bounds center, end radius =
// max(width, height)). CGGradient evaluates a position before the first location (0.6) as the first color; the
// farthest visible corner of a screen-wide, 126-high cover is ~0.52 of that radius, so the visible fill is the flat
// accent+'10', which is also the Android branch (:148). [INFERENCE: CoreGraphics behavior for non-increasing stops]
struct ENSRegistrationCover: View {
  let url: URL?
  var isLoading = false
  var isUploading = false
  let actions: ENSImageActions
  /// RegistrationCover.tsx:87 `isLoadingImage`: set when an upload succeeds, cleared by the image's `onLoadEnd`.
  @State private var isLoadingImage = false
  private let height: CGFloat = 126

  /// `accentColor + '10'`: 0x10 / 0xFF alpha.
  fileprivate static let accentTintAlpha: Double = 16.0 / 255.0

  /// RegistrationCover.tsx:111-114 `onUploadSuccess`: write the IPFS url, then show the loading label until `onLoadEnd`.
  private var actionsMarkingImageLoading: ENSImageActions {
    var marked = actions
    marked.onUploaded = { value in
      isLoadingImage = true
      actions.onUploaded(value)
    }
    return marked
  }

  var body: some View {
    if isLoading {
      Skeleton { Rectangle() }.frame(height: height)
    } else {
      ENSSelectImageControl(
        kind: .cover,
        actions: actionsMarkingImageLoading,
        hasImage: url != nil,
        testID: "use-select-image-cover"
      ) {
        ENSAccentReader { accent in
          ZStack {
            accent.opacity(Self.accentTintAlpha)
            if url == nil || isUploading || isLoadingImage {
              RText(
                "􀣵 " + L.t(isUploading || isLoadingImage ? "profiles.create.uploading" : "profiles.create.add_cover"),
                RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy),
                token: .accent,
                align: .center
              )
            }
            if let url, !isUploading {
              ENSLoadEndImage(url: url) { isLoadingImage = false }
            }
          }
          .frame(maxWidth: .infinity).frame(height: height).clipped()
        }
      }
    }
  }
}

// MARK: - TextRecordsForm placeholder

// Port of the isLoading branch of src/features/ens/components/registration/TextRecordsForm.tsx:54-66, :96-105
// ENSRecordsFormSkeleton: height 300, top 19
// +-- Skeleton: five FakeField, spacing 30
//     +-- FakeField: columns spacing 10; 1/3 width bar and the rest, each height 16
struct ENSRecordsFormSkeleton: View {
  var body: some View {
    Skeleton {
      VStack(spacing: 30) {
        ForEach(0..<5, id: \.self) { _ in
          GeometryReader { geometry in
            // Columns space 10: the 1/3 column includes its 10 gap; Columns' negative right margin widens the rest.
            let width = geometry.size.width
            HStack(spacing: 10) {
              RoundedRectangle(cornerRadius: 8).frame(width: width / 3 - 10, height: 16)
              RoundedRectangle(cornerRadius: 8).frame(width: width * 2 / 3, height: 16)
            }
          }.frame(height: 16)
        }
      }
      .padding(.top, 19)
    }
    .frame(height: 300)
  }
}

// MARK: - SearchInput

/// `state` of src/features/ens/components/registration/SearchInput.tsx:20; nil is the plain rainbow variant.
enum ENSSearchInputState: Equatable {
  case success, warning
}

// Port of src/features/ens/components/registration/SearchInput.tsx and SearchInputGradientBackground.tsx
// ENSSearchInput: height 64, stroke 3 (SearchInput.tsx:43-44)
// +-- gradient fill masked by a pill (:47-56)
// +-- tint gradient fill masked by a pill inset 3 (:57-70)
// +-- row: inset left 15, right 19 (:71-121)
//     +-- icon column 42 x 64: gradient masked by the glyph (top 22) or a 28 spinner (:75-94)
//     +-- text input, 30/34 heavy primary, top 1.5 (:95-111)
//     +-- ".eth" 30/34 heavy primary, right aligned (:113-118)
struct ENSSearchInput: View {
  @Binding var text: String
  var isLoading = false
  var state: ENSSearchInputState?
  var selectionColor: Color
  @FocusState private var focused: Bool
  private let height: CGFloat = 64
  private let strokeWidth: CGFloat = 3
  private let heading = RainbowType(size: 30, lineHeight: 34, tracking: 0.6, weight: .heavy)

  var body: some View {
    ZStack {
      ENSSearchGradient(state: state, tint: false).mask(Capsule())
      ENSSearchGradient(state: state, tint: true).mask(Capsule().inset(by: strokeWidth))
      HStack(spacing: 0) {
        ENSSearchGradient(state: state, tint: false)
          .frame(width: 42, height: height)
          .mask(alignment: .topLeading) {
            if isLoading {
              // Spinner.tsx:37 suppresses the spinner in test mode.
              if !AppEnvironment.isTest {
                ENSSearchSpinner().frame(width: 28, height: 28).padding(.leading, -8).padding(.top, 22 - 4)
              }
            } else {
              RText("􀊫", heading, token: .primary).padding(.top, 22)
            }
          }
        TextField("", text: $text)
          .font(.custom(RainbowWeight.heavy.rawValue, size: heading.size)).tracking(heading.tracking)
          .rainbowForeground(.primary)
          .tint(selectionColor)
          .autocorrectionDisabled()
          .textInputAutocapitalization(.never)
          .focused($focused)
          .frame(height: height).offset(y: 1.5)
          .accessibilityIdentifier("ens-search-input")
        RText(".eth", heading, token: .primary, align: .trailing)
      }
      .padding(.leading, 15).padding(.trailing, 19)
    }
    .onAppear { focused = true }
    .frame(height: height)
  }
}

/// SearchInputGradientBackground.tsx:21-95. Layers rainbow, success, warning are stacked in that order; a layer is
/// visible when it is the current state or the `rainbow` variant, with a 200 ms opacity transition (:91-95).
/// RadialGradientBackground.tsx:13-31 centers each gradient on (deviceWidth, height / 2) with radius deviceWidth,
/// measured from the gradient view's own left edge.
private struct ENSSearchGradient: View {
  let state: ENSSearchInputState?
  let tint: Bool
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var inheritedMode

  private enum Layer: CaseIterable {
    case rainbow, success, warning

    /// styles/colors.ts gradients (light :213-228 / dark :290-312): vividRainbow, success, warning and their tints.
    func colors(tint: Bool, dark: Bool) -> [UInt32] {
      switch (self, tint, dark) {
      case (.rainbow, false, _): [0xFFB114, 0xFF54BB, 0x00F0FF]
      case (.rainbow, true, false): [0xFFFAF1, 0xFFF5FB, 0xF0FEFF]
      case (.rainbow, true, true): [0x201C19, 0x201723, 0x112028]
      case (.success, false, _): [0xFAFF00, 0x2CCC00]
      case (.success, true, false): [0xFFFFF0, 0xFCFEFB]
      case (.success, true, true): [0x202118, 0x141E18]
      case (.warning, false, _): [0xFFD963, 0xFFB200]
      case (.warning, true, false): [0xFFFDF6, 0xFFFBF2]
      case (.warning, true, true): [0x201F1E, 0x201C18]
      }
    }

    var stops: [CGFloat] { self == .rainbow ? [0, 0.6354, 1] : [0, 1] }

    func isVisible(_ state: ENSSearchInputState?) -> Bool {
      switch self {
      case .rainbow: true
      case .success: state == .success
      case .warning: state == .warning
      }
    }
  }

  var body: some View {
    let dark = (inheritedMode ?? (scheme == .dark ? .dark : .light)).isDark
    let deviceWidth = UIScreen.main.bounds.width
    GeometryReader { geometry in
      ZStack {
        ForEach(Layer.allCases, id: \.self) { layer in
          RadialGradient(
            gradient: Gradient(stops: zip(layer.colors(tint: tint, dark: dark), layer.stops).map { Gradient.Stop(color: Color(hex: $0.0), location: $0.1) }),
            center: UnitPoint(x: deviceWidth / max(geometry.size.width, 1), y: 0.5),
            startRadius: 0,
            endRadius: deviceWidth
          )
          .opacity(layer.isVisible(state) ? 1 : 0)
        }
      }
      .animation(.easeInOut(duration: 0.2), value: state)
    }
  }
}

/// components/Spinner.tsx: `spinner.png` (Assets.xcassets/Spinner, template-tinted; only its alpha shows through the
/// mask) at 28 x 28 inside SpinAnimation (linear, 1000 ms per turn, repeating). Not rendered under IS_TEST
/// (Spinner.tsx:37).
private struct ENSSearchSpinner: View {
  @State private var rotation = 0.0

  var body: some View {
    Image("Spinner")
      .renderingMode(.template)
      .resizable()
      .frame(width: 28, height: 28)
      .rotationEffect(.degrees(rotation))
      .onAppear { withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { rotation = 360 } }
  }
}

// MARK: - ENSAssignRecordsSheet bottom actions

// Port of ENSAssignRecordsBottomActions Shadow (src/features/ens/screens/ENSAssignRecordsSheet.tsx:392-425)
// ENSBottomActionsShadow: pinned to the top of the bottom actions
// +-- body box height 30, shadow shadowFar @ 0.08, blur 30, y -10 (:395-420)
// +-- body box height 46 (:421)
struct ENSBottomActionsShadow: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var inheritedMode

  var body: some View {
    let mode = inheritedMode ?? (scheme == .dark ? .dark : .light)
    ENSBodyBackground { fill in
      ZStack(alignment: .top) {
        Rectangle().fill(fill).frame(height: 30)
          .shadow(color: RForeground.shadowFar.resolve(mode: mode).opacity(0.08), radius: 15, x: 0, y: -10)
        Rectangle().fill(fill).frame(height: 46)
      }
    }
  }
}

// Port of HideKeyboardButton (src/features/ens/screens/ENSAssignRecordsSheet.tsx:347-390)
// ENSHideKeyboardButton: opacity 0/1 over 100 ms with keyboard will-show/hide
// +-- press scale 0.8
//     +-- accent circle 30, shadow 15px light (:377)
//         +-- centered glyph 14/19 heavy primary, top 2
struct ENSHideKeyboardButton: View {
  @State private var visible = false

  var body: some View {
    Button {
      UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    } label: {
      RText("􀆈", .deprecated14, weight: .heavy, token: .primary, align: .center)
        .padding(.top, 2)
        .frame(width: 30, height: 30)
        .rainbowBackground(.accent, in: Circle())
        .modifier(ENSAvatarShadow())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.8))
    .opacity(visible ? 1 : 0)
    .allowsHitTesting(visible)
    .animation(.easeInOut(duration: 0.1), value: visible)
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in visible = true }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in visible = false }
    .accessibilityIdentifier("hide-keyboard-button")
  }
}

// MARK: - SelectENSSheet avatar

// Port of SelectENSSheet row avatar (src/features/ens/screens/SelectENSSheet.tsx:66-75, ENSAvatar :124-149)
// ENSSelectAvatar: 40 x 40
// +-- accent circle, accent = secondary06 (:66-75)
//     +-- loaded avatar image 40
//     +-- otherwise glyph 20/24 bold, accent blueGreyDark30 (:143-147)
private struct ENSSelectAvatar: View {
  let url: URL?
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var inheritedMode

  var body: some View {
    Circle()
      .fill(RForeground.secondary06.resolve(mode: inheritedMode ?? (scheme == .dark ? .dark : .light)))
      .frame(width: 40, height: 40)
      .overlay {
        AsyncImage(url: url) { phase in
          if let image = phase.image {
            image.resizable().scaledToFill()
          } else {
            RText("􀉭", RainbowType(size: 20, lineHeight: 24, tracking: 0.6, weight: .bold), color: RColor.Legacy.blueGreyDark30, align: .trailing)
          }
        }
        .frame(width: 40, height: 40)
        .clipShape(Circle())
      }
  }
}

// MARK: - Image selection (useSelectImageMenu, useImagePicker, Pinata upload)

/// `getSeenOnchainDataDisclaimer` / `saveSeenOnchainDataDisclaimer` (features/ens/data/profilePreferences.ts:3-5).
enum ENSProfilePreferences {
  private static let seenOnchainDisclaimerKey = "ensProfile.seenOnchainDisclaimer"

  static var seenOnchainDisclaimer: Bool {
    get { UserDefaults.standard.bool(forKey: seenOnchainDisclaimerKey) }
    set { UserDefaults.standard.set(newValue, forKey: seenOnchainDisclaimerKey) }
  }
}

/// features/ens/utils/records.ts:30-60: ENS NFT image records, `eip155:1/<standard>:<contract>/<tokenId>`.
enum ENSNFTRecord {
  static func isRecord(_ value: String?) -> Bool { value?.contains("eip155:1") == true }

  static func stringify(_ token: UniqueToken) -> String {
    "eip155:1/\((token.standard ?? "").lowercased()):\(token.contractAddress ?? "")/\(token.tokenId)"
  }
}

/// The callbacks RegistrationAvatar.tsx:93-121 and RegistrationCover.tsx:89-117 hand to `useSelectImageMenu`,
/// plus the explain-sheet gate (:123-139 / :119-135).
struct ENSImageActions {
  var hasSeenExplainSheet: Bool
  var enableNFTs: Bool
  var onShowExplainSheet: () -> Void
  /// `onChangeImage({ asset })`.
  var onSelectNFT: (UniqueToken) -> Void
  var onRemove: () -> Void
  var onUploading: (Bool) -> Void
  /// `onUploadSuccess({ data })`: receives `data.url`.
  var onUploaded: (String) -> Void
  var onUploadError: () -> Void
}

enum ENSImageKind {
  case avatar, cover

  /// `imagePickerOptions` width/height (RegistrationAvatar.tsx:93-100, RegistrationCover.tsx:89-96).
  var pickerSize: (width: Int, height: Int) { self == .avatar ? (400, 400) : (1500, 500) }
  /// ButtonPressAnimation `scaleTo`: default 0.86 for the avatar, 1 for the cover (RegistrationCover.tsx:134).
  var scaleTo: CGFloat { self == .avatar ? 0.86 : 1 }
}

/// `uploadId` and `isFocused` refs of hooks/useSelectImageMenu.tsx:77-95.
private final class ENSUploadTracker {
  var id = 0
  var isFocused = true

  @discardableResult
  func next() -> Int {
    id += 1
    return id
  }
}

// Port of hooks/useSelectImageMenu.tsx with the RegistrationAvatar / RegistrationCover press handling
// ENSSelectImageControl
// +-- showMenu: Menu (ContextMenuButton, tap opens) with items (:18-50, :97-100, :162-178)
// |   +-- library "Upload a Photo" (photo.on.rectangle.angled)
// |   +-- nft "Choose an NFT" (square.grid.2x2), only when enableNFTs
// |   +-- remove "Remove" (trash, destructive), only when an image exists
// +-- otherwise: Button with press animation; explain sheet until seen, avatar under IS_TEST picks an NFT, else the picker
// +-- picker: UIImagePickerController (expo-image-picker allowsEditing path), then useImagePicker resize/crop
// +-- NFT: SelectUniqueTokenSheet (SELECT_UNIQUE_TOKEN_SHEET)
struct ENSSelectImageControl<Content: View>: View {
  let kind: ENSImageKind
  let actions: ENSImageActions
  let hasImage: Bool
  let testID: String
  @ViewBuilder let label: () -> Content

  @State private var showPicker = false
  @State private var showNFTs = false
  @State private var uploads = ENSUploadTracker()

  /// RegistrationAvatar.tsx:123 (also `!IS_TEST`) and RegistrationCover.tsx:119.
  private var showMenu: Bool {
    switch kind {
    case .avatar: actions.hasSeenExplainSheet && !AppEnvironment.isTest && (actions.enableNFTs || hasImage)
    case .cover: actions.hasSeenExplainSheet && (actions.enableNFTs || hasImage)
    }
  }

  var body: some View {
    Group {
      if showMenu {
        Menu {
          Button { handleSelectImage() } label: {
            Label(L.t("profiles.create.upload_photo"), systemImage: "photo.on.rectangle.angled")
          }
          if actions.enableNFTs {
            Button { handleSelectNFT() } label: {
              Label(L.t("profiles.create.choose_nft"), systemImage: "square.grid.2x2")
            }
          }
          if hasImage {
            Button(role: .destructive) { handleRemove() } label: {
              Label(L.t("profiles.create.remove"), systemImage: "trash")
            }
          }
        } label: {
          label()
        }
        .buttonStyle(.pressAnimation(scaleTo: kind.scaleTo))
        .accessibilityIdentifier(testID)
      } else {
        Button(action: handlePress) { label() }
          .buttonStyle(.pressAnimation(scaleTo: kind.scaleTo))
          .accessibilityIdentifier(testID)
      }
    }
    .onAppear { uploads.isFocused = true }
    .onDisappear { uploads.isFocused = false }
    .fullScreenCover(isPresented: $showPicker) {
      ENSImagePicker { picked in
        showPicker = false
        if let picked { Task { await upload(picked) } }
      }
      .ignoresSafeArea()
      .statusBarHidden()
    }
    .sheet(isPresented: $showNFTs) {
      SelectUniqueTokenSheet { token in
        uploads.next()
        actions.onUploading(false)
        actions.onSelectNFT(token)
      }
    }
  }

  /// RegistrationAvatar.tsx:139 / RegistrationCover.tsx:133 `onPress`.
  private func handlePress() {
    if !actions.hasSeenExplainSheet {
      actions.onShowExplainSheet()
    } else if kind == .avatar && AppEnvironment.isTest {
      handleSelectNFT()
    } else {
      handleSelectImage()
    }
  }

  private func handleSelectImage() { showPicker = true }

  private func handleSelectNFT() { showNFTs = true }

  /// useSelectImageMenu.tsx:153-157.
  private func handleRemove() {
    uploads.next()
    actions.onUploading(false)
    actions.onRemove()
  }

  /// useSelectImageMenu.tsx:102-131 with `uploadToIPFS: true`; a failed resize/crop ends the call silently, as the
  /// un-caught rejection in `openPicker` does.
  @MainActor
  private func upload(_ picked: ENSPickedImage) async {
    let size = kind.pickerSize
    guard let image = try? ENSImageProcessing.coverCrop(picked, width: size.width, height: size.height) else { return }
    let id = uploads.next()
    actions.onUploading(true)
    do {
      // image.fileName is undefined after the manipulator, so filename is the last path component and mime is ''.
      let url = try await ENSPinata.uploadImage(path: image.path, filename: image.lastPathComponent, mime: "")
      if uploads.isFocused && id == uploads.id { actions.onUploaded(url) }
    } catch {
      if uploads.isFocused && id == uploads.id { actions.onUploadError() }
    }
    if id == uploads.id { actions.onUploading(false) }
  }
}

/// `ImgixImage` with `onLoadEnd` (RegistrationCover.tsx:158-166): the callback fires once the image has loaded or failed.
private struct ENSLoadEndImage: View {
  let url: URL
  let onLoadEnd: () -> Void

  var body: some View {
    AsyncImage(url: url) { phase in
      switch phase {
      case .success(let image): image.resizable().scaledToFill().onAppear(perform: onLoadEnd)
      case .failure: Color.clear.onAppear(perform: onLoadEnd)
      default: Color.clear
      }
    }
  }
}

// MARK: - expo-image-picker (ios/ImagePickerModule.swift launchLegacyImagePicker, MediaHandler.handleImage)

/// Picker result: the `uri`, `width` and `height` of the written ImagePickerAsset.
struct ENSPickedImage {
  let url: URL
  let width: CGFloat
  let height: CGFloat
}

/// `launchImageLibraryAsync({ allowsEditing: true, quality: 1, mediaTypes: 'images' })` on iOS: the system library picker
/// with its crop editor, the cropped image written at full quality (PNG for PNG/WEBP/BMP sources, a re-encoded GIF for GIF, else JPEG).
struct ENSImagePicker: UIViewControllerRepresentable {
  let onFinish: (ENSPickedImage?) -> Void

  func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

  func makeUIViewController(context: Context) -> UIImagePickerController {
    let picker = UIImagePickerController()
    picker.fixCannotMoveEditingBox()
    picker.sourceType = .photoLibrary
    picker.mediaTypes = [UTType.image.identifier]
    picker.allowsEditing = true
    picker.videoMaximumDuration = 600
    picker.delegate = context.coordinator
    return picker
  }

  func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

  final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    let onFinish: (ENSPickedImage?) -> Void

    init(onFinish: @escaping (ENSPickedImage?) -> Void) { self.onFinish = onFinish }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onFinish(nil) }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
      // A read or write failure rejects in expo; useImagePicker.ts:19-30 swallows it and returns null.
      onFinish(try? ENSImageProcessing.write(info))
    }
  }
}

private extension UIImagePickerController {
  /// expo-image-picker UIImagePickerControllerExtentsion.swift `fixCannotMoveEditingBox`.
  func fixCannotMoveEditingBox() {
    if let cropView, let scrollView, scrollView.contentOffset.y == 0 {
      let top = cropView.frame.minY + view.safeAreaInsets.top
      let bottom = scrollView.frame.height - cropView.frame.height - top
      scrollView.contentInset = UIEdgeInsets(top: top, left: 0, bottom: bottom, right: 0)

      var offset: CGFloat = 0
      if scrollView.contentSize.height > scrollView.contentSize.width {
        offset = 0.5 * (scrollView.contentSize.height - scrollView.contentSize.width)
      }
      scrollView.contentOffset = CGPoint(x: 0, y: -top + offset)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
      self?.fixCannotMoveEditingBox()
    }
  }

  var cropView: UIView? { Self.findCropView(from: view) }
  var scrollView: UIScrollView? { Self.findScrollView(from: view) }

  private static func findCropView(from view: UIView) -> UIView? {
    let width = UIScreen.main.bounds.width
    if width == view.bounds.size.height { return view }
    for subview in view.subviews {
      if let cropView = findCropView(from: subview) { return cropView }
    }
    return nil
  }

  private static func findScrollView(from view: UIView) -> UIScrollView? {
    if let scrollView = view as? UIScrollView { return scrollView }
    for subview in view.subviews {
      if let scrollView = findScrollView(from: subview) { return scrollView }
    }
    return nil
  }
}

private extension UIImage {
  /// expo-image-picker UIImage+fixOrientation.swift: bake the EXIF orientation into the bitmap.
  func fixedOrientation() -> UIImage {
    guard imageOrientation != .up else { return self }
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    return UIGraphicsImageRenderer(size: size, format: format).image { _ in
      draw(in: CGRect(origin: .zero, size: size))
    }
  }
}

enum ENSImageProcessing {
  private static func cacheFile(_ directory: String, _ fileExtension: String) throws -> URL {
    let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(directory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder.appendingPathComponent(UUID().uuidString + fileExtension)
  }

  /// ImageUtils.readImageFrom + readDataAndFileExtension + MediaHandler.handleImage (allowsEditing, quality 1).
  fileprivate static func write(_ info: [UIImagePickerController.InfoKey: Any]) throws -> ENSPickedImage {
    let image: UIImage
    if let edited = info[.editedImage] as? UIImage {
      image = edited.fixedOrientation()
    } else if let original = info[.originalImage] as? UIImage {
      if let cropRect = info[.cropRect] as? CGRect, let cropped = original.cgImage?.cropping(to: cropRect) {
        image = UIImage(cgImage: cropped, scale: original.scale, orientation: original.imageOrientation).fixedOrientation()
      } else {
        image = original.fixedOrientation()
      }
    } else {
      throw CocoaError(.fileReadCorruptFile)
    }

    let reference = (info[.referenceURL] as? URL)?.absoluteString ?? ""
    let data: Data?
    let fileExtension: String
    if reference.contains("ext=PNG") || reference.contains("ext=WEBP") || reference.contains("ext=BMP") {
      data = image.pngData()
      fileExtension = ".png"
    } else if reference.contains("ext=GIF") {
      // ImageUtils.readDataAndFileExtension `ext=GIF`: re-encode the source GIF's frames, cropped to the editor's rect.
      let source = (info[.imageURL] as? URL).flatMap { try? Data(contentsOf: $0) } ?? image.jpegData(compressionQuality: 1)
      data = try processGifData(
        inputData: source,
        compressionQuality: 1,
        initialMetadata: info[.mediaMetadata] as? [String: Any],
        cropRect: info[.cropRect] as? CGRect
      )
      fileExtension = ".gif"
    } else {
      data = image.jpegData(compressionQuality: 1)
      fileExtension = ".jpg"
    }
    guard let data else { throw CocoaError(.fileWriteUnknown) }
    let url = try cacheFile("ImagePicker", fileExtension)
    try data.write(to: url, options: .atomic)
    return ENSPickedImage(url: url, width: image.size.width, height: image.size.height)
  }

  /// expo-image-picker ImageUtils.processGifData: an uncropped quality-1 GIF passes through; otherwise every frame is
  /// cropped and re-encoded into a new GIF that keeps the frame and container properties.
  private static func processGifData(inputData: Data?, compressionQuality: Double, initialMetadata: [String: Any]?, cropRect: CGRect?) throws -> Data? {
    if cropRect == nil && compressionQuality >= 1 { return inputData }
    guard let sourceData = inputData, let imageSource = CGImageSourceCreateWithData(sourceData as CFData, nil) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let gifProperties = CGImageSourceCopyProperties(imageSource, nil) as? [String: Any]
    let frameCount = CGImageSourceGetCount(imageSource)
    let destinationData = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(destinationData, UTType.gif.identifier as CFString, frameCount, nil) else {
      throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationSetProperties(destination, (initialMetadata ?? gifProperties) as CFDictionary?)
    for frameIndex in 0..<frameCount {
      guard var cgImage = CGImageSourceCreateImageAtIndex(imageSource, frameIndex, nil) else { throw CocoaError(.fileReadCorruptFile) }
      var frameProperties = CGImageSourceCopyPropertiesAtIndex(imageSource, frameIndex, nil) as? [String: Any] ?? [:]
      if let cropRect { cgImage = cgImage.cropping(to: cropRect) ?? cgImage }
      frameProperties[kCGImageDestinationLossyCompressionQuality as String] = compressionQuality
      CGImageDestinationAddImage(destination, cgImage, frameProperties as CFDictionary)
    }
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return destinationData as Data
  }

  /// hooks/useImagePicker.ts:30-47: scale to cover `width` x `height`, center-crop, save as a JPEG at quality 1
  /// (expo-image-manipulator `saveAsync()` defaults) in Caches/ImageManipulator.
  static func coverCrop(_ picked: ENSPickedImage, width: Int, height: Int) throws -> URL {
    let scale = max(CGFloat(width) / picked.width, CGFloat(height) / picked.height)
    let resizedWidth = ceil(picked.width * scale)
    let resizedHeight = ceil(picked.height * scale)
    let originX = floor((resizedWidth - CGFloat(width)) / 2)
    let originY = floor((resizedHeight - CGFloat(height)) / 2)
    guard let source = UIImage(contentsOfFile: picked.url.path) else { throw CocoaError(.fileReadCorruptFile) }
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let cropped = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { _ in
      source.draw(in: CGRect(x: -originX, y: -originY, width: resizedWidth, height: resizedHeight))
    }
    guard let data = cropped.jpegData(compressionQuality: 1) else { throw CocoaError(.fileWriteUnknown) }
    let url = try cacheFile("ImageManipulator", ".jpg")
    try data.write(to: url, options: .atomic)
    return url
  }
}

// MARK: - Pinata

/// Port of `uploadImage` (src/handlers/pinata.ts) over react-native-fs `uploadFiles` (ios/Uploader.m): one multipart
/// POST to `${PINATA_API_URL}/pinning/pinFileToIPFS`, file field `file`, Pinata key headers. Like RN there is no status
/// check and no endpoint fallback: an unset PINATA_API_URL produces a host-less URL that the request rejects.
enum ENSPinata {
  static func uploadImage(path: String, filename: String, mime: String) async throws -> String {
    guard let endpoint = URL(string: Env.pinataAPIURL + "/pinning/pinFileToIPFS") else { throw URLError(.badURL) }
    let boundary = "----" + UUID().uuidString
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    request.setValue(Env.pinataAPIKey, forHTTPHeaderField: "pinata_api_key")
    request.setValue(Env.pinataAPISecret, forHTTPHeaderField: "pinata_secret_api_key")

    var body = Data()
    // Uploader.m:70-74: a missing file is skipped and the request still goes out.
    if let file = FileManager.default.contents(atPath: path) {
      body.append(Data("--\(boundary)\r\n".utf8))
      body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".utf8))
      body.append(Data("Content-Type: \(mime)\r\n".utf8))
      body.append(Data("Content-Length: \(file.count)\r\n\r\n".utf8))
      body.append(file)
      body.append(Data("\r\n".utf8))
    }
    body.append(Data("--\(boundary)--\r\n".utf8))
    request.httpBody = body

    let (data, _) = try await URLSession(configuration: .default).data(for: request)
    // JSON.parse(response.body): a non-JSON body throws; a JSON error body parses and leaves IpfsHash undefined.
    guard let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw URLError(.cannotParseResponse) }
    let hash = (parsed["IpfsHash"] as? String) ?? "undefined"
    return "\(Env.pinataGatewayURL)/ipfs/\(hash)"
  }
}

// Port of src/components/animations/HourglassAnimation.tsx
struct ENSCommitHourglass: View {
  let accent: Color

  var body: some View {
    TimelineView(.animation) { context in
      let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.6) / 1.2
      let segment = Int(phase)
      let fraction = phase - Double(segment)
      let eased = (1 - cos(fraction * .pi)) / 2
      let start = segment == 0 ? 0.0 : segment == 1 ? 180.0 : 0.0
      let end = segment == 0 ? 180.0 : segment == 1 ? 0.0 : -180.0
      let angle = start + (end - start) * eased
      Canvas { canvas, _ in
        let hourglass = Path { path in
          path.move(to: CGPoint(x: 50.2, y: 36))
          path.addLine(to: CGPoint(x: 70.7, y: 36))
          path.addCurve(to: CGPoint(x: 75.9, y: 41.6), control1: CGPoint(x: 74, y: 36), control2: CGPoint(x: 75.9, y: 38))
          path.addCurve(to: CGPoint(x: 66.8, y: 56.9), control1: CGPoint(x: 75.9, y: 48.1), control2: CGPoint(x: 69.3, y: 54.4))
          path.addCurve(to: CGPoint(x: 66.8, y: 62.3), control1: CGPoint(x: 65.2, y: 58.6), control2: CGPoint(x: 65.2, y: 60.7))
          path.addCurve(to: CGPoint(x: 75.9, y: 77.7), control1: CGPoint(x: 69.3, y: 64.9), control2: CGPoint(x: 75.9, y: 71.3))
          path.addCurve(to: CGPoint(x: 70.7, y: 83.4), control1: CGPoint(x: 75.9, y: 81.4), control2: CGPoint(x: 73.9, y: 83.4))
          path.addLine(to: CGPoint(x: 50.2, y: 83.4))
          path.addCurve(to: CGPoint(x: 45, y: 77.7), control1: CGPoint(x: 47, y: 83.4), control2: CGPoint(x: 45, y: 81.4))
          path.addCurve(to: CGPoint(x: 54.1, y: 62.3), control1: CGPoint(x: 45, y: 71.3), control2: CGPoint(x: 51.6, y: 64.9))
          path.addCurve(to: CGPoint(x: 54.1, y: 56.9), control1: CGPoint(x: 55.7, y: 60.7), control2: CGPoint(x: 55.7, y: 58.6))
          path.addCurve(to: CGPoint(x: 45, y: 41.6), control1: CGPoint(x: 51.6, y: 54.4), control2: CGPoint(x: 45, y: 48.1))
          path.addCurve(to: CGPoint(x: 50.2, y: 36), control1: CGPoint(x: 45, y: 38), control2: CGPoint(x: 47, y: 36))
          path.closeSubpath()
        }
        canvas.fill(hourglass, with: .color(accent.opacity(0.2)))
        var sandContext = canvas
        sandContext.clip(to: hourglass)
        let sandPhase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4.8) / 2.4
        let sandLevel = sandPhase <= 1 ? sandPhase : 2 - sandPhase
        let sand = Path(CGRect(x: 45, y: CGFloat(40 + 34 * sandLevel), width: 31, height: 44))
        sandContext.fill(sand, with: .color(accent))
        canvas.stroke(hourglass, with: .color(accent), lineWidth: 3)
      }
      .frame(width: 120, height: 120)
      .background(Circle().fill(accent.opacity(0.06)))
      .rotationEffect(.degrees(angle))
      .accessibilityHidden(true)
    }
  }
}
