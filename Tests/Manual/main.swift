import Cocoa

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.finishLaunching()
let glow = Glow()
glow.displaysAsleep = { false }
glow.prefs.removeObject(forKey: "offWith")
glow.prefs.removeObject(forKey: "schedules")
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
// Later wake notifications and displays reconnecting leave steady lights and patterns alone.
for pattern in [nil, Pattern.rainbow] {
  if let pattern { glow.setPattern(pattern) }
  glow.sleepNow()
  expectOff(true)
  glow.wake()
  expectOff(false)
  let generation = glow.generation
  for _ in 0..<4 {
    glow.wake()
    glow.displaysChanged()
    precondition(!glow.last.isEmpty)
    run(0.1)
  }
  precondition(glow.generation == generation && !glow.strip.power.isOff)
}
// Screen Sync keeps its colours while capture restarts, but not for long.
glow.stop()
glow.choose(.screen)
glow.layout = Layout(count: 92, three: false)
glow.accept(Array(repeating: 90, count: 276))
run(0.2)
precondition(!glow.last.isEmpty)
for _ in 0..<4 {
  glow.hold()
  run(0.1)
  precondition(glow.last.count == 5 && glow.holdUntil != nil && !glow.strip.power.isOff)
}
glow.accept(Array(repeating: 120, count: 276))
precondition(glow.holdUntil == nil)
glow.hold()
glow.holdUntil = glow.now
glow.tick()
precondition(glow.last.isEmpty && glow.target.isEmpty && glow.holdUntil == nil)
glow.accept(Array(repeating: 90, count: 276))
glow.sleepNow()  // Sleeping still turns held lights off.
precondition(glow.target.isEmpty && glow.strip.power.isOff)
glow.wake()
glow.setMode(.colour)
// One monitor going off, and lights that ignore the displays.
glow.setEnabled(true)
var lit = true
glow.screenLit = { _ in lit }
glow.setOffWith("Monitor")
expectOff(false)
lit = false
expectOff(true)
lit = true
expectOff(false)
glow.setOffWith("")
glow.displaysAsleep = { true }
glow.screensSlept()
expectOff(false)
glow.systemSleep()
expectOff(true)
glow.wake()
expectOff(false)
glow.setOffWith(nil)
expectOff(true)
glow.displaysAsleep = { false }
expectOff(false)

// Schedules, with a clock the test controls.
let midnight = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 2))!
func clock(_ hour: Double) {
  glow.date = { midnight.addingTimeInterval(hour * 3600) }
  glow.tick()
  run(0.3)
}
glow.setMode(.colour)
glow.scheduleChecked = midnight.addingTimeInterval(7 * 3600)
glow.setSchedules([
  Schedule(
    minutes: 480, action: .on, look: .colour, colour: [0, 1, 0], brightness: 0.5),
  Schedule(minutes: 1260, action: .adjust, brightness: 0.2),
  Schedule(minutes: 1320, action: .off),
])
clock(7.9)
precondition(glow.last[3] > 0)
clock(8)
precondition(glow.last == [1, 0, 128, 0, 92])
clock(21)
precondition(glow.last == [1, 0, 51, 0, 92])
clock(22)
precondition(!glow.enabled && glow.strip.power.isOff)
glow.enabled = true  // As after relaunching, when the lights start on.
glow.prefs.set(true, forKey: "scheduledOff")
glow.resumeSchedules()
precondition(!glow.enabled)
glow.setEnabled(true)  // Turning them on by hand lasts until the next scheduled time.
clock(23)
precondition(glow.enabled && !glow.prefs.bool(forKey: "scheduledOff"))
glow.setEnabled(false)
clock(24 + 21.5)  // Asleep through the morning and evening changes.
precondition(glow.enabled && glow.last == [1, 0, 51, 0, 92])
glow.setEnabled(false)
clock(48 + 7)
clock(48 + 21.0)
precondition(glow.enabled)
glow.setEnabled(false)
clock(48 + 21.5)
glow.setSchedules(Array(glow.schedules[1...1]))
clock(72 + 21)  // An adjustment leaves the lights off.
precondition(!glow.enabled && Glow.savedSchedules(glow.prefs) == glow.schedules)
glow.setSchedules([])
glow.enabled = false
glow.stop()
glow.strip.drain()
print("Manual test passed")
