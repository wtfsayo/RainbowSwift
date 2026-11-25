// Port of src/features/backup/components/ManualBackupPrompt.tsx
// Inset horizontal 24, vertical 44
// ├── heading: image 72, bottom 8, 26pt bold, bottom inset 44
// └── separator / Back Up Now / separator / Already backed up / separator
//     └── actions vertical inset 24, press scale 0.95
import SwiftUI

struct ManualBackupPrompt: View {
  let onBackup: () -> Void
  let onAlreadyBackedUp: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 8) {
        Image("ManuallyBackedUp").resizable().frame(width: 72, height: 72)
        RText(L.t("back_up.manual.backup_manually_now"), .heading26, weight: .bold, align: .center)
      }.padding(.horizontal, 24).padding(.bottom, 44)
      separator
      Button(action: onBackup) {
        RText(L.t("back_up.manual.back_up_now"), .title20, weight: .bold, color: RColor.Legacy.appleBlue)
          .frame(maxWidth: .infinity).padding(.vertical, 24).contentShape(Rectangle())
      }.buttonStyle(.pressAnimation(scaleTo: 0.95))
      separator
      Button(action: onAlreadyBackedUp) {
        RText(L.t("back_up.manual.already_backed_up"), .title20, weight: .bold, color: RColor.labelSecondary)
          .frame(maxWidth: .infinity).padding(.vertical, 24).contentShape(Rectangle())
      }.buttonStyle(.pressAnimation(scaleTo: 0.95))
      separator
    }.padding(.horizontal, 24).padding(.vertical, 44)
      .background(RColor.surfacePrimary)
  }

  private var separator: some View { RColor.separatorSecondary.frame(height: 1) }
}
