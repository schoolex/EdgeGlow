import Cocoa

// Present narrow moving colour bands on the selected display. No input or capture.
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
guard let screen = NSScreen.screens.first else {
  exit(1)
}
let window = NSWindow(
  contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
window.level = .floating
window.ignoresMouseEvents = true
window.isOpaque = false
window.backgroundColor = .clear
window.hasShadow = false
final class Bands: NSView {
  var phase = 0.0
  override func draw(_ dirtyRect: NSRect) {
    let w = bounds.width
    let h = bounds.height
    for i in 0..<92 {
      let f = CGFloat(i)
      NSColor(
        srgbRed: 0.35 + 0.3 * sin(phase + f * 0.14), green: 0.35 + 0.3 * sin(phase + f * 0.14 + 2),
        blue: 0.35 + 0.3 * sin(phase + f * 0.14 + 4), alpha: 1
      ).setFill()
      switch i {
      case 0..<17: NSRect(x: 0, y: f * h / 17, width: 22, height: h / 17 + 1).fill()
      case 17..<46: NSRect(x: (f - 17) * w / 29, y: h - 22, width: w / 29 + 1, height: 22).fill()
      case 46..<63: NSRect(x: w - 22, y: (62 - f) * h / 17, width: 22, height: h / 17 + 1).fill()
      default: NSRect(x: (91 - f) * w / 29, y: 0, width: w / 29 + 1, height: 22).fill()
      }
    }
  }
}
let bands = Bands(frame: NSRect(origin: .zero, size: screen.frame.size))
window.contentView = bands
window.orderFrontRegardless()
let start = ProcessInfo.processInfo.systemUptime
Timer.scheduledTimer(withTimeInterval: 1 / 75.0, repeats: true) { _ in
  let t = ProcessInfo.processInfo.systemUptime - start
  if t >= 22 { app.terminate(nil) }
  bands.phase = t * 3
  bands.needsDisplay = true
}
app.run()
