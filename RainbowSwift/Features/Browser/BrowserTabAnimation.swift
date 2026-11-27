// Port of src/features/dapp-browser/utils/styleUtils.ts
import SwiftUI

struct BrowserTabTransform {
  var scale: CGFloat
  var x: CGFloat
  var y: CGFloat
  var height: CGFloat
  var borderRadius: CGFloat
  var opacity: Double
  var surroundingX: CGFloat = 0
}
enum BrowserTabSwitchPhase {
  case inactive, active, entering, exiting
}

struct BrowserTabSwitchState {
  var phase: BrowserTabSwitchPhase = .inactive
  var gestureProgress: CGFloat = 0
  var translationX: CGFloat = 0
  var pendingOffset = 0
  var held = false
}


enum BrowserTabAnimation {
  static let columnGap: CGFloat = 20
  static let rowGap: CGFloat = 28
  static let singleScale: CGFloat = 0.7
  static let topPadding: CGFloat = 16
  static let switchGap: CGFloat = 40
  static let switchAmplification: CGFloat = 1.25
  static let zoomedRadius: CGFloat = 16

  static func columnWidth(_ width: CGFloat) -> CGFloat { (width - columnGap * 3) / 2 }
  static func multiScale(_ width: CGFloat) -> CGFloat { columnWidth(width) / width }
  static func collapsedHeight(_ size: CGSize) -> CGFloat { min(size.height, size.width * 4 / 3) }
  static func rowHeight(_ size: CGSize) -> CGFloat {
    columnWidth(size.width) * collapsedHeight(size) / size.width + rowGap
  }

  static func gridPosition(index: Int, count: Int, size: CGSize) -> CGPoint {
    guard count > 1 else { return .zero }
    return CGPoint(
      x: CGFloat(index % 2) * (columnWidth(size.width) + columnGap) - (columnWidth(size.width) + columnGap) / 2,
      y: CGFloat(index / 2) * rowHeight(size)
    )
  }

  static func scrollCenter(index: Int, count: Int, size: CGSize, screenHeight: CGFloat, bottomInset: CGFloat) -> CGFloat {
    let row = rowHeight(size)
    let contentHeight = CGFloat((count + 1) / 2) * row + bottomInset + 165 + 28
    guard contentHeight > screenHeight else { return 0 }
    let currentRow = CGFloat(index / 2)
    let center = currentRow * row + (currentRow - 1) * 28 + row / 2 + 37
    return max(0, min(contentHeight - screenHeight, center - screenHeight / 2))
  }

  static func gestureProgress(translationY: CGFloat, count: Int, size: CGSize) -> CGFloat {
    let minScale = count > 1 ? multiScale(size.width) : singleScale
    let maxChange = size.height * (1 - minScale)
    guard maxChange > 0 else { return 0 }
    return min(95, max(0, (-translationY - 16) / maxChange * 100))
  }

  private static func interpolate(_ value: CGFloat, _ input: [CGFloat], _ output: [CGFloat], extend: Bool = false) -> CGFloat {
    let segment = max(0, min(input.count - 2, (1..<input.count).first(where: { value <= input[$0] }).map { $0 - 1 } ?? input.count - 2))
    let fraction = (value - input[segment]) / (input[segment + 1] - input[segment])
    let t = extend ? fraction : min(1, max(0, fraction))
    return output[segment] + (output[segment + 1] - output[segment]) * t
  }

  static func transform(progress: CGFloat, index: Int, activeIndex: Int, count: Int,
                        size: CGSize, switchState: BrowserTabSwitchState) -> BrowserTabTransform {
    let p = min(1, max(0, progress / 100))
    let pending = activeIndex + switchState.pendingOffset
    let active = index == pending
    let multiple = count > 1
    let multi = multiScale(size.width)
    let endScale = multiple ? multi : singleScale
    let grid = gridPosition(index: index, count: count, size: size)
    let radius = (11 + 6) / endScale
    let fullSize = active || (abs(index - pending) == 1 &&
      (switchState.phase == .active || switchState.phase == .exiting || progress < 1))
    let useSwitchStyle = switchState.phase != .inactive && fullSize
    let borderProgress = useSwitchStyle ? min(1, max(0, switchState.gestureProgress / 100)) : p
    let border = fullSize ? zoomedRadius + (radius - zoomedRadius) * borderProgress : radius
    let height = fullSize ? size.height + (collapsedHeight(size) - size.height) * p : collapsedHeight(size)
    if !useSwitchStyle {
      let scale = (active ? 1 : multi) + (endScale - (active ? 1 : multi)) * p
      return BrowserTabTransform(scale: scale, x: grid.x * (active ? p : 1),
        y: (grid.y + topPadding) * (active ? p : 1), height: height,
        borderRadius: border, opacity: active ? 1 : (progress <= 1 ? 0 : Double(p)))
    }

    let gp = switchState.gestureProgress
    let entering = switchState.phase == .entering
    let exiting = switchState.phase == .exiting
    let extending = entering || exiting
    let scale: CGFloat
    let reference: CGFloat
    if active {
      scale = interpolate(gp, [0, 80, 100, 110], [1, endScale, endScale, 1 - endScale * 1.1], extend: extending)
      let referenceEnd = endScale + (1 - endScale) * 0.2
      reference = interpolate(gp, [0, 80, 100, 110], [1, referenceEnd, referenceEnd, 1 - endScale * 1.1], extend: extending)
    } else {
      scale = interpolate(gp, [0, 50], [1, endScale + (1 - endScale) * (1 - 50.0 / 80.0)])
      reference = interpolate(gp, [0, 50], [1, endScale + (1 - endScale) * 0.5])
    }
    let adjustedScale = scale + (endScale - scale) * progress / 100
    let tabWidth = size.width + switchGap
    let tabX = CGFloat(index - activeIndex) * tabWidth
    let switchX = switchState.translationX * switchAmplification
    let tabY = (reference - scale) * size.height
    let baseX = active || gp < 70 ? tabX + switchX : tabX - tabWidth * CGFloat(switchState.pendingOffset)
    let reveal = (switchState.phase == .active && switchState.held) || exiting
    let adjustment: CGFloat = reveal ? 0 : (index < pending ? -100 : (index > pending ? 100 : 0))
    let enteringOpacity: Double = active || (gp < 70 && reveal) ? 1 : 0
    let opacity: Double = scale == 1 ? (abs(tabX + switchX) < tabWidth ? 1 : 0) : enteringOpacity
    let enterX = entering ? grid.x * progress / 100 : 0
    let enterY = entering ? (grid.y + topPadding) * progress / 100 + tabY * (1 - progress / 100) : tabY
    let finalY = active || gp < 70 ? enterY : 0
    let extraScale: CGFloat = active || gp < 70 ? 1 : 1 / scale
    let finalX = entering
      ? tabX * (1 - progress / 100) + switchX + progress / 100 * tabWidth * CGFloat(switchState.pendingOffset)
      : baseX
    return BrowserTabTransform(scale: adjustedScale * extraScale,
      x: enterX + adjustedScale * extraScale * finalX,
      y: finalY, height: height, borderRadius: border, opacity: opacity, surroundingX: adjustment)
  }
}