// Port of src/screens/SettingsSheet/components/Backups/ViewWalletBackup.tsx
// Wallet backup NavigationStack
// └── ViewWalletBackup → SecretWarning → ShowSecretView
//     ├── Menu radius 18, wallet row 60, action rows 52
//     └── SecretWarning inset 24; SecretDisplayCard radius 25
import SwiftUI

struct WalletBackupFlow: View {
  let groupID: UUID

  init(groupID: UUID) {
    self.groupID = groupID
  }

  var body: some View {
    SettingsSheet(backupGroupID: groupID)
  }
}
