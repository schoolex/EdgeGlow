import Foundation

let pitch = 800
var pixels = [UInt8](repeating: 0, count: pitch * 108)
for y in 0..<108 {
  for x in 0..<192 {
    let i = y * pitch + x * 4
    pixels[i] = 7
    pixels[i + 1] = UInt8(y)
    pixels[i + 2] = UInt8(x)
  }
}
for three in [false, true] {
  let layout = Layout(count: 92, three: three)
  let colors = layout.sample(pixels, pitch)
  precondition(colors.count == 276)
  if !three { precondition(layout.starts == [0, 29, 46, 75]) }
  for reverse in [false, true] {
    for corner in 0..<4 {
      let bytes = layout.ranges(colors, corner: corner, reverse: reverse, brightness: 1)
      precondition(bytes.count == 460)
      var seen = Set<Int>()
      for i in 0..<92 {
        let j = 5 * i
        precondition(bytes[j] == i + 1 && bytes[j + 4] == i + 1 && bytes[j + 3] == 7)
        seen.insert(Int(bytes[j + 1]) * 256 + Int(bytes[j + 2]))
      }
      precondition(seen.count == 92)
      if corner == 3 && !reverse {
        precondition(bytes[1] == 4 && bytes[2] == (three ? 98 : 97))
        precondition(bytes[6] == 4 && bytes[7] < bytes[2])
      }
      let packet = screenPacket(bytes, sequence: 1)
      precondition(packet.count == 512 && packet.prefix(6) == [83, 67, 1, 211, 1, 128])
      precondition(
        packet[466] == packet.prefix(466).reduce(0, &+)
          && packet.dropFirst(467).allSatisfy { $0 == 0 })
    }
  }
  let solid = layout.ranges(
    Array(repeating: 100, count: 276), corner: 0, reverse: false, brightness: 0.5)
  precondition(solid == [1, 50, 50, 50, 92])
}
print("92 independent samples, orientation, brightness, packet and compression passed")
// A yellow window on a black screen lights the wall. A few bright pixels barely do.
for (inset, expected) in [(0.0, 200.0...255.01), (0.15, 120.0...255.01), (0.6, 0.0...0.0)] {
  var screen = [UInt8](repeating: 0, count: 192 * 108 * 4)
  for y in 0..<108 {
    for x in 0..<192 {
      let inside =
        Double(min(x, 191 - x)) >= inset * 192 && Double(min(y, 107 - y)) >= inset * 108
      if inside {
        screen[(y * 192 + x) * 4 + 1] = 240
        screen[(y * 192 + x) * 4 + 2] = 255
      }
    }
  }
  let layout = Layout(count: 92, three: false)
  let colors = layout.ambient(screen, 768)
  let middle = layout.starts[1] / 2 * 3
  precondition(expected.contains(colors[middle]) && colors[middle + 2] == 0)
}
var specks = [UInt8](repeating: 0, count: 192 * 108 * 4)
for i in stride(from: 0, to: 192 * 108, by: 50) { for c in 0..<3 { specks[i * 4 + c] = 255 } }
let dim = Layout(count: 92, three: false).ambient(specks, 768)
precondition(dim.reduce(0, +) / Double(dim.count) < 40)
var busy = [UInt8]()
for i in 0..<92 {
  let led = UInt8(i + 1)
  busy += [led, UInt8(i * 2), UInt8(255 - i), 9, led]
}
let fitted = limitRanges(busy)
precondition(fitted.count == 120 && screenPacket(fitted, sequence: 1).count == 128)
precondition(fitted[0] == 1 && fitted[119] == 92)
for j in stride(from: 5, to: 120, by: 5) { precondition(fitted[j] == fitted[j - 1] + 1) }
print("Windowed video, small details and frame size passed")
for reverse in [false, true] {
  let layout = Layout(count: 92, three: false)
  let labels = (0..<92).flatMap { [Double($0), 0.0, 0.0] }
  for (corner, first) in [0, 29, 46, 75].enumerated() {
    let data = layout.ranges(labels, corner: corner, reverse: reverse, brightness: 1)
    for i in 0..<92 {
      precondition(Int(data[5 * i + 1]) == (first + (reverse ? 91 - i : i)) % 92)
    }
  }
}
var clock = FrameClock()
_ = clock.advance(at: 1)
precondition(clock.delay(at: 1.020) == 0 && clock.delay(at: 1.002) > 0.014)
let half = blend([0], [255], elapsed: 0.010)
precondition(
  abs(blend(half, [255], elapsed: 0.010)[0] - blend([0], [255], elapsed: 0.020)[0]) < 0.00001)
