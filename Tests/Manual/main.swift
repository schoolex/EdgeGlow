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
glow.setMode(.colour)
run(0.4)
for index in [2, 6, 0] {
  glow.setColour(ColourPicker.presets[index].1)
  run(0.25)
  print("Preset", index, glow.last)
  precondition(glow.last.count == 5 && glow.last[4] == 92)
  if index == 2 { precondition(glow.last[1] > 150 && glow.last[3] == 0) }
  if index == 6 { precondition(glow.last[3] > 150 && glow.last[1] == 0) }
}
glow.setBrightness(0.35)
run(0.3)
precondition(glow.last[1] == 89)
precondition(glow.stream == nil && glow.manual && glow.failures == 0)
// Selecting a wave without a palette gives it two colours to blend.
glow.setPattern(.palette)
precondition(glow.palette.count == 2 && glow.palette[0] != glow.palette[1])
for tone in [Tone(hue: 0, saturation: 1), Tone(hue: 0.62, saturation: 0.4)] {
  let back = Tone(tone.rgb)
  precondition(abs(back.hue - tone.hue) < 0.001 && abs(back.saturation - tone.saturation) < 0.001)
}
for effect in Pattern.allCases {
  glow.setPattern(effect)
  run(0.5)
  let first = glow.last
  run(0.45)
  print(effect.title, glow.last.count / 5, "ranges")
  precondition(!first.isEmpty && first != glow.last && glow.failures == 0 && glow.stream == nil)
}
glow.setMode(.colour)
run(0.25)
precondition(glow.pattern == nil && glow.last.count == 5)
glow.setEnabled(false)
run(0.3)
glow.tick()
precondition(glow.status == "Off" && glow.strip.power.isOff && glow.target.isEmpty)
glow.setEnabled(true)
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
