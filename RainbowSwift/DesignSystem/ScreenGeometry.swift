import UIKit

let screenCornerRadius = (UIScreen.main.value(forKey: "_displayCornerRadius") as? NSNumber).map { CGFloat(truncating: $0) } ?? 0
