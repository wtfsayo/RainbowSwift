// Port of src/features/sports/ui/GameCard.tsx
import SwiftUI

func sportsGameStatusLabel(_ game: SportsGame, uppercaseLive: Bool = false) -> String? {
  if game.interruption == "GAME_INTERRUPTION_DELAYED" { return L.t("sports.delayed") }
  if game.interruption == "GAME_INTERRUPTION_SUSPENDED" { return L.t("sports.suspended") }
  switch game.status {
  case "GAME_STATUS_LIVE":
    let label = L.t("sports.live")
    return uppercaseLive ? label.uppercased() : label
  case "GAME_STATUS_ENDED": return L.t("sports.final")
  case "GAME_STATUS_CANCELLED": return L.t("sports.cancelled")
  case "GAME_STATUS_POSTPONED": return L.t("sports.postponed")
  default: return nil
  }
}

struct SportsGameCard: View {
  let game: SportsGame
  @Environment(\.scenePhase) private var scenePhase
  @State private var livePrices: [String: String] = [:]
  @Environment(\.colorScheme) private var colorScheme
  let competition: SportsScope?
  var competitionId: String? = nil
  var sportId: String? = nil
  var onOutcome: ((SportsOutcome, String) -> Void)? = nil

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        if let competition { SportsBadge(scope: competition, size: 28) }
        if let competition { RText(competition.name, .body17, weight: .heavy, numberOfLines: 1) }
        Spacer(minLength: 4)
        gameTime
      }
      .padding(.leading, 12).padding(.trailing, 16).frame(height: 48)
      ForEach(Array(game.participants.prefix(2).enumerated()), id: \.offset) { index, participant in
        Divider().overlay(colorScheme == .dark ? RColor.Polymarket.white05 : RColor.Polymarket.black05).padding(.leading, 2).frame(height: 2)
        participantRow(participant, index: index)
      }
      if game.moneyline?.kind == "MONEYLINE_KIND_THREE_WAY" {
        drawRow
      } else {
        Color.clear.frame(height: 6)
      }
    }
    .background {
      RoundedRectangle(cornerRadius: 24, style: .continuous)
        .fill(colorScheme == .dark
              ? Color.black.shadow(.inner(color: RColor.Polymarket.white15, radius: 30, y: 8))
              : Color.white.shadow(.inner(color: .clear, radius: 0)))
    }
    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(colorScheme == .dark ? RColor.Polymarket.white03 : Color.white, lineWidth: 2))
    .shadow(color: RColor.Polymarket.black06, radius: 12, y: colorScheme == .dark ? 4 : 2)
    .shadow(color: colorScheme == .dark ? RColor.Polymarket.black00 : RColor.Polymarket.black02, radius: 3, y: 2)
    .task(id: priceSubscriptionID) {
      guard scenePhase == .active else { return }
      let ids = tokenIDs
      guard !ids.isEmpty, let url = URL(string: "https://clob.polymarket.com/midpoints") else { return }
      while !Task.isCancelled {
        do {
          var request = URLRequest(url: url)
          request.httpMethod = "POST"
          request.setValue("application/json", forHTTPHeaderField: "Content-Type")
          request.httpBody = try JSONSerialization.data(withJSONObject: ids.map { ["token_id": $0] })
          let (data, response) = try await URLSession.shared.data(for: request)
          guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else { throw URLError(.badServerResponse) }
          let prices = try JSONDecoder().decode([String: String].self, from: data)
          guard !Task.isCancelled else { return }
          livePrices.merge(prices) { _, new in new }
        } catch {
          if Task.isCancelled { return }
          Log.warn("[sports] Failed to fetch live odds: \(error.localizedDescription)")
        }
        // RN liveTokensStore.ts:21-27 uses a five-second default refresh window.
        do { try await Task.sleep(for: .seconds(5)) } catch { return }
      }
    }
  }

  private func participantRow(_ participant: SportsParticipant, index: Int) -> some View {
    HStack(spacing: 10) {
      SportsImage(url: participant.imageUrl, size: sportId == "tennis" ? 24 : sportId == "esports" ? 32 : 36, name: participant.name,
                  width: sportId == "tennis" ? 24 : sportId == "esports" ? 28 : 42)
        .frame(width: sportId == "tennis" || sportId == "esports" ? 32 : 42, height: 28)
      let name = sportsParticipantName(participant)
      VStack(alignment: .leading, spacing: 8) {
        if let prefix = name.prefix { RText(prefix, .caption13, weight: .bold, token: .labelTertiary, numberOfLines: 1) }
        RText(name.display, .body17, weight: .bold, numberOfLines: name.prefix == nil ? 2 : 1)
      }
      Spacer(minLength: 0)
      if !game.scoreColumns.isEmpty {
        SportsGameScore(score: game.scoreColumns, participantIndex: index)
      }
      if let outcome = participant.moneylineOutcome, let onOutcome {
        // GameCard.tsx:129-134 and BetButton.tsx:35,62 pass the resolved badge color.
        Button { onOutcome(outcome, badgeColor(for: participant)) } label: { SportsOdds(price: price(for: outcome)) }
          .buttonStyle(.pressAnimation(scaleTo: 0.96))
      } else {
        SportsOdds(price: participant.moneylineOutcome.flatMap { price(for: $0) })
      }
    }
    .padding(.horizontal, 12).frame(height: 52)
  }

  // sportsIcons.ts:32-55 supplies competition artwork colors before the API scope color.
  private static let iconColors = [
      "atp": "#3A38D7", "baseball": "#59A3F9", "basketball": "#FF6A37", "codmw": "#434343",
      "cs2": "#D8A73A", "dota2": "#F44336", "esports": "#F64437", "football": "#BB523A",
      "hockey": "#9ADDFA", "lol": "#0BC8E3", "mlb": "#004685", "mlbb": "#FF4E00",
      "mls": "#E2231A", "mma": "#FD595C", "nba": "#0B5CBD", "nfl": "#004590",
      "nhl": "#9BA2A6", "soccer": "#1CB967", "tennis": "#D6FE51", "ufc": "#D20A0A",
      "val": "#FF4655", "wnba": "#FF4713", "wta": "#7814FF",
  ]

  private func badgeColor(for participant: SportsParticipant) -> String {
    if let color = participant.color ?? competitionId.flatMap({ Self.iconColors[$0] }) ?? competition?.color { return color }
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    UIColor(RColor.grey60).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    return String(format: "#%02x%02x%02x%02x", Int((red * 255).rounded()), Int((green * 255).rounded()),
                  Int((blue * 255).rounded()), Int((alpha * 255).rounded()))
  }

  private var drawRow: some View {
    VStack(spacing: 0) {
      Divider().overlay(colorScheme == .dark ? RColor.Polymarket.white05 : RColor.Polymarket.black05).frame(height: 2)
      HStack(spacing: 4) {
        HStack(spacing: 6) {
          HStack(spacing: 4) {
            RText(odds(game.moneyline?.draw.flatMap { price(for: $0) }), .caption13, weight: .bold, token: .labelTertiary)
            if let raw = game.moneyline?.draw.flatMap({ price(for: $0) }), let price = Double(raw), price > 0, price.isFinite {
              RText(String(format: "%.1fx", 1 / price), .mini11, weight: .bold, token: .labelQuaternary)
            }
          }
          .padding(.horizontal, 5).frame(minWidth: 19).frame(height: 19)
          .background(colorScheme == .dark ? RColor.Polymarket.white07 : Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
          RText(L.t("sports.chance_of_draw"), .caption13, weight: .bold, token: .labelQuaternary)
        }
        RText("􀆊", RainbowType(size: 10, lineHeight: 14, tracking: 0, weight: .bold), token: .labelQuaternary)
          .frame(width: 10, height: 10)
      }.frame(maxWidth: .infinity).padding(.horizontal, 12).frame(height: 39)
    }
  }

  private var tokenIDs: [String] {
    Array(Set(game.participants.prefix(2).compactMap { $0.moneylineOutcome?.tokenId } + [game.moneyline?.draw?.tokenId].compactMap { $0 })).sorted()
  }

  private var priceSubscriptionID: String { "\(scenePhase)-" + tokenIDs.joined(separator: ",") }

  private func price(for outcome: SportsOutcome) -> String? {
    outcome.tokenId.flatMap { livePrices[$0] } ?? outcome.priceUsd
  }

  @ViewBuilder private var gameTime: some View {
    if game.status == "GAME_STATUS_LIVE",
       game.interruption != "GAME_INTERRUPTION_DELAYED",
       game.interruption != "GAME_INTERRUPTION_SUSPENDED" {
      HStack(spacing: 6) {
        if let clock = game.clock, !clock.isEmpty {
          RText(clock, .caption13, weight: .bold, token: .labelTertiary)
        }
        if let period = game.period, !period.isEmpty {
          RText(period, .caption13, weight: .bold, token: .labelTertiary)
            .padding(.horizontal, 5).frame(minWidth: 19).frame(height: 19)
            .background(colorScheme == .dark ? RColor.Polymarket.white07 : Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        if !(game.clock ?? "").isEmpty || !(game.period ?? "").isEmpty {
          RText("·", .sub15, weight: .bold, resolvedColor: { [self] mode, contextAccent in RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent).opacity(0.7) })
        }
        if let label = sportsGameStatusLabel(game, uppercaseLive: true) {
          RText(label, .caption13, weight: .heavy, token: .red)
        }
      }
    } else {
      RText(timeLabel, .caption13, weight: .bold, token: .labelTertiary)
    }
  }

  private static let gameTimeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: L.shared.language)
    formatter.setLocalizedDateFormatFromTemplate("jm")
    return formatter
  }()
  private static let gameDayFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: L.shared.language)
    formatter.setLocalizedDateFormatFromTemplate("MMMd")
    return formatter
  }()

  private var timeLabel: String {
    if let label = sportsGameStatusLabel(game, uppercaseLive: true) { return label }
    guard let raw = game.startTime else { return "" }
    let date = ISO8601DateFormatter.sports.date(from: raw) ?? ISO8601DateFormatter.fractionalSports.date(from: raw)
    guard let date else { return "" }
    let locale = Locale(identifier: L.shared.language)
    if Self.gameTimeFormatter.locale != locale {
      Self.gameTimeFormatter.locale = locale
      Self.gameTimeFormatter.setLocalizedDateFormatFromTemplate("jm")
      Self.gameDayFormatter.locale = locale
      Self.gameDayFormatter.setLocalizedDateFormatFromTemplate("MMMd")
    }
    let time = Self.gameTimeFormatter.string(from: date)
    guard !Calendar.current.isDateInToday(date) else { return time }
    return Self.gameDayFormatter.string(from: date) + " · " + time
  }
}

