import WalletCore

final class WalletSecretSession {
  enum Secret {
    case hd(HDWallet, Int)
    case privateKey(PrivateKey)
  }

  var secret: Secret?
}
