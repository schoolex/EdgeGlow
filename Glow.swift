import Cocoa
import ScreenCaptureKit
import ServiceManagement
import SwiftUI

class Glow: NSObject, NSApplicationDelegate, ObservableObject, SCStreamOutput, SCStreamDelegate {
  let strip = Strip()
  let bar = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let prefs = UserDefaults.standard
  let popover = NSPopover()
  var stream: SCStream?
  var generation = 0
  var status = "Connecting…" {
    didSet { if status != oldValue { NSLog("EdgeGlow status %@", status) } }
  }
  var enabled = true
  var shownCount = 0
  // Sleep notifications act immediately; polling the displays covers any that are missed.
  var sleepNotified = false
  var screensDark = false
  var sleeping: Bool { sleepNotified || screensDark }
  var displaysAsleep: () -> Bool = {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16)
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return false }
    return ids.prefix(Int(count)).allSatisfy { CGDisplayIsAsleep($0) != 0 }
  }
  var layout = Layout(count: 92, three: false)
  var sending = false
  var clock = FrameClock()
  var pending: DispatchWorkItem?
  var transitionStart = 0.0
  var dirty = false
  var lastSuccess = 0.0
  var activity: NSObjectProtocol?
  var termination: DispatchSourceSignal?
  var now: Double { ProcessInfo.processInfo.systemUptime }
  var measuredSince = ProcessInfo.processInfo.systemUptime
  var captured = 0
  var failures = 0
  var writes = [Double]()
  func report() {
    let seconds = now - measuredSince
    guard seconds >= 10 else { return }
    let p95 = writes.isEmpty ? 0 : writes.sorted()[Int(Double(writes.count - 1) * 0.95)]
    NSLog(
      "EdgeGlow capture %.1f fps, USB %.1f fps, p95 %.1f ms, failed frames %d",
      Double(captured) / seconds, Double(writes.count) / seconds, p95 * 1000, failures)
    captured = 0
    failures = 0
    writes = []
    measuredSince = now
  }
  var target = [Double]()
  var previous = [Double]()
  var last = [UInt8]()
  var timer: Timer?
  var selected: NSScreen? {
    let screens = NSScreen.screens
    if let name = prefs.string(forKey: "screen") {
      return screens.first { $0.localizedName == name }
    }
    return screens.first
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    let login = SMAppService.mainApp
    if CommandLine.arguments.contains("--enable-login"), login.status != .enabled {
      do { try login.register() } catch {
        NSLog("EdgeGlow login registration failed: %@", error.localizedDescription)
      }
    }
    NSLog(
      "EdgeGlow login enabled: %@ (status %ld)", login.status == .enabled ? "yes" : "no",
      login.status.rawValue)
    prefs.register(defaults: ["brightness": 0.65, "corner": 3, "speed": 1])
    installPanel()
    let center = NSWorkspace.shared.notificationCenter
    center.addObserver(
      self, selector: #selector(sleepNow), name: NSWorkspace.screensDidSleepNotification,
      object: nil)
    center.addObserver(
      self, selector: #selector(wake), name: NSWorkspace.screensDidWakeNotification, object: nil)
    center.addObserver(
      self, selector: #selector(systemSleep), name: NSWorkspace.willSleepNotification, object: nil)
    center.addObserver(
      self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(restart), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in self.tick() }
    signal(SIGTERM, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
    source.setEventHandler { NSApp.terminate(nil) }
    termination = source
    source.resume()
    tick()
    if !manual && !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
  }
  var pattern: Pattern? { Pattern(rawValue: prefs.integer(forKey: "pattern")) }
  var phase = 0.0
  var palette: [[Double]] { prefs.array(forKey: "palette") as? [[Double]] ?? [] }
  var baseRGB: [Double] {
    let c = fixedColor
    return [c.redComponent * 255, c.greenComponent * 255, c.blueComponent * 255]
  }
  var manual: Bool { prefs.bool(forKey: "manual") }
  var fixedColor: NSColor {
    let rgb = prefs.array(forKey: "rgb") as? [Double] ?? [1, 0.68, 0.36]
    return NSColor(srgbRed: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1)
  }

  func displayColor() {
    guard enabled, manual, !sleeping, (10...254).contains(strip.count) else { return }
    if layout.count != strip.count {
      layout = Layout(count: strip.count, three: false)
      previous = []
    }
    let c = fixedColor
    let rgb: [Double] = [c.redComponent * 255, c.greenComponent * 255, c.blueComponent * 255]
    accept(Array(repeating: rgb, count: strip.count).flatMap { $0 })
  }

  @objc func colourChanged(_ sender: NSColorPanel) {
    guard let c = sender.color.usingColorSpace(.sRGB) else { return }
    setColour([c.redComponent, c.greenComponent, c.blueComponent])
  }

  func showColourPanel() {
    let panel = NSColorPanel.shared
    panel.showsAlpha = false
    panel.isContinuous = true
    panel.title = "EdgeGlow Colour"
    panel.mode = .wheel
    panel.setTarget(nil)
    panel.color = fixedColor
    panel.setTarget(self)
    panel.setAction(#selector(colourChanged(_:)))
    NSApp.activate(ignoringOtherApps: true)
    panel.makeKeyAndOrderFront(nil)
  }

  // MARK: Actions

  // Tells the panel and the menu bar icon that something they show has changed.
  func changed() {
    shownCount = strip.count
    objectWillChange.send()
    updateIcon()
  }

  func setEnabled(_ on: Bool) {
    guard on != enabled else { return }
    enabled = on
    if !on { NSColorPanel.shared.orderOut(nil) }
    restart()
  }

  var mode: Mode { !manual ? .screen : pattern == nil ? .colour : .pattern }

  func setMode(_ mode: Mode) {
    if mode == .pattern {
      setPattern(Pattern(rawValue: prefs.integer(forKey: "lastPattern")) ?? .rainbow)
      return
    }
    if mode != .colour { NSColorPanel.shared.orderOut(nil) }
    prefs.removeObject(forKey: "pattern")
    prefs.set(mode == .colour, forKey: "manual")
    enabled = true
    restart()
    if mode == .screen && !CGPreflightScreenCaptureAccess() {
      _ = CGRequestScreenCaptureAccess()
    }
  }

  func setPattern(_ pattern: Pattern) {
    if pattern == .palette { prefs.set(wavePalette, forKey: "palette") }
    prefs.set(pattern.rawValue, forKey: "pattern")
    prefs.set(pattern.rawValue, forKey: "lastPattern")
    prefs.set(true, forKey: "manual")
    enabled = true
    restart()
  }

  // Components run from 0 to 1.
  func setColour(_ rgb: [Double]) {
    prefs.set(rgb, forKey: "rgb")
    if pattern == nil { displayColor() }
    changed()
  }

  // A wave needs two colours, so start from the current one and its opposite.
  var wavePalette: [[Double]] {
    guard palette.count < 2 else { return palette }
    let first = palette.first ?? baseRGB
    let tone = Tone(first.map { $0 / 255 })
    let second = Tone(hue: (tone.hue + 0.5).truncatingRemainder(dividingBy: 1), saturation: 1)
    return [first, second.rgb.map { $0 * 255 }]
  }

  // Components run from 0 to 255.
  func setPalette(_ colours: [[Double]]) {
    prefs.set(Array(colours.prefix(8)), forKey: "palette")
    changed()
  }

  func setBrightness(_ value: Double) { apply(value, "brightness") }

  // Saves a setting that takes effect on the next frame.
  func apply(_ value: Any, _ key: String) {
    prefs.set(value, forKey: key)
    output()
    changed()
  }

  func setThreeSides(_ three: Bool) {
    prefs.set(three, forKey: "three")
    restart()
  }

  func setScreen(_ name: String) {
    prefs.set(name, forKey: "screen")
    restart()
  }

  func setLogin(_ on: Bool) {
    let login = SMAppService.mainApp
    do {
      if !on {
        try login.unregister()
      } else if login.status == .requiresApproval {
        SMAppService.openSystemSettingsLoginItems()
      } else {
        try login.register()
      }
    } catch { NSAlert(error: error).runModal() }
    changed()
  }

  func openScreenSettings() {
    NSWorkspace.shared.open(
      URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
  }
  @MainActor
  func startIfCurrent(
    _ token: Int, start: () async throws -> Void,
    cancel: () async -> Void
  ) async rethrows -> Bool {
    guard token == generation else { return false }
    try await start()
    guard token == generation else {
      await cancel()
      return false
    }
    return true
  }
  func stop() {
    generation += 1
    stream?.stopCapture(completionHandler: nil)
    stream = nil
    target = []
    previous = []
    last = []
    pending?.cancel()
    pending = nil
    clock = FrameClock()
    dirty = false
    if let activity {
      ProcessInfo.processInfo.endActivity(activity)
      self.activity = nil
    }
    sending = false
    if !enabled || sleeping {
      strip.off()
    } else if strip.count > 0 {
      strip.blank()
      clock.lastStart = now
    }
  }
  func applicationWillTerminate(_ notification: Notification) {
    enabled = false
    stop()
    strip.drain()
  }
  @objc func sleepNow() {
    sleepNotified = true
    restart()
  }
  @objc func systemSleep() {
    sleepNow()
    strip.drain()  // Finish the power-off before macOS suspends USB.
  }
  @objc func wake() {
    sleepNotified = false
    restart()
  }
  @objc func restart() {
    stop()
    status = "Restarting…"
    tick()
  }
  func tick() {
    let dark = displaysAsleep()
    if dark != screensDark {
      screensDark = dark
      if !dark { sleepNotified = false }
      stop()
    }
    let old = status
    strip.connect()
    if stream != nil || (manual && enabled && !sleeping) {
      report()
      if now - lastSuccess >= 1 { output() }
    }
    if !enabled || sleeping {
      strip.off()  // Retries after a failed write or a reconnection.
      if strip.power.isOff {
        status = "Off"
      } else if strip.device == nil {
        status = "Off · strip disconnected"
      } else {
        status = strip.unresponsive ? "Not responding · replug strip" : "Turning off…"
      }
    } else if strip.unresponsive && strip.count == 0 {
      status = "Not responding · replug strip"
    } else if !(10...254).contains(strip.count) {
      status = "Check USB or quit SyncLight"
    } else if manual {
      status = pattern?.title ?? "Manual colour"
      if pattern != nil && activity == nil {
        activity = ProcessInfo.processInfo.beginActivity(
          options: [.userInitiatedAllowingIdleSystemSleep], reason: "Animating light strip")
      }
      if target.isEmpty { displayColor() }
      if old != status || strip.count != shownCount { changed() }
      return
    } else if !CGPreflightScreenCaptureAccess() {
      status = "Needs screen access"
    } else if let id = selected?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]
      as? UInt32
    {
      if stream == nil && status != "Starting…" {
        status = "Starting…"
        let token = generation
        Task { @MainActor in
          do {
            let content = try await SCShareableContent.excludingDesktopWindows(
              false, onScreenWindowsOnly: true)
            guard token == generation else { return }
            guard let display = content.displays.first(where: { $0.displayID == id }) else {
              self.status = "Display unavailable"
              self.changed()
              return
            }
            let cfg = SCStreamConfiguration()
            cfg.width = 192
            cfg.height = 108
            cfg.pixelFormat = kCVPixelFormatType_32BGRA
            cfg.minimumFrameInterval = .zero
            cfg.showsCursor = false
            let s = SCStream(
              filter: SCContentFilter(display: display, excludingWindows: []), configuration: cfg,
              delegate: self)
            try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
            self.stream = s
            guard
              try await self.startIfCurrent(
                token, start: { try await s.startCapture() },
                cancel: { try? await s.stopCapture() })
            else { return }
            self.activity = ProcessInfo.processInfo.beginActivity(
              options: [.userInitiatedAllowingIdleSystemSleep],
              reason: "Synchronising display colours")
            self.measuredSince = self.now
            self.captured = 0
            self.writes = []
            self.failures = 0
            self.status = "Syncing"
            self.changed()
          } catch {
            if token == generation {
              self.stop()
              self.status = "Capture failed"
              self.changed()
            }
          }
        }
      }
      if old != status || strip.count != shownCount { changed() }
      return
    } else {
      status = "Display disconnected"
    }
    if stream != nil || !target.isEmpty || old == "Starting…" { stop() }
    if old != status || strip.count != shownCount { changed() }
  }
  func stream(_ stream: SCStream, didStopWithError error: Error) {
    DispatchQueue.main.async {
      if self.stream === stream {
        self.stop()
        self.status = "Retrying…"
        self.changed()
      }
    }
  }
  func stream(
    _ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType
  ) {
    guard stream === self.stream, let b = buffer.imageBuffer, CVPixelBufferGetWidth(b) == 192,
      CVPixelBufferGetHeight(b) == 108
    else { return }
    CVPixelBufferLockBaseAddress(b, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
    guard let ptr = CVPixelBufferGetBaseAddress(b) else { return }
    guard (10...254).contains(strip.count) else { return }
    if layout.count != strip.count || layout.three != prefs.bool(forKey: "three") {
      layout = Layout(count: strip.count, three: prefs.bool(forKey: "three"))
      previous = []
    }
    let rgb = layout.sample(ptr.assumingMemoryBound(to: UInt8.self), CVPixelBufferGetBytesPerRow(b))
    accept(rgb)
  }

  func accept(_ rgb: [Double]) {
    captured += 1
    if rgb != target {
      if previous == target { transitionStart = now - FrameClock.interval }
      target = rgb
      output()
    }
  }

  // Coalesce new captures and settings changes into one scheduled write.
  func output() {
    dirty = true
    schedule()
  }

  var outputInterval: Double { pattern == nil ? FrameClock.interval : 1.0 / 30 }
  func schedule() {
    guard !sending, pending == nil, !target.isEmpty, dirty || previous != target else { return }
    let token = generation
    let work = DispatchWorkItem { [weak self] in
      guard let self, token == self.generation else { return }
      self.pending = nil
      self.flush()
    }
    pending = work
    DispatchQueue.main.asyncAfter(
      deadline: .now() + clock.delay(at: now, interval: outputInterval), execute: work)
  }

  func flush() {
    guard !sending, !target.isEmpty, strip.count == layout.count, let device = strip.device else {
      return
    }
    let start = now
    guard clock.delay(at: start, interval: outputInterval) == 0 else {
      schedule()
      return
    }
    dirty = false
    let dt = min(clock.advance(at: start), start - transitionStart)
    if let pattern, manual {
      let period = [12.0, 6.0, 2.5][prefs.integer(forKey: "speed")]
      phase = (phase + (prefs.bool(forKey: "backwards") ? -dt : dt) / period).truncatingRemainder(
        dividingBy: 1)
      target = pattern.colors(count: layout.count, phase: phase, base: baseRGB, palette: palette)
      dirty = true
    }
    previous = blend(previous, target, elapsed: dt)
    let data: [UInt8]
    if let pattern, pattern != .breathe {
      data = patternRanges(
        previous, brightness: prefs.double(forKey: "brightness"),
        reverse: prefs.bool(forKey: "reverse"))
    } else {
      data = layout.ranges(
        previous, corner: prefs.integer(forKey: "corner"), reverse: prefs.bool(forKey: "reverse"),
        brightness: prefs.double(forKey: "brightness"))
    }
    guard data != last || start - lastSuccess >= 1 else {
      schedule()
      return
    }
    sending = true
    if strip.power.needsWake { strip.blank() }
    let token = generation
    strip.seq = strip.seq % 254 + 1
    let packet = screenPacket(data, sequence: strip.seq)
    strip.writer.async {
      let begin = ProcessInfo.processInfo.systemUptime
      let ok = transmit(device, packet)
      let duration = ProcessInfo.processInfo.systemUptime - begin
      DispatchQueue.main.async {
        guard token == self.generation else { return }
        self.sending = false
        if ok {
          self.last = data
          self.lastSuccess = self.now
          self.writes.append(duration)
          self.schedule()
        } else {
          self.failures += 1
          self.stop()
          self.strip.count = 0
          self.status = "USB busy"
          self.changed()
        }
      }
    }
  }
}
