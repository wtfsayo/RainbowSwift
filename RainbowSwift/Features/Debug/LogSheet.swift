// Port of src/features/debug/screens/LogSheet.tsx
// Panel: device height minus safe areas; scroll inset 28, top 40, bottom 44
// `- Stack gap 28: title 20 heavy, message 14/19, separator with top -16
import SwiftUI

struct LogSheet: View {
  struct Section: Identifiable {
    let id = UUID()
    let title: String
    let message: String
  }

  var sections: [Section]?
  @State private var entries: [Log.Entry] = []

  private var displayedSections: [Section] {
    sections ?? entries.map {
      Section(title: "\($0.level.rawValue.uppercased()) · \($0.date.formatted())", message: $0.message)
    }
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 28) {
        ForEach(displayedSections) { section in
          VStack(alignment: .leading, spacing: 12) {
            RText(section.title, .title20, weight: .heavy)
            if !section.message.isEmpty {
              Text(section.message)
                .font(.system(size: 14, design: .monospaced))
                .foregroundStyle(RColor.label)
                .textSelection(.enabled)
            }
            RColor.separatorSecondary.frame(height: 1 / UIScreen.main.scale)
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 28).padding(.top, 40).padding(.bottom, 44)
    }
    .background(RColor.surfacePrimaryElevated)
    .onAppear { entries = Log.snapshot() }
    .presentationDragIndicator(.visible)
  }
}
