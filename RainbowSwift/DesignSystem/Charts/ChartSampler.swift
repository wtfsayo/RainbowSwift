import Foundation

enum ChartSampler {
  enum TangentPolicy { case simultaneous, sequential }

  static func sample<Point>(_ data: [Point], x: (Point) -> Double, y: (Point) -> Double,
                            make: (Double, Double) -> Point, tangentPolicy: TangentPolicy) -> [Point]? {
    guard data.count > 1, let first = data.first, let last = data.last, x(last) > x(first) else { return nil }
    let count = data.count
    var slopes = [Double](repeating: 0, count: count - 1)
    var tangents = [Double](repeating: 0, count: count)
    for i in 0..<(count - 1) {
      let dx = x(data[i + 1]) - x(data[i])
      guard dx > 0 else { return nil }
      slopes[i] = (y(data[i + 1]) - y(data[i])) / dx
      if i > 0 { tangents[i] = (slopes[i - 1] + slopes[i]) / 2 }
    }
    tangents[0] = slopes[0]
    tangents[count - 1] = slopes[count - 2]
    for i in slopes.indices where slopes[i] == 0 {
      tangents[i] = 0
      tangents[i + 1] = 0
    }
    func adjustment(_ i: Int) -> (Int, Double, Double, Double)? {
      guard slopes[i] != 0 else { return nil }
      let a = tangents[i] / slopes[i], b = tangents[i + 1] / slopes[i]
      let distance = a * a + b * b
      return distance > 9 ? (i, a, b, 3 / sqrt(distance)) : nil
    }
    func apply(_ item: (Int, Double, Double, Double)) {
      let (i, a, b, tau) = item
      tangents[i] = tau * a * slopes[i]
      tangents[i + 1] = tau * b * slopes[i]
    }
    switch tangentPolicy {
    case .simultaneous:
      let adjustments = slopes.indices.compactMap(adjustment)
      for item in adjustments { apply(item) }
    case .sequential:
      for i in slopes.indices { if let item = adjustment(i) { apply(item) } }
    }
    var result: [Point] = []
    result.reserveCapacity(102)
    var index = 0
    for j in 0..<100 {
      let time = x(first) + (x(last) - x(first)) * Double(j) / 99
      while index < count - 2 && x(data[index + 1]) <= time { index += 1 }
      let h = x(data[index + 1]) - x(data[index])
      let t = (time - x(data[index])) / h
      let t2 = t * t, t3 = t2 * t
      let value = (2 * t3 - 3 * t2 + 1) * y(data[index])
        + (t3 - 2 * t2 + t) * h * tangents[index]
        + (-2 * t3 + 3 * t2) * y(data[index + 1])
        + (t3 - t2) * h * tangents[index + 1]
      result.append(make(time, value))
    }
    return result
  }
}
