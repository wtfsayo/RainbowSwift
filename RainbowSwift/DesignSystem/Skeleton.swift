import SwiftUI

// Port of <Skeleton> + ShimmerAnimation (src/components/skeleton/Skeleton.tsx,
// src/components/animations/ShimmerAnimation.tsx):
//   skeleton #F6F7F8 / #191B21, shimmer #EDEEF1 / #1F2229 (light / dark)
//   children act as the mask (MaskedView), so only fake shapes show the shimmer.
//   Shimmer disabled under IS_TEST (skeleton/Skeleton.tsx:81).
struct Skeleton<Mask: View>: View {
  var animated = true
  @ViewBuilder let mask: () -> Mask

  var body: some View {
    ShimmerFill(base: RColor.Legacy.skeleton, shimmer: RColor.Legacy.shimmer, animated: animated && !AppEnvironment.isTest)
      .mask(alignment: .topLeading) { mask() }
  }
}

// Port of the block <Skeleton> (src/components/Skeleton.tsx) used by Discover, Activity and prediction sections:
//   AccentColorProvider skeletonColor: light fillSecondary, dark opacity('#191A1C', 0.7); borderRadius default 18
//   ShimmerAnimation color = gradientColor = opacity(fill, dark ? 0.025 : 0.06). No IS_TEST gate in this component.
struct BlockSkeleton: View {
  var borderRadius: CGFloat = 18
  var body: some View {
    ShimmerFill(base: RColor.blockSkeleton, shimmer: RColor.blockSkeletonShimmer, animated: true)
      .clipShape(RoundedRectangle(cornerRadius: borderRadius, style: .continuous))
  }
}

/// ShimmerAnimation.tsx: gradient [shimmer@0, shimmer, shimmer@0], start (1, .5) → end (0, .5);
/// translateX loops -1.5w → +1.5w over 2500 ms, bezier (0.76, 0, 0.24, 1), over a solid base fill.
private struct ShimmerFill: View {
  let base: Color
  let shimmer: Color
  let animated: Bool
  @State private var phase: CGFloat = -1.5

  var body: some View {
    GeometryReader { geo in
      ZStack {
        base
        if animated {
          LinearGradient(colors: [shimmer.opacity(0), shimmer, shimmer.opacity(0)], startPoint: .trailing, endPoint: .leading)
            .frame(width: geo.size.width)
            .offset(x: phase * geo.size.width)
        }
      }
    }
    .onAppear {
      guard animated else { return }
      withAnimation(.timingCurve(0.76, 0, 0.24, 1, duration: 2.5).repeatForever(autoreverses: false)) {
        phase = 1.5
      }
    }
  }
}

/// FakeText: height 10 default, radius height/2.
struct FakeText: View {
  let width: CGFloat
  var height: CGFloat = 10
  var body: some View {
    RoundedRectangle(cornerRadius: height / 2).frame(width: width, height: height)
  }
}

/// FakeAvatar: 40×40, radius 20.
struct FakeAvatar: View {
  var body: some View { Circle().frame(width: 40, height: 40) }
}

// MARK: - AssetListItemSkeleton (src/components/asset-list/AssetListItemSkeleton.tsx)
//
// Container height CoinRowHeight 59, opacity 1 - 0.2 * index when descendingOpacity
// └── Skeleton
//     └── Wrapper RowWithMargins margin 10, align flex-end, justify space-between, padding 9/19/10/19
//         ├── FakeAvatar 40
//         └── ColumnWithMargins flex 1, margin 10
//             ├── FakeRow (height 10, paddingTop 5, paddingBottom 5, align flex-end, space-between)
//             │   ├── FakeText 100   └── FakeText 80
//             └── FakeRow
//                 ├── FakeText 60    └── FakeText 50
struct AssetListItemSkeleton: View {
  var index = 0
  var descendingOpacity = false

  var body: some View {
    Skeleton {
      HStack(alignment: .bottom, spacing: 10) {
        FakeAvatar()
        VStack(spacing: 10) {
          fakeRow(FakeText(width: 100), FakeText(width: 80))
          fakeRow(FakeText(width: 60), FakeText(width: 50))
        }
      }
      .padding(.top, 9)
      .padding(.horizontal, 19)
      .padding(.bottom, 10)
    }
    .frame(height: 59)
    .opacity(1 - 0.2 * Double(descendingOpacity ? index : 0))
  }

  private func fakeRow(_ left: FakeText, _ right: FakeText) -> some View {
    HStack(alignment: .bottom) {
      left
      Spacer(minLength: 0)
      right
    }
    .frame(height: 10)
    .padding(.vertical, 5)
  }
}
