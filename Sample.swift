import Foundation

// Store the edge samples clockwise, starting at the top left.
// Three-sided installations start at the bottom left.
struct Layout {
  let count: Int
  let three: Bool
  let starts: [Int]
  let regions: [(Int, Int, Int, Int)]

  init(count: Int, three: Bool) {
    self.count = count
    self.three = three
    let side = Int((Double(count) * 9 / (three ? 34 : 50)).rounded())
    let top = (count - 2 * side) / (three ? 1 : 2)
    let bottom = count - 2 * side - top
    starts = three ? [0, 0, 0, 0] : [0, top, top + side, count - side]
    var boxes = [(Int, Int, Int, Int)]()
    func horizontal(_ n: Int, _ y: Int, _ reversed: Bool) {
      for k in 0..<n {
        let i = reversed ? n - 1 - k : k
        boxes.append((192 * i / n, y, 192 * (i + 1) / n, y + 8))
      }
    }
    func vertical(_ x: Int, _ reversed: Bool) {
      for k in 0..<side {
        let i = reversed ? side - 1 - k : k
        boxes.append((x, 8 + 92 * i / side, x + 8, 8 + 92 * (i + 1) / side))
      }
    }
    if three { vertical(0, true) }
    horizontal(top, 0, false)
    vertical(184, false)
    if !three {
      horizontal(bottom, 100, true)
      vertical(0, true)
    }
    regions = boxes
  }

  func sample(_ p: UnsafePointer<UInt8>, _ stride: Int) -> [Double] {
    var colors = [Double]()
    colors.reserveCapacity(3 * count)
    for (x, y, x2, y2) in regions {
      var r = 0
      var g = 0
      var b = 0
      for j in y..<y2 {
        for i in x..<x2 {
          let a = p + j * stride + i * 4
          r += Int(a[2])
          g += Int(a[1])
          b += Int(a[0])
        }
      }
      let area = Double((x2 - x) * (y2 - y))
      colors.append(Double(r) / area)
      colors.append(Double(g) / area)
      colors.append(Double(b) / area)
    }
    return colors
  }

  func ranges(_ colors: [Double], corner: Int, reverse: Bool, brightness: Double) -> [UInt8] {
    var data = [UInt8]()
    data.reserveCapacity(5 * count)
    for i in 0..<count {
      let k = (starts[corner] + (reverse ? count - 1 - i : i)) % count
      let r = UInt8(clamping: Int((colors[3 * k] * brightness).rounded()))
      let g = UInt8(clamping: Int((colors[3 * k + 1] * brightness).rounded()))
      let b = UInt8(clamping: Int((colors[3 * k + 2] * brightness).rounded()))
      let n = data.count
      // Merge only exact matches to save USB time on solid backgrounds.
      if n > 0 && data[n - 4] == r && data[n - 3] == g && data[n - 2] == b {
        data[n - 1] = UInt8(i + 1)
      } else {
        data += [UInt8(i + 1), r, g, b, UInt8(i + 1)]
      }
    }
    return data
  }
}

// Never wait for a second timer tick when a long USB write finishes.
struct FrameClock {
  static let interval = 1.0 / 60
  var lastStart: Double?
  func delay(at now: Double) -> Double {
    max(0, (lastStart.map { $0 + Self.interval } ?? now) - now)
  }
  mutating func advance(at now: Double) -> Double {
    defer { lastStart = now }
    return max(0, now - (lastStart ?? (now - Self.interval)))
  }
}

func blend(_ from: [Double], _ to: [Double], elapsed: Double) -> [Double] {
  guard from.count == to.count else { return to }
  let weight = exp(-elapsed / 0.016)
  return zip(from, to).map { old, new in
    let delta = (old - new) * weight
    return abs(delta) < 0.5 ? new : new + delta
  }
}
