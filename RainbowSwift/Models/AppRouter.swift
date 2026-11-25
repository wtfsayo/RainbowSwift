import Observation

/// App-level modal routes (RN `Routes.*` that any screen can navigate to). MainTabView presents them.
@Observable
final class AppRouter {
  enum Sheet: String, Identifiable {
    case send, receive, changeWallet, settings, swap
    var id: String { rawValue }

    /// Container ids the UI tests query.
    var accessibilityIdentifier: String {
      switch self {
      case .send: "send-sheet"
      case .receive: "receive-modal"
      case .changeWallet: "change-wallet-sheet"
      case .settings: "settings-sheet"
      case .swap: "swap-screen"
      }
    }
  }

  var sheet: Sheet?

  func present(_ sheet: Sheet) { self.sheet = sheet }
}
