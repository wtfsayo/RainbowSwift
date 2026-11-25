// Port of src/screens/ProfileScreen.tsx
// ProfileScreenPage: full-size dark page, status-bar inset
// ├── Navbar: account avatar on left, centered "Activity"
// └── ActivityList
//     ├── loading: four skeletons, height 44, horizontal 20, vertical 3
//     ├── sections: header height 59, horizontal 20, vertical 18
//     │   └── transaction rows, height 59, horizontal 19
//     └── empty: island emoji and "No transactions yet", width 200
import SwiftUI

struct ActivityScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var store = ActivityStore()

  var body: some View {
    VStack(spacing: 0) {
      header
      if !store.hasLoaded && store.isLoading {
        VStack(spacing: 6) {
          ForEach(0..<4, id: \.self) { _ in
            Skeleton { RoundedRectangle(cornerRadius: 8) }
              .frame(height: 44).padding(.horizontal, 20)
          }
          Spacer()
        }
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            if store.sections.isEmpty && store.error == nil && store.hasLoaded {
              emptyState
            }
            ForEach(store.sections) { section in
              RText(section.title, .title20, weight: .bold, color: RColor.Legacy.sky, numberOfLines: 1)
                .frame(maxWidth: .infinity, minHeight: 59, alignment: .bottomLeading)
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
                .frame(height: 59, alignment: .bottom)
              ForEach(section.rows) { row in
                TransactionRow(row: row)
                  .accessibilityElement(children: .combine)
                  .accessibilityIdentifier("transaction-row")
                  .onAppear {
                    if row.id == store.rows.last?.id { Task { await store.loadNextPage() } }
                  }
              }
            }
            if store.isLoading && store.hasLoaded { ProgressView().tint(RColor.labelTertiary).frame(height: 40) }
            if let error = store.error {
              Text(error).font(.custom(RainbowWeight.medium.rawValue, size: 14))
                .foregroundStyle(RColor.labelSecondary).multilineTextAlignment(.center).padding(20)
            }
          }
          .padding(.bottom, store.rows.isEmpty ? 0 : 90)
        }
        .refreshable { if let address = app.account?.address { await store.refresh(address: address) } }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RColor.surfacePrimary.ignoresSafeArea())
    .navigationBarBackButtonHidden(true)
    .task(id: app.account?.address) {
      if let address = app.account?.address { await store.refresh(address: address) }
    }
  }

  private var header: some View {
    ZStack {
      RText("Activity", .body17Semibold, weight: .bold, color: RColor.label)
      HStack {
        Button { dismiss() } label: {
          Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold))
            .foregroundStyle(RColor.label).frame(width: 44, height: 44)
        }
        .buttonStyle(.pressAnimation(scaleTo: 0.8))
        .accessibilityLabel("Back")
        Spacer()
      }
    }
    .frame(height: 56)
    .padding(.horizontal, 10)
  }

  private var emptyState: some View {
    GeometryReader { geometry in
      VStack(spacing: 0) {
        Text("🏝").font(.system(size: 34))
        Text("No transactions yet")
          .font(.custom(RainbowWeight.bold.rawValue, size: 16))
          .tracking(0.3)
          .foregroundStyle(RColor.Legacy.blueGreyDark50.opacity(0.8))
          .multilineTextAlignment(.center)
          .frame(width: 200)
      }
      .frame(width: geometry.size.width, height: geometry.size.height)
    }
    .frame(minHeight: max(300, UIScreen.main.bounds.height - 220))
  }
}
