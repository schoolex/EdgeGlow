// Draws the README images from the real panel with a simulated strip. Run script/screenshots.sh.
import SwiftUI

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let part = CommandLine.arguments[2]  // "pages", or the number of a pattern to animate.
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.finishLaunching()
let glow = Glow()
// Start and finish with no saved settings.
let domain = ProcessInfo.processInfo.processName
glow.prefs.removePersistentDomain(forName: domain)
glow.prefs.register(defaults: ["corner": 3, "speed": 1])
glow.displaysAsleep = { false }
glow.setBrightness(0.65)
glow.setColour([1, 0.68, 0.36])
glow.setPalette([[255, 60, 120], [90, 60, 255], [0, 200, 255]])
let evening = Calendar.current.date(
  from: DateComponents(year: 2026, month: 3, day: 4, hour: 19, minute: 30))!
glow.date = { evening }

func render(_ view: some View, _ name: String) {
  let host = NSHostingView(rootView: view.environment(\.controlActiveState, .key))
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 320, height: 100), styleMask: .borderless,
    backing: .buffered, defer: false)
  window.appearance = NSAppearance(named: .darkAqua)
  window.contentView = host
  window.setContentSize(host.fittingSize)
  RunLoop.main.run(until: Date().addingTimeInterval(0.02))
  host.layoutSubtreeIfNeeded()
  let size = host.bounds.size
  let image = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  image.size = size
  host.cacheDisplay(in: host.bounds, to: image)
  try! image.representation(using: .png, properties: [:])!
    .write(to: out.appendingPathComponent(name + ".png"))
}

func page(_ content: some View) -> some View {
  VStack(alignment: .leading, spacing: 14) { content }
    .padding(12).frame(width: 320).fixedSize(horizontal: false, vertical: true)
    .background(Color(white: 0.118))
}

// Freezes the lights at one moment, so every run draws the same picture.
func show(_ pattern: Pattern, _ phase: Double) {
  if glow.pattern != pattern { glow.setPattern(pattern) }
  glow.generation += 1
  glow.previous = pattern.colors(
    count: 92, phase: phase, base: glow.baseRGB, palette: glow.palette)
}

let schedules = [
  Schedule(minutes: 480, days: Set(2...6), action: .on, look: .screen, brightness: 0.8),
  Schedule(
    minutes: 1260, action: .adjust, look: .colour, colour: [1, 0.68, 0.36], brightness: 0.3),
  Schedule(minutes: 1380, action: .off),
]
glow.setSchedules(schedules)
if part == "pages" {
  show(.rainbow, 0)
  render(page(Panel(glow: glow).main), "Panel")
  render(page(SchedulePage(glow: glow, done: {})), "Schedule")
  render(page(SchedulePage(glow: glow, done: {}, editing: schedules[1].id)), "ScheduleEditor")
  render(page(SetupPage(glow: glow, done: {})), "Setup")
} else {
  let index = Int(part)!
  for i in 0..<36 {
    show([.rainbow, .trail, .palette][index], Double(i) / 36)
    autoreleasepool {
      // Patterns differ in their controls, so keep only the part above them.
      let top = page(Panel(glow: glow).main).frame(height: 392, alignment: .top).clipped()
      render(top, String(format: "frame%03d", index * 36 + i))
    }
  }
}
glow.prefs.removePersistentDomain(forName: domain)
glow.prefs.synchronize()
exit(0)