struct SportsGameScore: View {
  let score: [SportsScore]
  let participantIndex: Int

  var body: some View {
    HStack(spacing: 12) {
      ForEach(Array(score.enumerated()), id: \.offset) { _, column in
        scoreColumn(column)
      }
    }
  }

  private func scoreColumn(_ column: SportsScore) -> some View {
    let value = participantIndex == 0 ? column.first : column.second
    let otherWinner = participantIndex == 0 ? "SCORE_COLUMN_WINNER_SECOND" : "SCORE_COLUMN_WINNER_FIRST"
    let token: RForeground = column.winner == otherWinner ? .labelQuaternary : .label
    let wide = column.kind == "SCORE_COLUMN_KIND_ROUNDS" || column.kind == "SCORE_COLUMN_KIND_SERIES"
    let hasTieBreak = column.first?.tieBreak != nil || column.second?.tieBreak != nil
    let hasTwoDigitTieBreak = (column.first?.tieBreak ?? 0) >= 10 || (column.second?.tieBreak ?? 0) >= 10

    return RText(value.map { String($0.value) } ?? "", .body17, weight: .heavy, token: token, numberOfLines: 1, align: .center)
      .monospacedDigit()
      .padding(.trailing, hasTieBreak ? (hasTwoDigitTieBreak ? 20 : 12) : 0)
      .frame(minWidth: hasTieBreak ? 22 : (wide ? 24 : 10))
      .overlay(alignment: .topTrailing) {
        if let tieBreak = value?.tieBreak {
          RText(String(tieBreak), .mini11, weight: .heavy, token: token, numberOfLines: 1)
            .monospacedDigit()
            .frame(width: hasTwoDigitTieBreak ? 16 : nil, alignment: .leading)
            .offset(y: -5)
        }
      }
  }
}

