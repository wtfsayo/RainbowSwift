import Foundation

@Observable
final class CoinListPreferences {
  static let shared = CoinListPreferences()

  enum Action { case none, unhide, unpin, standard }

  private(set) var pinned: Set<String> = []
  private(set) var hidden: Set<String> = []
  var selected: Set<String> = []
  var isEditing = false
  private var address = ""
  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    if let address = AccountStorage.selectedAccount(defaults: defaults)?.address { load(address: address) }
  }

  func load(address: String) {
    guard self.address != address.lowercased() else { return }
    self.address = address.lowercased()
    pinned = Set(Preference<[String]>.pinnedCoins(self.address).value(in: defaults))
    hidden = Set(Preference<[String]>.hiddenCoins(self.address).value(in: defaults))
    selected.removeAll()
    isEditing = false
  }

  func hidden(for address: String) -> Set<String> {
    let address = address.lowercased()
    if self.address == address { return hidden }
    return Set(Preference<[String]>.hiddenCoins(address).value(in: defaults))
  }

  func togglePin(_ id: String) {
    if pinned.contains(id) { pinned.remove(id) } else { pinned.insert(id) }
    Preference<[String]>.pinnedCoins(address).set(Array(pinned), in: defaults)
  }

  func toggleHidden(_ id: String) {
    if hidden.contains(id) { hidden.remove(id) } else { hidden.insert(id) }
    Preference<[String]>.hiddenCoins(address).set(Array(hidden), in: defaults)
  }

  var action: Action {
    guard !selected.isEmpty else { return .none }
    if selected.isSubset(of: hidden) { return .unhide }
    if selected.isSubset(of: pinned) { return .unpin }
    return .standard
  }

  func toggleSelection(_ id: String) {
    if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
  }

  func toggleEditing() {
    isEditing.toggle()
    selected.removeAll()
  }

  func applyPin() {
    if action == .unpin { pinned.subtract(selected) }
    else if action == .standard { pinned.formUnion(selected) }
    Preference<[String]>.pinnedCoins(address).set(Array(pinned), in: defaults)
    selected.removeAll()
  }

  func applyHidden() {
    guard action != .none && action != .unpin else { return }
    hidden.formSymmetricDifference(selected)
    Preference<[String]>.hiddenCoins(address).set(Array(hidden), in: defaults)
    selected.removeAll()
  }
}
