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
  private(set) var persistenceError: Error?
  private let defaults: UserDefaults
  private let key = "contacts"

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    if let data = defaults.data(forKey: key) {
      do { contacts = try JSONDecoder().decode([Contact].self, from: data) }
      catch {
        contacts = []
        persistenceError = error
        Log.error("[contacts] Failed to decode contacts: \(error.localizedDescription)")
      }
    } else {
      contacts = []
    }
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
    do {
      defaults.set(try JSONEncoder().encode(contacts), forKey: key)
      persistenceError = nil
    } catch {
      persistenceError = error
      Log.error("[contacts] Failed to encode contacts: \(error.localizedDescription)")
    }
  }
}
