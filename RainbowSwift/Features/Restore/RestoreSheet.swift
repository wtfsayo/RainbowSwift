// Port of src/screens/RestoreSheet.tsx
// RestoreSheet.tsx:27-40: surfaceSecondary sheet, navigation stack.
// ChooseBackupStep.tsx:47-53,77-143: inset 19/top 12, 72pt image,
// title, 52pt menu rows with 18pt corners and 44pt between menus.
import SwiftUI

struct RestoreSheet: View {
  @State private var state: State = .loading
  private enum State { case loading, empty, failed }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          VStack(alignment: .leading, spacing: 8) {
            Image("WalletsAndBackup").resizable().frame(width: 72, height: 72)
              .padding(.leading, -12).padding(.top, 8).padding(.bottom, -24)
            Text(L.t("back_up.cloud.choose_backup"))
              .font(.custom(RainbowWeight.heavy.rawValue, size: 26))
              .tracking(0.6).foregroundStyle(RColor.Legacy.dark)
              .padding(.top, 15).padding(.bottom, 12)
          }.padding(.bottom, 16)
          switch state {
          case .loading:
            HStack {
              ProgressView()
              Text(L.t("back_up.cloud.fetching_backups", ["cloudPlatformName": "iCloud"]))
                .font(.custom(RainbowWeight.semibold.rawValue, size: 18))
                .foregroundStyle(RColor.Legacy.blueGreyDark)
            }.frame(maxWidth: .infinity).padding(.top, 40)
          case .empty, .failed:
            VStack(spacing: 44) {
              menuRow(L.t(state == .empty ? "back_up.cloud.no_backups" : "back_up.cloud.failed_to_fetch_backups"))
              Button { Task { await refresh() } } label: {
                menuRow(L.t(state == .empty ? "back_up.cloud.refresh" : "back_up.cloud.retry"))
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
          }
        }.padding(.horizontal, 19).padding(.top, 12)
      }
      .background(RColor.surfaceSecondary)
      .navigationBarTitleDisplayMode(.inline)
      .task { await refresh() }
    }
  }

  private func menuRow(_ title: String) -> some View {
    HStack {
      RText(title, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold), color: RColor.secondary60)
      Spacer()
    }
    .padding(.horizontal, 16).frame(height: 52)
    .background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 18))
    .rainbowShadow(RShadow.s12)
    .contentShape(Rectangle())
  }

  private func refresh() async {
    state = .loading
    let result = await Task.detached { () -> State in
      guard let container = FileManager.default.url(forUbiquityContainerIdentifier: nil) else { return .failed }
      let directory = container.appendingPathComponent("Documents/rainbow.me/wallet-backups", isDirectory: true)
      do {
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        return files.filter { $0.lastPathComponent != "UserData.json" }.isEmpty ? .empty : .failed
      } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
        return .empty
      } catch {
        return .failed
      }
    }.value
    state = result
  }
}
