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

  // Looks a quarter of the way into the screen, so a video in a window or between black bars
  // still lights the wall. Bright, vivid pixels and those nearest the edge count the most.
  func ambient(_ p: UnsafePointer<UInt8>, _ stride: Int) -> [Double] {
    var colors = [Double]()
    colors.reserveCapacity(3 * count)
    for (x, y, x2, y2) in regions {
      let side = y >= 8 && y2 <= 100 && (x == 0 || x == 184) && x2 - x == 8
      let depth = side ? 48 : 27
      let xs = !side ? x..<x2 : x == 0 ? 0..<depth : (192 - depth)..<192
      let ys = side ? y..<y2 : y == 0 ? 0..<depth : (108 - depth)..<108
      var plain = (0.0, 0.0, 0.0)
      var vivid = (0.0, 0.0, 0.0)
      var plainWeight = 0.0
      var vividWeight = 0.0
      for j in ys {
        for i in xs {
          let a = p + j * stride + i * 4
          let r = Double(a[2])
          let g = Double(a[1])
          let b = Double(a[0])
          let distance = side ? min(i, 191 - i) : min(j, 107 - j)
          let near = 1 - 0.7 * Double(distance) / Double(depth)
          let high = max(r, g, b)
          let weight = near * (0.002 + high / 255 * (0.25 + (high - min(r, g, b)) / 255))
          plain = (plain.0 + r * near, plain.1 + g * near, plain.2 + b * near)
          vivid = (vivid.0 + r * weight, vivid.1 + g * weight, vivid.2 + b * weight)
          plainWeight += near
          vividWeight += weight
        }
      }
      let rgb = [vivid.0 / vividWeight, vivid.1 / vividWeight, vivid.2 / vividWeight]
      // Small details, such as text on a dark page, must not light the whole wall.
      let limit = 4 * max(plain.0, plain.1, plain.2) / plainWeight
      let scale = min(1, limit / max(rgb.max()!, 1))
      colors += rgb.map { $0 * scale }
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

// Joins the most similar neighbours until a frame fits in two USB reports. Longer frames sent at
// full speed can lock up the controller until it is unplugged.
func limitRanges(_ data: [UInt8], to limit: Int = 24) -> [UInt8] {
  var parts = stride(from: 0, to: data.count, by: 5).map { Array(data[$0..<($0 + 5)]) }
  func width(_ p: [UInt8]) -> Double { Double(p[4]) - Double(p[0]) + 1 }
  while parts.count > limit {
    var best = 0
    var least = Double.infinity
    for i in 0..<(parts.count - 1) {
      let a = parts[i]
      let b = parts[i + 1]
      var difference = 0.0
      for c in 1...3 { difference += pow(Double(a[c]) - Double(b[c]), 2) }
      let cost = (difference + 1) * width(a) * width(b) / (width(a) + width(b))
      if cost < least {
        least = cost
        best = i
      }
    }
    let a = parts[best]
    let b = parts[best + 1]
    var joined = a
    for c in 1...3 {
      let sum = Double(a[c]) * width(a) + Double(b[c]) * width(b)
      joined[c] = UInt8((sum / (width(a) + width(b))).rounded())
    }
    joined[4] = b[4]
    parts[best] = joined
    parts.remove(at: best + 1)
  }
  return parts.flatMap { $0 }
}

// Never wait for a second timer tick when a long USB write finishes.
struct FrameClock {
  static let interval = 1.0 / 60
  var lastStart: Double?
  func delay(at now: Double, interval: Double = Self.interval) -> Double {
    max(0, (lastStart.map { $0 + interval } ?? now) - now)
  }
  mutating func advance(at now: Double) -> Double {
    defer { lastStart = now }
    return max(0, now - (lastStart ?? (now - Self.interval)))
  }
}

// The strip takes 30 updates a second, so skip the display refreshes it could never show. Asks
// for half a refresh less than the wanted gap, because a frame that is a hair early is dropped.
func captureInterval(refresh: Int, output: Double) -> Double {
  let rate = Double(max(refresh, 1))
  return max(0, (rate * output + 0.001).rounded(.down) - 0.5) / rate
}

func blend(_ from: [Double], _ to: [Double], elapsed: Double) -> [Double] {
  guard from.count == to.count else { return to }
  let weight = exp(-elapsed / 0.016)
  return zip(from, to).map { old, new in
    let delta = (old - new) * weight
    return abs(delta) < 0.5 ? new : new + delta
  }
}

enum Pattern: Int, CaseIterable, Codable {
  case rainbow = 20
  case breathe, trail, palette
  var title: String {
    switch self {
    case .rainbow: return "Rainbow Wave"
    case .breathe: return "Breathe"
    case .trail: return "Light Trail"
    case .palette: return "Custom Wave"
    }
  }

  func colors(count: Int, phase: Double, base: [Double], palette: [[Double]]) -> [Double] {
    let stops = palette.count >= 2 ? palette : [base, [0, 0, 0]]
    var result = [Double]()
    result.reserveCapacity(count * 3)
    for i in 0..<count {
      let position = phase - Double(i) / Double(count)
      let u = position - floor(position)
      switch self {
      case .rainbow:
        for offset in [0.0, 1.0 / 3, 2.0 / 3] {
          result.append(255 * max(0, min(1, abs(u - offset - round(u - offset)) * -6 + 2)))
        }
      case .breathe:
        let level = 0.55 - 0.45 * cos(phase * 2 * .pi)
        result += base.map { $0 * level }
      case .trail:
        let level = exp(-9 * u)
        result += base.map { $0 * level }
      case .palette:
        let x = u * Double(stops.count)
        let a = min(Int(x), stops.count - 1)
        let b = (a + 1) % stops.count
        let t = x - Double(a)
        for k in 0..<3 { result.append(stops[a][k] * (1 - t) + stops[b][k] * t) }
      }
    }
    return result
  }
}

// Animated patterns use one HID report. Leave screen capture at full resolution.
func patternRanges(_ colors: [Double], brightness: Double, reverse: Bool) -> [UInt8] {
  let count = colors.count / 3
  let sections = min(11, count)
  var result: [UInt8] = []
  for section in 0..<sections {
    let start = section * count / sections
    let end = (section + 1) * count / sections
    let centre = (start + end) / 2
    let index = reverse ? count - 1 - centre : centre
    result.append(UInt8(start + 1))
    for channel in 0..<3 {
      result.append(UInt8(clamping: Int((colors[index * 3 + channel] * brightness).rounded())))
    }
    result.append(UInt8(end))
  }
  return result
}

// Seconds per pattern cycle. Speeds 0, 1 and 2 are the original Slow, Medium and Fast, so
// settings saved before the slider keep their pace.
func cycleSeconds(speed: Double) -> Double {
  let s = min(max(speed, 0), 2)
  return s < 1 ? 12 * pow(0.5, s) : 6 * pow(2.5 / 6, s - 1)
}
