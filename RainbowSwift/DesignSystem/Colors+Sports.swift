import SwiftUI

extension RColor {
  // Port of src/features/sports/ui/sportsIcons.ts:27-55.
  enum Sports {
    // RN GameCard.tsx:172 uses grey100 in dark mode and white100 in light mode.
    static let cardDark = Color.black
    static let cardLight = Color.white
    static let icons: [String: (color: String, darken: Double)] = [
      "atp": ("#3A38D7", 0.4), "baseball": ("#59A3F9", 0.3),
      "basketball": ("#FF6A37", 0.3), "codmw": ("#434343", 0.4),
      "cs2": ("#D8A73A", 0.4), "dota2": ("#F44336", 0.4),
      "esports": ("#F64437", 0.3), "football": ("#BB523A", 0.3),
      "hockey": ("#9ADDFA", 0.3), "lol": ("#0BC8E3", 0.4),
      "mlb": ("#004685", 0.3), "mlbb": ("#FF4E00", 0.4),
      "mls": ("#E2231A", 0.3), "mma": ("#FD595C", 0.3),
      "nba": ("#0B5CBD", 0.3), "nfl": ("#004590", 0.4),
      "nhl": ("#9BA2A6", 0.4), "soccer": ("#1CB967", 0.3),
      "tennis": ("#D6FE51", 0.3), "ufc": ("#D20A0A", 0.2),
      "val": ("#FF4655", 0.4), "wnba": ("#FF4713", 0.3),
      "wta": ("#7814FF", 0.4),
    ]
  }
}
