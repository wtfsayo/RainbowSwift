// Port of src/features/sports/ui/GameCard.tsx
// GameCard: surface radius 24, 2px border
//   header height 48, horizontal padding 12/16: competition badge + name | time
//   divider 2
//   participant row height 52, horizontal padding 12: logo 42x36 + name + score | odds 60x40
//   divider 2 + participant row; optional draw row height 39; bottom padding 6
import SwiftUI

struct SportsGameCard: View {
  let game: SportsGame
  let competition: SportsScope?

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        SportsImage(url: competition?.imageUrl, size: 28)
        RText(competition?.name ?? "", .caption13, weight: .bold, color: RColor.labelSecondary, numberOfLines: 1)
        Spacer(minLength: 4)
        RText(timeLabel, .mini11, weight: .bold, color: game.status == "GAME_STATUS_LIVE" ? .red50 : RColor.labelSecondary)
      }
      .padding(.leading, 12).padding(.trailing, 16).frame(height: 48)
      ForEach(Array(game.participants.prefix(2).enumerated()), id: \.offset) { index, participant in
        Divider().overlay(Color.white.opacity(0.05)).padding(.leading, 2).frame(height: 2)
        HStack(spacing: 10) {
          SportsImage(url: participant.imageUrl, size: 36).frame(width: 42)
          RText(participant.shortName?.isEmpty == false ? participant.shortName! : participant.name, .sub15, weight: .bold, numberOfLines: 1)
          Spacer(minLength: 0)
          ForEach(Array(game.scoreColumns.enumerated()), id: \.offset) { _, score in
            if let value = index == 0 ? score.first : score.second {
              RText(String(value.value), .sub15, weight: .bold)
            }
          }
          SportsOdds(price: participant.moneylineOutcome?.priceUsd)
        }
        .padding(.horizontal, 12).frame(height: 52)
      }
      if game.moneyline?.kind == "MONEYLINE_KIND_THREE_WAY" {
        Divider().overlay(Color.white.opacity(0.05)).frame(height: 2)
        HStack(spacing: 6) {
          RText(odds(game.moneyline?.draw?.priceUsd), .mini11, weight: .bold, color: RColor.labelSecondary)
          RText("Chance of draw", .caption13, weight: .bold, color: RColor.labelSecondary)
        }.frame(height: 39)
      } else {
        Color.clear.frame(height: 6)
      }
    }
    .background(Color.black)
    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.03), lineWidth: 2))
  }

  private var timeLabel: String {
    if game.interruption == "GAME_INTERRUPTION_DELAYED" { return "Delayed" }
    if game.interruption == "GAME_INTERRUPTION_SUSPENDED" { return "Suspended" }
    switch game.status {
    case "GAME_STATUS_LIVE": return ["LIVE", game.period, game.clock].compactMap { $0 }.joined(separator: " · ")
    case "GAME_STATUS_ENDED": return "Final"
    case "GAME_STATUS_CANCELLED": return "Cancelled"
    case "GAME_STATUS_POSTPONED": return "Postponed"
    default:
      guard let raw = game.startTime else { return "" }
      let date = ISO8601DateFormatter().date(from: raw) ?? ISO8601DateFormatter.fractionalSports.date(from: raw)
      guard let date else { return "" }
      return Calendar.current.isDateInToday(date) ? date.formatted(date: .omitted, time: .shortened) : date.formatted(.dateTime.month(.abbreviated).day()) + " · " + date.formatted(date: .omitted, time: .shortened)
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
  var body: some View {
    if let price, let value = Double(price), value.isFinite, value >= 0, value <= 1 {
      VStack(spacing: 2) {
        RText(odds(price), .caption13, weight: .bold, color: RColor.label)
        if value > 0 {
          RText(String(format: "%.1fx", 1 / value), .mini11, weight: .bold, color: RColor.labelSecondary)
        }
      }
      .frame(width: 60, height: 40)
      .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    } else {
      RText("—", .body17, weight: .heavy, color: RColor.labelSecondary).frame(width: 60, height: 40)
    }
  }
}

struct SportsImage: View {
  let url: String?
  let size: CGFloat
  var body: some View {
    AsyncImage(url: url.flatMap(URL.init(string:))) { image in
      image.resizable().scaledToFit()
    } placeholder: { Color.clear }
      .frame(width: size, height: size)
      .accessibilityHidden(true)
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