private extension ISO8601DateFormatter {
  static let sports = ISO8601DateFormatter()
  static let fractionalSports: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }()
}

private func odds(_ value: String?) -> String {
  guard let value, let number = Double(value), number.isFinite, number >= 0, number <= 1 else { return "–" }
  return "\(Int((number * 100).rounded()))%"
}

private struct SportsOdds: View {
  let price: String?
  @Environment(\.colorScheme) private var colorScheme
  var body: some View {
    if let price, let value = Double(price), value.isFinite, value >= 0, value <= 1 {
      VStack(spacing: 2) {
        RText(odds(price), .caption13, weight: .bold, token: .label)
        if value > 0 {
          RText(String(format: "%.1fx", 1 / value), .mini11, weight: .bold, token: .labelSecondary)
        }
      }
      .frame(width: 60, height: 40)
      .background(colorScheme == .dark ? RColor.Polymarket.white07 : Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    } else {
      RText("—", .body17, weight: .heavy, token: .labelSecondary).frame(width: 60, height: 40)
    }
  }
}

func sportsParticipantName(_ participant: SportsParticipant) -> (display: String, prefix: String?) {
  guard let short = participant.shortName, !short.isEmpty, participant.name.hasSuffix(" " + short) else {
    return (participant.name, nil)
  }
  let prefix = String(participant.name.dropLast(short.count)).trimmingCharacters(in: .whitespacesAndNewlines)
  return (short, prefix.isEmpty ? nil : prefix)
}

struct SportsImage: View {
  let url: String?
  let size: CGFloat
  var name: String = ""
  var width: CGFloat? = nil
  var body: some View {
    AsyncImage(url: url.flatMap(URL.init(string:))) { phase in
      if let image = phase.image {
        image.resizable().scaledToFit()
      } else if phase.error != nil || url == nil {
        RText(String(name.prefix(2)).uppercased(), .caption13, weight: .heavy, token: .labelSecondary)
          .frame(width: min(width ?? size, size), height: min(width ?? size, size))
          .background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 8))
      } else {
        Color.clear
      }
    }
      .frame(width: width ?? size, height: size)
  }
}

