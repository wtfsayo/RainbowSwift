// Port of src/features/sports/ui/SportsScreen.tsx
// SportsGamesList: dark #0B0B0B, safe-area top; header height 44 padding 20
//   scroll list: section heading 22pt, game cards width - 24, 2 collapsed per section
//   floating category bar: left/right 20, Live + prominent categories + More
//   scroll bottom inset + 80; pull to refresh
import SwiftUI

struct SportsScreen: View {
  @Environment(AppModel.self) private var app
  @State private var store = SportsStore()
  @State private var expanded: Set<String> = []
  @State private var category = "live"
  @State private var path: [String] = []
  @State private var selectedGame: SportsGame?

  private var currentScope: SportsScope? { store.catalog?.scope(store.destination) }
  private var directory: [SportsScope] {
    if store.destination == "all" { return store.catalog?.sports ?? [] }
    if currentScope?.browseTarget == "SPORT_BROWSE_TARGET_COMPETITIONS" { return currentScope?.competitions ?? [] }
    return []
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 12) {
          if !directory.isEmpty {
            ForEach(directory) { scope in
              Button { open(scope.id) } label: {
                HStack(spacing: 12) {
                  SportsImage(url: scope.imageUrl, size: 36)
                  RText(scope.name, .body17, weight: .bold)
                  Spacer()
                  Image(systemName: "chevron.right").foregroundStyle(RColor.labelSecondary)
                }.padding(.horizontal, 20).frame(height: 56).contentShape(Rectangle())
              }.buttonStyle(.pressAnimation(scaleTo: 0.98))
            }
          }
          ForEach(sections, id: \.name) { section in
            VStack(alignment: .leading, spacing: 12) {
              HStack(spacing: 8) {
                RText(section.name, .heading22, weight: .heavy)
                RText(String(section.games.count), .mini11, weight: .bold, color: RColor.labelSecondary)
              }.padding(.horizontal, 20).padding(.top, 16)
              if store.destination == "live" {
                GeometryReader { geometry in
                  ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                      ForEach(section.games) { game in
                        gameButton(game)
                          .frame(width: geometry.size.width - (section.games.count == 1 ? 24 : 30))
                      }
                    }.padding(.horizontal, 12).scrollTargetLayout()
                  }.scrollTargetBehavior(.viewAligned)
                }.frame(height: section.games.contains(where: { $0.moneyline?.kind == "MONEYLINE_KIND_THREE_WAY" }) ? 195 : 166)
              } else {
                ForEach(Array(expanded.contains(section.name) ? section.games : Array(section.games.prefix(2)))) { game in
                  gameButton(game).padding(.horizontal, 12)
                }
              }
              if store.destination != "live" && section.games.count > 2 {
                Button(expanded.contains(section.name) ? "Show less" : "Show \(section.games.count - 2) more") {
                  if expanded.contains(section.name) { expanded.remove(section.name) } else { expanded.insert(section.name) }
                }
                .font(.custom(RainbowWeight.bold.rawValue, size: 15))
                .foregroundStyle(RColor.labelSecondary)
                .frame(maxWidth: .infinity).frame(height: 44)
                .buttonStyle(.pressAnimation(scaleTo: 0.98))
              }
            }
          }
          if store.isLoading {
            ForEach(0..<3, id: \.self) { _ in SportsGameSkeleton().padding(.horizontal, 12) }
          } else if let error = store.error {
            VStack(spacing: 12) {
              RText(error, .sub15, color: RColor.labelSecondary, align: .center)
              Button("Retry") { Task { await store.load(store.destination) } }
            }.frame(maxWidth: .infinity).padding(24)
          } else if sections.isEmpty && directory.isEmpty {
            RText("No games found", .sub15, color: RColor.labelSecondary)
              .frame(maxWidth: .infinity).padding(.top, 36)
          }
        }.padding(.bottom, 100)
      }
      .refreshable { await store.load(store.destination) }
      .overlay(alignment: .bottom) { categories.padding(.bottom, 20) }
    }
    .background(Color(hex: 0x0B0B0B).ignoresSafeArea())
    .sheet(item: $selectedGame) { game in
      PolymarketEventScreen(eventId: game.id, game: game, competition: game.competitionIds.first.flatMap { store.catalog?.scope($0) })
    }
    .task {
      await store.load("live")
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(60))
        guard !Task.isCancelled else { break }
        await store.load(store.destination)
      }
    }
  }

  private var header: some View {
    HStack(spacing: 14) {
      if !path.isEmpty {
        Button { let previous = path.removeLast(); navigate(previous) } label: {
          Image(systemName: "chevron.left").font(.system(size: 16, weight: .heavy)).frame(width: 30, height: 44)
        }.buttonStyle(.pressAnimation(scaleTo: 0.8))
      }
      if let scope = currentScope { SportsImage(url: scope.imageUrl, size: 44) }
      else if store.destination == "live" { Circle().fill(Color.red50).frame(width: 10, height: 10) }
      VStack(alignment: .leading, spacing: 10) {
        if let parent = store.catalog?.parent(store.destination) {
          RText(parent.name, .sub15, weight: .semibold, color: RColor.labelSecondary, numberOfLines: 1)
        }
        RText(currentScope?.name ?? (store.destination == "live" ? "Live" : "All Sports"), currentScope == nil ? .heading30 : .title20, weight: .heavy, numberOfLines: 1)
      }
      Spacer()
      if let account = app.account {
        Text(account.emoji).font(.system(size: 20)).frame(width: 36, height: 36)
          .background(account.accentColor, in: Circle()).accessibilityLabel(account.displayName)
      }
    }.padding(.horizontal, 20).frame(height: 44)
  }

  private var categories: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 4) {
        categoryButton("Live", id: "live")
        ForEach(store.catalog?.prominentScopeIds ?? [], id: \.self) { id in
          if let scope = store.catalog?.scope(id) { categoryButton(scope.name, id: id) }
        }
        categoryButton("More", id: "all")
      }.padding(5)
    }
    .background(.ultraThinMaterial, in: Capsule())
    .padding(.horizontal, 20)
  }

  private func categoryButton(_ title: String, id: String) -> some View {
    Button {
      category = id
      path = []
      navigate(id)
    } label: {
      RText(title, .caption13, weight: .bold, color: category == id ? RColor.label : RColor.labelSecondary)
        .padding(.horizontal, 14).frame(height: 38)
        .background(category == id ? Color.white.opacity(0.12) : Color.clear, in: Capsule())
    }.buttonStyle(.pressAnimation(scaleTo: 0.98))
  }

  private func gameButton(_ game: SportsGame) -> some View {
    Button { selectedGame = game } label: {
      SportsGameCard(game: game, competition: game.competitionIds.first.flatMap { store.catalog?.scope($0) })
    }.buttonStyle(.pressAnimation(scaleTo: 0.98))
  }

  private func open(_ id: String) {
    path.append(store.destination)
    navigate(id)
  }

  private func navigate(_ id: String) {
    expanded = []
    Task { await store.load(id) }
  }

  private var sections: [(name: String, games: [SportsGame])] {
    if store.destination == "live" {
      let catalog = store.catalog
      let grouped = Dictionary(grouping: store.games.filter { $0.status == "GAME_STATUS_LIVE" }) { game in
        catalog?.liveGroupIds.first(where: { id in game.competitionIds.contains(id) || game.competitionIds.contains(where: { catalog?.parent($0)?.id == id }) }) ?? game.competitionIds.first ?? ""
      }
      let order = (catalog?.liveGroupIds ?? []) + (catalog?.scopes.map(\.id) ?? [])
      var seen = Set<String>()
      return order.filter { seen.insert($0).inserted }.compactMap { id in
        guard let games = grouped[id], !games.isEmpty else { return nil }
        return (catalog?.scope(id)?.name ?? id, Array(games.prefix(30)))
      }
    }
    let calendar = Calendar.current
    let today = calendar.startOfDay(for: Date())
    let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
    let end = calendar.date(byAdding: .day, value: 7, to: today)!
    let live = store.games.filter { $0.status == "GAME_STATUS_LIVE" }
    let scheduled = store.games.filter { $0.status == "GAME_STATUS_SCHEDULED" }
    func date(_ game: SportsGame) -> Date? {
      guard let raw = game.startTime else { return nil }
      let formatter = ISO8601DateFormatter()
      if let date = formatter.date(from: raw) { return date }
      formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      return formatter.date(from: raw)
    }
    let todayGames = scheduled.filter { guard let value = date($0) else { return false }; return value >= today && value < tomorrow }
    let upcoming = scheduled.filter { guard let value = date($0) else { return false }; return value >= tomorrow && value < end }
    return [("Live", live), ("Today", todayGames), ("Upcoming", upcoming)].filter { !$0.1.isEmpty }.map { ($0.0, Array($0.1.prefix(30))) }
  }
}
