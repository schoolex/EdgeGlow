import Cocoa

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.finishLaunching()
let glow = Glow()
glow.prefs.register(defaults: ["brightness": 0.65, "corner": 3])
glow.prefs.set(0.65, forKey: "brightness")
glow.prefs.set(false, forKey: "manual")
func run(_ t: Double) { RunLoop.main.run(until: Date().addingTimeInterval(t)) }
glow.prefs.removeObject(forKey: "pattern")
glow.prefs.removeObject(forKey: "palette")
glow.strip.connect()
run(0.5)
precondition(glow.strip.count == 92)
let item = NSMenuItem()
item.tag = 6
glow.choose(item)
run(0.4)
let picker = NSColorPanel.shared
let buttons = picker.accessoryView!.subviews.compactMap { $0 as? NSButton }
precondition(buttons.count == 8)
for index in [2, 6, 0] {
  buttons[index].performClick(nil)
  run(0.25)
  print("Preset", index, glow.last)
  precondition(glow.last.count == 5 && glow.last[4] == 92)
  if index == 2 { precondition(glow.last[1] > 150 && glow.last[3] == 0) }
  if index == 6 { precondition(glow.last[3] > 150 && glow.last[1] == 0) }
}
let slider = glow.panelSlider!
slider.doubleValue = 0.35
glow.adjust(slider)
run(0.3)
precondition(glow.last[1] == 89)
precondition(glow.stream == nil && glow.manual && glow.failures == 0)
if CommandLine.arguments.contains("--preview"), let v = picker.contentView {
  let b = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
  let ctx = NSGraphicsContext(bitmapImageRep: b)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = ctx
  (v.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    ? NSColor(white: 0.16, alpha: 1) : .white).setFill()
  v.bounds.fill()
  v.displayIgnoringOpacity(v.bounds, in: ctx)
  NSGraphicsContext.restoreGraphicsState()
  try! b.representation(using: .png, properties: [:])!.write(
    to: URL(fileURLWithPath: "/tmp/edge-panel.png"))
}
for index in [2, 6] {
  buttons[index].performClick(nil)
  item.tag = 35
  glow.choose(item)
}
precondition(glow.palette.count == 2)
for effect in Pattern.allCases {
  item.tag = effect.rawValue
  glow.choose(item)
  run(0.5)
  let first = glow.last
  run(0.45)
  print(effect.title, glow.last.count / 5, "ranges")
  precondition(!first.isEmpty && first != glow.last && glow.failures == 0 && glow.stream == nil)
}
item.tag = 6
glow.choose(item)
run(0.25)
precondition(glow.pattern == nil && glow.last.count == 5)
item.tag = 0
glow.choose(item)
run(0.3)
glow.tick()
precondition(glow.status == "Off" && glow.strip.power.isOff && glow.target.isEmpty)
glow.choose(item)
run(0.3)
precondition(glow.enabled && !glow.strip.power.isOff && glow.last.count == 5)
func expectOff(_ off: Bool) {
  run(0.3)
  glow.tick()
  run(0.2)
  precondition(glow.enabled && glow.strip.power.isOff == off && glow.last.isEmpty == off)
}
glow.displaysAsleep = { false }
glow.tick()
glow.sleepNow()
expectOff(true)
glow.wake()
expectOff(false)
glow.displaysAsleep = { true }  // No sleep notification arrives.
glow.tick()
expectOff(true)
glow.wake()  // The Mac wakes while its displays stay dark.
expectOff(true)
glow.displaysAsleep = { false }
glow.tick()
expectOff(false)
glow.systemSleep()
expectOff(true)
glow.wake()
expectOff(false)
glow.enabled = false
glow.stop()
glow.strip.drain()
print("Manual test passed")
