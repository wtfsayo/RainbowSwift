import SwiftUI
import UIKit

// Port of src/components/Divider.tsx:11-102.
struct RDivider: View {
  var size: CGFloat = 2
  var inset: EdgeInsets = EdgeInsets(top: 0, leading: 19, bottom: 0, trailing: 0)
  var color: Color? = nil
  var horizontal: Bool = true

  var body: some View {
    DividerLine(horizontal: horizontal, inset: inset)
      .fill(color ?? RColor.Legacy.rowDividerExtraLight)
      .frame(maxWidth: horizontal ? .infinity : nil, maxHeight: horizontal ? nil : .infinity)
      .frame(width: horizontal ? nil : size, height: horizontal ? size : nil)
  }
}

private struct DividerLine: Shape {
  let horizontal: Bool
  let inset: EdgeInsets

  func path(in rect: CGRect) -> Path {
    let line = horizontal
      ? rect.inset(by: UIEdgeInsets(top: 0, left: inset.leading, bottom: 0, right: inset.trailing))
      : rect.inset(by: UIEdgeInsets(top: inset.top, left: 0, bottom: inset.bottom, right: 0))
    var corners: UIRectCorner = []
    if horizontal {
      if inset.leading != 0 { corners.formUnion([.topLeft, .bottomLeft]) }
      if inset.trailing != 0 { corners.formUnion([.topRight, .bottomRight]) }
    } else {
      if inset.top != 0 { corners.formUnion([.topLeft, .topRight]) }
      if inset.bottom != 0 { corners.formUnion([.bottomLeft, .bottomRight]) }
    }
    return Path(UIBezierPath(roundedRect: line, byRoundingCorners: corners, cornerRadii: CGSize(width: 2, height: 2)).cgPath)
  }
}