struct SportsBadge: View {
  @Environment(\.colorScheme) private var colorScheme
  let scope: SportsScope
  let size: CGFloat

  private var tint: Color? {
    guard let raw = scope.color, let value = UInt32(raw.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) else { return nil }
    return Color(hex: value)
  }

  var body: some View {
    let radius: CGFloat = size == 28 ? 10 : size == 40 ? 12 : 14
    SportsImage(url: scope.imageUrl, size: size * 20 / 28, name: scope.name)
      .frame(width: size, height: size)
      .background(tint.map { $0.opacity(0.7) } ?? RColor.fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
          .fill(LinearGradient(colors: [RColor.Polymarket.white18, .clear], startPoint: .top, endPoint: .bottom))
      }
      .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(colorScheme == .dark ? RColor.Polymarket.white10 : (size == 44 ? RColor.Polymarket.black12 : RColor.Polymarket.black06), lineWidth: 2))
  }
}

struct SportsGameSkeleton: View {
  var body: some View {
    Skeleton {
      VStack(spacing: 2) {
        HStack(spacing: 10) {
          RoundedRectangle(cornerRadius: 10).frame(width: 28, height: 28)
          FakeText(width: 48, height: 12)
          Spacer()
          FakeText(width: 64, height: 9)
        }.padding(.horizontal, 12).frame(height: 48)
        ForEach(0..<2, id: \.self) { _ in
          HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8).frame(width: 36, height: 36).padding(.horizontal, 3)
            VStack(alignment: .leading, spacing: 8) {
              FakeText(width: 70, height: 9)
              FakeText(width: 90, height: 12)
            }
            Spacer()
            RoundedRectangle(cornerRadius: 14).frame(width: 60, height: 40)
          }.padding(.horizontal, 12).frame(height: 52)
        }
      }
    }.frame(height: 158)
  }
}
