// Port of src/features/ens/components/registration/SelectableButton.tsx
// SelectableButton: height 30, radius 12, border 2, inset 8, text 16/22 heavy
// +-- AdditionalRecords: inset 19/24; wrapping gap 10
// +-- IntroMarquee: height 90/100, avatar 80, inset 12, label 12/14, gap 13
// +-- SelectENSSheet: title 18/21, top 6, gap 24; rows 40, gap 10, spacing 19
import SwiftUI

struct ENSRecordField: Identifiable {
  let key: String
  let label: String
  let placeholder: String
  let limit: Int
  var id: String { key }

  static let all: [ENSRecordField] = [
    .init(key: "name", label: "Name", placeholder: "Add a display name", limit: 50),
    .init(key: "description", label: "Bio", placeholder: "Add a bio to your profile", limit: 160),
    .init(key: "url", label: "Website", placeholder: "Add your website", limit: 100),
    .init(key: "com.twitter", label: "X (Twitter)", placeholder: "username", limit: 16),
    .init(key: "email", label: "Email", placeholder: "Add your email", limit: 50),
    .init(key: "com.instagram", label: "Instagram", placeholder: "username", limit: 30),
    .init(key: "com.discord", label: "Discord", placeholder: "username", limit: 50),
    .init(key: "com.github", label: "GitHub", placeholder: "username", limit: 20),
    .init(key: "BTC", label: "Bitcoin", placeholder: "Add a Bitcoin address", limit: 42),
    .init(key: "com.snapchat", label: "Snapchat", placeholder: "username", limit: 16),
    .init(key: "org.telegram", label: "Telegram", placeholder: "username", limit: 30),
    .init(key: "com.reddit", label: "Reddit", placeholder: "username", limit: 30),
    .init(key: "notice", label: "Notice", placeholder: "Add a notice", limit: 100),
    .init(key: "keywords", label: "Keywords", placeholder: "Add keywords", limit: 100),
    .init(key: "LTC", label: "Litecoin", placeholder: "Add a Litecoin address", limit: 64),
    .init(key: "DOGE", label: "Dogecoin", placeholder: "Add a Dogecoin address", limit: 34),
    .init(key: "contenthash", label: "Content", placeholder: "Add a content hash", limit: 256)
  ]

  func validationError(_ value: String) -> String? {
    guard !value.isEmpty else { return nil }
    switch key {
    case "BTC", "LTC", "DOGE":
      return (try? ENSRegistration.coinRecord(key: key, value: value)) == nil ? "Invalid \(key) address" : nil
    case "contenthash":
      return (try? ENSRegistration.contenthash(value)) == nil ? "Invalid content hash" : nil
    case "email":
      return value.range(of: #"^\S+@\S+\.\S+$"#, options: .regularExpression) == nil ? "Invalid email" : nil
    case "url":
      return value.range(of: #"[-a-zA-Z0-9@:%._+~#=]{1,256}\.[a-zA-Z0-9()]{1,6}\b([-a-zA-Z0-9()@:%_+.~#?&//=]*)"#, options: .regularExpression) == nil ? "Invalid URL" : nil
    case "com.twitter", "com.instagram", "com.discord", "com.github", "com.snapchat", "org.telegram", "com.reddit":
      let patterns = ["com.twitter": #"^\w*$"#, "com.instagram": #"^[\w.]*$"#, "com.discord": #"^\w+#[0-9]{4}$"#,
                      "com.github": #"^[\w.-]*$"#, "com.snapchat": #"^[\w.]*$"#, "org.telegram": #"^[\w#.]*$"#, "com.reddit": #"^[\w#.]*$"#]
      return value.range(of: patterns[key]!, options: .regularExpression) == nil ? "Invalid \(label) username" : nil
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
    .background(RColor.surfacePrimary)
    .accessibilityIdentifier("ens-additional-records-sheet")
  }
}

private struct ENSSelectableChip: View {
  let label: String
  let selected: Bool
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      RText(label, .deprecated16, weight: .heavy, color: selected ? Color(hex: 0x735CFF) : RColor.secondary60)
        .padding(.horizontal, 8).frame(height: 30)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Color(hex: 0x735CFF) : RColor.separatorSecondary, lineWidth: 2))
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
  @State private var accounts: [ENSMarqueeAccount] = ENSMarqueeAccount.initial
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
            AsyncImage(url: URL(string: account.avatar)) { image in image.resizable().scaledToFill() } placeholder: { RColor.fill }
              .frame(width: 80, height: 80).clipShape(Circle())
            RText(account.name, RainbowType(size: 12, lineHeight: 14, tracking: 0.6, weight: .semibold), color: RColor.secondary60, numberOfLines: 1)
          }.padding(.horizontal, 12)
        }.buttonStyle(.pressAnimation(scaleTo: 0.8))
      }
    }
    .fixedSize()
  }

  var body: some View {
    TimelineView(.animation(paused: reduceMotion || pausedAt != nil)) { timeline in
      let now = pausedAt ?? timeline.date
      let elapsed = reduceMotion ? 0 : now.timeIntervalSince(epoch)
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
    .task { if let fetched = try? await ENSMarqueeAccount.fetch(), !fetched.isEmpty { accounts = fetched } }
    .accessibilityIdentifier("ens-names-marquee")
  }
}

private struct ENSMarqueeAccount: Decodable, Identifiable {
  let name: String
  let avatar: String
  var id: String { name }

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
    let (data, _) = try await URLSession.shared.data(for: request)
    return try JSONDecoder().decode(Envelope.self, from: data).data?.ensMarquee?.accounts ?? []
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
      RText("My ENS Names", RainbowType(size: 18, lineHeight: 21, tracking: 0.6, weight: .heavy), color: RColor.Legacy.sky)
        .padding(.top, 6)
      ScrollView {
        LazyVStack(spacing: 19) {
          ForEach(sorted, id: \.self) { name in
            Button {
              onSelect(name)
              dismiss()
            } label: {
              HStack(spacing: 10) {
                AsyncImage(url: URL(string: "https://metadata.ens.domains/mainnet/avatar/\(name)?v=1.0")) { image in
                  image.resizable().scaledToFill()
                } placeholder: { RColor.separatorSecondary }
                .frame(width: 40, height: 40).clipShape(Circle())
                RText(name, .deprecated16, weight: .bold, color: RColor.Legacy.sky, numberOfLines: 1)
                Spacer()
              }
            }.buttonStyle(.pressAnimation(scaleTo: 0.95))
          }
        }.padding(.horizontal, 19).padding(.bottom, 50)
      }
    }.background(RColor.surfacePrimary)
  }
}
