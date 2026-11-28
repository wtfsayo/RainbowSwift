import Foundation

struct Contact: Codable, Identifiable, Hashable {
  var address: String
  var nickname: String
  var colorIndex: Int
  var ens: String?
  var id: String { address.lowercased() }
}

@Observable final class ContactsStore {
  static let shared = ContactsStore()

  private(set) var contacts: [Contact]
  private let defaults: UserDefaults
  private let key = "contacts"

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    contacts = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([Contact].self, from: $0) } ?? []
  }

  func contact(for address: String) -> Contact? {
    contacts.first { $0.address.caseInsensitiveCompare(address) == .orderedSame }
  }

  func save(address: String, nickname: String, colorIndex: Int, ens: String?) {
    let contact = Contact(address: address.lowercased(), nickname: nickname, colorIndex: colorIndex, ens: ens)
    contacts.removeAll { $0.id == contact.id }
    contacts.append(contact)
    persist()
  }

  func remove(address: String) {
    contacts.removeAll { $0.address.caseInsensitiveCompare(address) == .orderedSame }
    persist()
  }

  private func persist() {
    if let data = try? JSONEncoder().encode(contacts) { defaults.set(data, forKey: key) }
  }
}
