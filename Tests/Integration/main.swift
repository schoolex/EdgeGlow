import Cocoa

let app = NSApplication.shared
let glow = Glow()
glow.prefs.register(defaults: ["brightness": 0.65, "corner": 3])
glow.strip.connect()
func run(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
run(0.6)
precondition(glow.strip.count == 92)
for detailed in [false, true] {
  let start = glow.now
  let before = glow.writes.count
  var pixels = [UInt8](repeating: 0, count: 192 * 108 * 4)
  for frame in 0..<225 {
    for i in 0..<(192 * 108) {
      pixels[i * 4] = UInt8((frame + (detailed ? i % 192 : 0)) % 96)
      pixels[i * 4 + 1] = UInt8(detailed ? (i / 192) % 96 : 10)
      pixels[i * 4 + 2] = 12
    }
    glow.accept(glow.layout.sample(pixels, 768))
    run(max(0, start + Double(frame + 1) / 75 - glow.now))
  }
  let rate = Double(glow.writes.count - before) / (glow.now - start)
  print(detailed ? "Gradient" : "Solid", rate, "writes/s", glow.last.count / 5, "ranges")
  precondition(rate <= 60.5 && rate > 24 && glow.failures == 0)
}
run(0.25)
let writes = glow.writes.count
glow.output()
run(0.05)
precondition(glow.writes.count == writes)
run(1.1)
glow.output()
run(0.1)
precondition(glow.writes.count == writes + 1)
glow.accept(Array(repeating: 5, count: 276))
run(0.002)
glow.stop()
run(0.15)
precondition(glow.last.isEmpty && !glow.sending && glow.pending == nil)
glow.strip.drain()
print("Static refresh, cancellation and shutdown passed")
var cancelled = false
Task { @MainActor in
  let active = await glow.startIfCurrent(
    glow.generation, start: { glow.stop() }, cancel: { cancelled = true })
  precondition(!active)
}
run(0.2)
precondition(cancelled)
glow.strip.drain()
print("Cancelled capture startup passed")
