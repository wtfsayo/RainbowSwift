// Port of src/features/sports/ui/GameCard.tsx
// GameCard: surface radius 24, 2px border
//   header height 48, horizontal padding 12/16: competition badge + name | time
//   divider 2
//   participant row height 52, horizontal padding 12: logo 42x36 + name + score | odds 60x40
//   divider 2 + participant row; optional draw row height 39; bottom padding 6
import SwiftUI

struct SportsGameCard: View {
  let game: SportsGame
  @Environment(\.colorScheme) private var colorScheme
  let competition: SportsScope?
  var onOutcome: ((SportsOutcome) -> Void)? = nil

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
        Divider().overlay((colorScheme == .dark ? Color.white : Color.black).opacity(0.05)).padding(.leading, 2).frame(height: 2)
        HStack(spacing: 10) {
          SportsImage(url: participant.imageUrl, size: 36, name: participant.name).frame(width: 42)
          let name = sportsParticipantName(participant)
          VStack(alignment: .leading, spacing: 8) {
            if let prefix = name.prefix { RText(prefix, .caption13, weight: .bold, token: .labelTertiary, numberOfLines: 1) }
            RText(name.display, .body17, weight: .bold, numberOfLines: name.prefix == nil ? 2 : 1)
          }
          Spacer(minLength: 0)
          ForEach(Array(game.scoreColumns.enumerated()), id: \.offset) { _, score in
            if let value = index == 0 ? score.first : score.second {
              HStack(alignment: .top, spacing: 1) {
                RText(String(value.value), .sub15, weight: .bold)
                if let tieBreak = value.tieBreak { RText(String(tieBreak), .tiny10, weight: .bold) }
              }
            }
          }
          if let outcome = participant.moneylineOutcome, let onOutcome {
            Button { onOutcome(outcome) } label: { SportsOdds(price: outcome.priceUsd) }
              .buttonStyle(.pressAnimation(scaleTo: 0.96))
          } else {
            SportsOdds(price: participant.moneylineOutcome?.priceUsd)
          }
        }
        .padding(.horizontal, 12).frame(height: 52)
      }
      if game.moneyline?.kind == "MONEYLINE_KIND_THREE_WAY" {
        Divider().overlay((colorScheme == .dark ? Color.white : Color.black).opacity(0.05)).frame(height: 2)
        HStack(spacing: 4) {
          HStack(spacing: 6) {
            HStack(spacing: 4) {
              RText(odds(game.moneyline?.draw?.priceUsd), .caption13, weight: .bold, token: .labelTertiary)
              if let raw = game.moneyline?.draw?.priceUsd, let price = Double(raw), price > 0, price.isFinite {
                RText(String(format: "%.1fx", 1 / price), .mini11, weight: .bold, token: .labelQuaternary)
              }
            }
            .padding(.horizontal, 5).frame(minWidth: 19).frame(height: 19)
            .background(colorScheme == .dark ? Color.white.opacity(0.07) : Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            RText(L.t("sports.chance_of_draw"), .caption13, weight: .bold, token: .labelQuaternary)
          }
          RText("􀆊", RainbowType(size: 10, lineHeight: 14, tracking: 0, weight: .bold), token: .labelQuaternary)
            .frame(width: 10, height: 10)
        }.frame(maxWidth: .infinity).padding(.horizontal, 12).frame(height: 39)
      } else {
        Color.clear.frame(height: 6)
      }
    }
    .background(colorScheme == .dark ? Color.black : Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.03 : 1), lineWidth: 2))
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
            .background(colorScheme == .dark ? Color.white.opacity(0.07) : Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        if !(game.clock ?? "").isEmpty || !(game.period ?? "").isEmpty {
          RText("·", .sub15, weight: .bold, resolvedColor: { [self] mode, contextAccent in RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent).opacity(0.7) })
        }
        RText(L.t("sports.live").uppercased(), .caption13, weight: .heavy, token: .red)
      }
    } else {
      RText(timeLabel, .caption13, weight: .bold, token: .labelTertiary)
    }
  }

  private var timeLabel: String {
    if game.interruption == "GAME_INTERRUPTION_DELAYED" { return L.t("sports.delayed") }
    if game.interruption == "GAME_INTERRUPTION_SUSPENDED" { return L.t("sports.suspended") }
    switch game.status {
    case "GAME_STATUS_LIVE": return L.t("sports.live").uppercased()
    case "GAME_STATUS_ENDED": return L.t("sports.final")
    case "GAME_STATUS_CANCELLED": return L.t("sports.cancelled")
    case "GAME_STATUS_POSTPONED": return L.t("sports.postponed")
    default:
      guard let raw = game.startTime else { return "" }
      let date = ISO8601DateFormatter().date(from: raw) ?? ISO8601DateFormatter.fractionalSports.date(from: raw)
      guard let date else { return "" }
      let formatter = DateFormatter()
      formatter.locale = Locale(identifier: L.shared.language)
      formatter.setLocalizedDateFormatFromTemplate("jm")
      let time = formatter.string(from: date)
      guard !Calendar.current.isDateInToday(date) else { return time }
      formatter.setLocalizedDateFormatFromTemplate("MMMd")
      return formatter.string(from: date) + " · " + time
    }
  }
}

private extension ISO8601DateFormatter {
  static var fractionalSports: ISO8601DateFormatter {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }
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
      .background(colorScheme == .dark ? Color.white.opacity(0.07) : Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
  var body: some View {
    AsyncImage(url: url.flatMap(URL.init(string:))) { phase in
      if let image = phase.image {
        image.resizable().scaledToFit()
      } else if phase.error != nil || url == nil {
        RText(String(name.prefix(2)).uppercased(), .caption13, weight: .heavy, token: .labelSecondary)
          .frame(width: size, height: size).background(RColor.fill, in: RoundedRectangle(cornerRadius: size == 24 ? 3 : 8))
      } else {
        Color.clear
      }
    }
      .frame(width: size, height: size)
      .accessibilityHidden(true)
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
          .fill(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom))
      }
      .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(colorScheme == .dark ? Color.white.opacity(0.1) : Color.black.opacity(size == 44 ? 0.12 : 0.06), lineWidth: 2))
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
