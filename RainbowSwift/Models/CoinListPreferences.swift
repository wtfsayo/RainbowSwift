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
    if let data = defaults.data(forKey: "wallets"),
       let wallets = try? JSONDecoder().decode([Account].self, from: data) {
      let selected = defaults.string(forKey: "selectedAccountID").flatMap(UUID.init(uuidString:))
      if let address = (wallets.first { $0.id == selected } ?? wallets.first)?.address { load(address: address) }
    }
  }

  func load(address: String) {
    guard self.address != address.lowercased() else { return }
    self.address = address.lowercased()
    pinned = Set(defaults.stringArray(forKey: "pinned-coins-obj-" + self.address) ?? [])
    hidden = Set(defaults.stringArray(forKey: "hidden-coins-" + self.address) ?? [])
    selected.removeAll()
    isEditing = false
  }

  func hidden(for address: String) -> Set<String> {
    let address = address.lowercased()
    if self.address == address { return hidden }
    return Set(defaults.stringArray(forKey: "hidden-coins-" + address) ?? [])
  }

  func togglePin(_ id: String) {
    if pinned.contains(id) { pinned.remove(id) } else { pinned.insert(id) }
    defaults.set(Array(pinned), forKey: "pinned-coins-obj-" + address)
  }

  func toggleHidden(_ id: String) {
    if hidden.contains(id) { hidden.remove(id) } else { hidden.insert(id) }
    defaults.set(Array(hidden), forKey: "hidden-coins-" + address)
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
    defaults.set(Array(pinned), forKey: "pinned-coins-obj-" + address)
    selected.removeAll()
  }

  func applyHidden() {
    guard action != .none && action != .unpin else { return }
    hidden.formSymmetricDifference(selected)
    defaults.set(Array(hidden), forKey: "hidden-coins-" + address)
    selected.removeAll()
  }
}
