import SwiftUI

// Where each edge sample sits around a monitor, matching the order used by Layout.
struct Rim {
  let points: [CGPoint]
  let layout: Layout

  init(count: Int, three: Bool, in rect: CGRect) {
    layout = Layout(count: count, three: three)
    points = layout.regions.map { x, y, x2, y2 in
      // Snap each region to the edge it samples.
      let px = x2 - x == 8 && x == 0 && y >= 8 ? 0 : x == 184 && y >= 8 && y2 <= 100 ? 192 : (x + x2) / 2
      let py = y == 0 ? 0 : y == 100 && y2 == 108 ? 108 : (y + y2) / 2
      return CGPoint(
        x: rect.minX + rect.width * Double(px) / 192, y: rect.minY + rect.height * Double(py) / 108)
    }
  }

  // The edge position lit by one LED, counting from the USB end.
  func position(led: Int, corner: Int, reverse: Bool) -> Int {
    (layout.starts[corner] + (reverse ? layout.count - 1 - led : led)) % layout.count
  }
}

extension Glow {
  // Whether the lights change by themselves. A steady colour only changes with a setting.
  var moving: Bool { enabled && !sleeping && (manual ? pattern != nil : stream != nil) }

  // The colours on the wall now, one per edge position, from 0 to 255.
  func wall(_ rim: Rim) -> [Double]? {
    let count = rim.layout.count
    // A steady colour is drawn once, so skip its fade and show where it ends.
    let previous = manual && pattern == nil ? target : previous
    guard enabled, !sleeping, previous.count == count * 3 else { return nil }
    guard pattern != nil else { return previous }
    // Patterns run along the strip, so rotate them to the USB corner.
    let start = rim.layout.starts[prefs.integer(forKey: "corner")]
    return (0..<count).flatMap { k -> ArraySlice<Double> in
      let i = (k - start + count) % count
      return previous[(i * 3)..<(i * 3 + 3)]
    }
  }
}

// The monitor seen from the front, with the strip's light falling on the wall behind it.
struct MonitorPreview: View {
  @ObservedObject var glow: Glow
  var setup = false
  @Environment(\.accessibilityReduceMotion) var reduceMotion

  static let size = CGSize(width: 296, height: 164)
  static let screen = CGRect(x: 73, y: 32, width: 150, height: 84.4)

  var body: some View {
    let live = glow.moving && !setup && glow.popover.isShown
    TimelineView(
      .animation(minimumInterval: reduceMotion && glow.pattern != nil ? 1 : 1.0 / 30, paused: !live)
    ) { timeline in
      // Canvas only redraws when a value it uses changes, so a still screen costs no drawing.
      let scene = scene(at: timeline.date)
      Canvas { context, _ in draw(context, scene) }
    }
    .frame(width: Self.size.width, height: Self.size.height)
    .background(Color(red: 0.075, green: 0.078, blue: 0.095))
    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(setup ? "Strip position, seen from the front" : "Light preview")
    .accessibilityValue(glow.headline)
  }

  // Everything the picture depends on.
  struct Scene: Equatable {
    var count: Int
    var three: Bool
    var corner: Int
    var reverse: Bool
    var brightness: Double
    var wall: [Double]?

    var rim: Rim {
      Rim(count: count, three: three, in: MonitorPreview.screen.insetBy(dx: 3, dy: 3))
    }
  }

  func scene(at date: Date) -> Scene {
    var scene = Scene(
      count: (10...254).contains(glow.strip.count) ? glow.strip.count : 92,
      three: glow.prefs.bool(forKey: "three"), corner: glow.prefs.integer(forKey: "corner"),
      reverse: glow.prefs.bool(forKey: "reverse"),
      brightness: glow.prefs.double(forKey: "brightness"))
    if !setup { scene.wall = glow.wall(scene.rim) }
    return scene
  }

  func draw(_ context: GraphicsContext, _ scene: Scene) {
    let screen = Self.screen
    let rim = scene.rim

    if setup {
      drawPath(context, scene)
    } else if let wall = scene.wall {
      // Keep dim settings visible: the eye adapts to a dim lamp, a preview does not.
      let level = 0.35 + 0.65 * scene.brightness
      func light(_ radius: Double, _ blur: Double, _ opacity: Double) {
        context.drawLayer { layer in
          layer.addFilter(.blur(radius: blur))
          layer.opacity = opacity * level
          for (k, p) in rim.points.enumerated() {
            // Split each colour into hue and strength, so overlaps get denser but never bleach.
            let peak = max(wall[k * 3], wall[k * 3 + 1], wall[k * 3 + 2])
            guard peak > 0 else { continue }
            let c = Color(
              .sRGB, red: wall[k * 3] / peak, green: wall[k * 3 + 1] / peak,
              blue: wall[k * 3 + 2] / peak, opacity: peak / 255)
            layer.fill(
              Path(ellipseIn: CGRect(x: p.x, y: p.y, width: 0, height: 0).insetBy(
                dx: -radius, dy: -radius)), with: .color(c))
          }
        }
      }
      light(22, 18, 0.75)
      light(7, 5, 0.9)
    }

    // Monitor and stand.
    let stand = Path { p in
      p.addRect(CGRect(x: screen.midX - 9, y: screen.maxY, width: 18, height: 15))
      p.addRoundedRect(
        in: CGRect(x: screen.midX - 27, y: screen.maxY + 14, width: 54, height: 4),
        cornerSize: CGSize(width: 2, height: 2))
    }
    context.fill(stand, with: .color(Color(white: 0.2)))
    let body = Path(roundedRect: screen, cornerRadius: 5)
    context.fill(body, with: .color(Color(white: 0.045)))
    context.stroke(body, with: .color(Color(white: 0.27)), lineWidth: 1)
  }

  // The strip's route: full strength at the USB end, fading towards the last LED.
  func drawPath(_ context: GraphicsContext, _ scene: Scene) {
    let count = scene.count
    let outer = Rim(count: count, three: scene.three, in: Self.screen.insetBy(dx: -7, dy: -7))
    for led in 0..<count {
      let p = outer.points[outer.position(led: led, corner: scene.corner, reverse: scene.reverse)]
      let strength = 1 - 0.85 * Double(led) / Double(count)
      context.fill(
        Path(ellipseIn: CGRect(x: p.x - 1.6, y: p.y - 1.6, width: 3.2, height: 3.2)),
        with: .color(.white.opacity(strength)))
    }
  }
}

// A still slice of a pattern, drawn with the same code that drives the strip.
struct PatternSwatch: View {
  let pattern: Pattern
  let base: [Double]
  let palette: [[Double]]

  var body: some View {
    LinearGradient(colors: colours, startPoint: .leading, endPoint: .trailing)
      .background(Color(red: 0.075, green: 0.078, blue: 0.095))
      .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
  }

  var colours: [Color] {
    let n = 25
    let values: [Double]
    if pattern == .breathe {
      // Breathe changes over time, not along the strip, so show one cycle.
      values = (0..<n).flatMap {
        pattern.colors(count: 1, phase: Double($0) / Double(n - 1), base: base, palette: palette)
      }
    } else {
      values = pattern.colors(count: n, phase: 0.999, base: base, palette: palette)
    }
    return (0..<n).map {
      Color(
        .sRGB, red: values[$0 * 3] / 255, green: values[$0 * 3 + 1] / 255,
        blue: values[$0 * 3 + 2] / 255)
    }
  }
}