// Capture skips refreshes the strip cannot show, but never drops below its 30 updates a second.
for refresh in [24, 30, 48, 50, 60, 75, 100, 120, 144, 165, 240] {
  let interval = captureInterval(refresh: refresh, output: 1.0 / 30)
  let refreshes = max(1, (interval * Double(refresh)).rounded(.up))
  let rate = Double(refresh) / refreshes
  precondition(interval >= 0 && rate >= Double(min(refresh, 30)) && rate < 60)
}
var attempts = 0
precondition(
  retryFrame {
    attempts += 1
    return attempts == 2
  })
precondition(attempts == 2)
precondition(
  !retryFrame {
    attempts += 1
    return false
  })
precondition(attempts == 4)
print("All corners, timing, smoothing and retry limits passed")

var power = Power()
let failed = power.beginOff()!
precondition(power.beginOff() == nil)
power.finishOff(failed, ok: false)
precondition(!power.isOff)
let retried = power.beginOff()!
power.finishOff(retried, ok: true)
precondition(power.isOff && power.needsWake && power.beginOff() == nil)
power.deviceChanged()
precondition(!power.isOff && power.needsWake)
let stale = power.beginOff()!
power.wake()
power.finishOff(stale, ok: true)
precondition(!power.isOff && !power.needsWake)
print("Power-off retry, reconnection and wake passed")

let red = [255.0, 0, 0]
let blue = [0.0, 0, 255]
for pattern in Pattern.allCases {
  for phase in [-0.5, 0.0, 0.25, 0.5, 0.99999] {
    let result = pattern.colors(count: 92, phase: phase, base: red, palette: [red, blue])
    precondition(result.count == 276 && result.allSatisfy { (0...255).contains($0) })
    if pattern == .palette && phase == 0 {
      precondition(result.prefix(3) == red[...] && result[138...140] == blue[...])
    }
  }
}
print("All patterns and custom wave passed")
for reverse in [true, false] {
  let data = patternRanges(
    (0..<92).flatMap { [Double($0), 0.0, 255.0] }, brightness: 1, reverse: reverse)
  precondition(screenPacket(data, sequence: 1).count == 64)
  var next = 1
  for j in stride(from: 0, to: data.count, by: 5) {
    precondition(Int(data[j]) == next && Int(data[j + 4]) >= next)
    next = Int(data[j + 4]) + 1
  }
  precondition(next == 93)
}
print("Single-report pattern coverage passed")

// Schedules use local time. 6 March 2026 is a Friday; clocks go forward on Sunday the 8th.
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "America/New_York")!
func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
  calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
}
let night = Schedule(minutes: 22 * 60, days: Set(2...6), action: .off)
precondition(night.previous(upTo: at(6, 22), calendar) == at(6, 22))
precondition(night.previous(upTo: at(6, 21, 59), calendar) == at(5, 22))
precondition(night.next(after: at(6, 22), calendar) == at(9, 22))
let weekly = Schedule(minutes: 600, days: [6], action: .on)
precondition(weekly.next(after: at(6, 10), calendar) == at(13, 10))
precondition(weekly.previous(upTo: at(13, 9), calendar) == at(6, 10))
let skipped = Schedule(minutes: 150, days: [1], action: .on)
let moved = skipped.previous(upTo: at(8, 12), calendar)!
precondition(moved >= at(8, 3) && moved < at(8, 4))
let morning = Schedule(minutes: 8 * 60, action: .on, look: .pattern(.trail), brightness: 0.4)
var paused = night
paused.active = false
let all = [morning, night, paused]
func due(_ from: Date, _ to: Date) -> [Schedule] {
  Schedule.due(all, after: from, upTo: to, calendar)
}
precondition(due(at(6, 21), at(6, 21, 59)).isEmpty && due(at(6, 22), at(6, 23)).isEmpty)
precondition(due(at(5, 12), at(6, 7)) == [night] && due(at(5, 12), at(6, 12)) == [night, morning])
precondition(due(at(1, 0), at(6, 23)) == [morning, night])
precondition(Schedule.upcoming(all, after: at(6, 23), calendar)! == (at(7, 8), morning))
precondition(Schedule.upcoming([paused], after: at(6, 23), calendar) == nil)
let stored = try JSONDecoder().decode([Schedule].self, from: JSONEncoder().encode(all))
precondition(stored == all)
print("Schedule times, missed changes, clock change and storage passed")

precondition([0, 1, 2].map { cycleSeconds(speed: $0) } == [12, 6, 2.5])
precondition(cycleSeconds(speed: -1) == 12 && cycleSeconds(speed: 9) == 2.5)
let cycles = stride(from: 0.0, through: 2, by: 0.05).map { cycleSeconds(speed: $0) }
precondition(zip(cycles, cycles.dropFirst()).allSatisfy { $0 > $1 })
print("Pattern speed range and saved settings passed")
