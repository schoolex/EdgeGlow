import Cocoa
import ServiceManagement
import SwiftUI

enum Mode: String, CaseIterable {
  case screen = "Screen"
  case colour = "Colour"
  case pattern = "Pattern"
}

// Hue and saturation. Brightness has its own control.
struct Tone: Equatable {
  var hue: Double
  var saturation: Double

  init(hue: Double, saturation: Double) {
    self.hue = hue
    self.saturation = saturation
  }
  init(_ rgb: [Double]) {
    let c = NSColor(srgbRed: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1)
    hue = c.hueComponent < 0.9995 ? Double(c.hueComponent) : 0  // Red can read as 1.
    saturation = Double(c.saturationComponent)
  }
  var rgb: [Double] {
    [5.0, 3.0, 1.0].map { n in
      let k = (n + hue * 6).truncatingRemainder(dividingBy: 6)
      return 1 - saturation * max(0, min(k, 4 - k, 1))
    }
  }
}

struct Notice {
  let title: String
  let help: String
  var button: (String, () -> Void)?
}

// MARK: Menu bar

extension Glow: NSPopoverDelegate {
  func installPanel() {
    popover.behavior = .transient
    popover.delegate = self
    bar.button?.target = self
    bar.button?.action = #selector(clicked(_:))
    bar.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    updateIcon()
  }

  @objc func clicked(_ sender: NSStatusBarButton) {
    let event = NSApp.currentEvent
    if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
      let menu = NSMenu()
      menu.addItem(
        withTitle: enabled ? "Turn Off Lights" : "Turn On Lights", action: #selector(toggleLights),
        keyEquivalent: ""
      ).target = self
      menu.addItem(.separator())
      menu.addItem(
        withTitle: "Quit EdgeGlow", action: #selector(NSApplication.terminate(_:)),
        keyEquivalent: "")
      menu.popUp(
        positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 5), in: sender)
    } else if popover.isShown {
      popover.performClose(nil)
    } else {
      let host = NSHostingController(rootView: Panel(glow: self))
      host.sizingOptions = .preferredContentSize
      popover.contentViewController = host
      NSApp.activate(ignoringOtherApps: true)
      popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
      popover.contentViewController?.view.window?.makeKey()
      changed()  // Starts the live preview now that the panel is open.
    }
  }

  // Free the preview as soon as the panel closes.
  func popoverDidClose(_ notification: Notification) { popover.contentViewController = nil }

  @objc func toggleLights() { setEnabled(!enabled) }

  func updateIcon() {
    guard let button = bar.button else { return }
    let name = notice == nil ? "light.strip.2" : "exclamationmark.triangle"
    if name != iconName {  // A new image redraws the menu bar on every display.
      iconName = name
      button.image =
        NSImage(systemSymbolName: name, accessibilityDescription: "EdgeGlow")
        ?? NSImage(systemSymbolName: "sun.max", accessibilityDescription: "EdgeGlow")
    }
    button.appearsDisabled = !enabled
    button.toolTip = "EdgeGlow: \(notice?.title ?? headline)"
  }

  // MARK: Wording

  var headline: String {
    guard enabled else { return status == "Turning off…" ? "Turning off…" : "Lights off" }
    if sleeping {
      if let name = offWith, name != "" { return "Lights off while \(name) is off" }
      return "Lights off while the display sleeps"
    }
    switch status {
    case "Syncing": return "Matching your screen"
    case "Manual colour": return "Steady colour"
    case "Connecting…", "Restarting…", "Starting…", "Retrying…": return "Starting…"
    default: return pattern != nil && status == pattern?.title ? status : "Lights paused"
    }
  }

  var notice: Notice? {
    switch status {
    case "Needs screen access":
      return Notice(
        title: "Allow screen recording",
        help: "EdgeGlow reads the colours at your screen’s edges. Nothing is saved or sent.",
        button: ("Open System Settings", openScreenSettings))
    case "Check USB or quit SyncLight":
      return Notice(
        title: strip.device == nil ? "No light strip found" : "The strip isn’t answering",
        help: "Plug the strip into a USB data port. If the SyncLight app is open, quit it.")
    case "Not responding · replug strip":
      return Notice(
        title: "The strip stopped responding",
        help: "Unplug it, wait a few seconds, then plug it back in.")
    case "Off · strip disconnected":
      return enabled
        ? nil
        : Notice(
          title: "Strip disconnected", help: "It will be turned off when you plug it back in.")
    case "Display disconnected", "Display unavailable":
      return Notice(
        title: "Display not connected",
        help: NSScreen.screens.count > 1
          ? "Reconnect it, or choose another display below."
          : "Reconnect it, or follow the display you’re using.",
        button: NSScreen.main.map { main in
          ("Use \(main.localizedName)", { self.setScreen(main.localizedName) })
        })
    case "Capture failed":
      return Notice(
        title: "Couldn’t read the screen", help: "Screen capture stopped before it started.",
        button: ("Try Again", restart))
    case "USB busy":
      return Notice(
        title: "The strip is busy",
        help: "Another app may be controlling it. Quit SyncLight if it’s open.")
    default: return nil
    }
  }
}

// MARK: Panel

struct Panel: View {
  enum Page { case main, setup, schedule }
  @ObservedObject var glow: Glow
  @State var page = Page.main
  @State var stop = 0

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      switch page {
      case .main: main
      case .setup: SetupPage(glow: glow) { page = .main }
      case .schedule: SchedulePage(glow: glow) { page = .main }
      }
    }
    .padding(12)
    .frame(width: 320)
    .fixedSize(horizontal: false, vertical: true)
    .background {
      Button("Close") { glow.popover.performClose(nil) }
        .keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
    }
  }

  @ViewBuilder var main: some View {
    HStack {
      VStack(alignment: .leading, spacing: 1) {
        Text("EdgeGlow").font(.headline)
        Text(glow.headline).font(.callout).foregroundStyle(.secondary)
      }
      Spacer()
      Toggle("Lights", isOn: Binding(get: { glow.enabled }, set: glow.setEnabled))
        .toggleStyle(.switch).labelsHidden().help(glow.enabled ? "Turn off" : "Turn on")
    }

    MonitorPreview(glow: glow)

    if let notice = glow.notice { NoticeRow(notice: notice) }

    // Choosing a mode also turns the lights on, so this stays available when they are off.
    ModePicker(mode: glow.mode, change: glow.setMode)

    Group {
      switch glow.mode {
      case .screen: screen
      case .colour: ColourPicker(rgb: glow.rgb, change: glow.setColour, more: glow.showColourPanel)
      case .pattern: patterns
      }
      BrightnessSlider(value: glow.prefs.double(forKey: "brightness"), change: glow.setBrightness)
    }
    .disabled(!glow.enabled)
    .opacity(glow.enabled ? 1 : 0.45)

    Divider()
    if let upcoming = glow.upcoming {
      Label(upcoming, systemImage: "clock").font(.callout).foregroundStyle(.secondary)
    }
    HStack(spacing: 14) {
      Button("Schedule…") { page = .schedule }
      Button("Strip Setup…") { page = .setup }
      Spacer()
      Button("Quit") { NSApp.terminate(nil) }
    }
    .buttonStyle(.borderless)
  }

  @ViewBuilder var screen: some View {
    if NSScreen.screens.count > 1 {
      Row("Display") {
        Picker(
          "Display",
          selection: Binding(get: { glow.selected?.localizedName ?? "" }, set: glow.setScreen)
        ) {
          if glow.selected == nil { Text("Not connected").tag("") }
          ForEach(NSScreen.screens.map(\.localizedName), id: \.self) { Text($0).tag($0) }
        }
        .labelsHidden().fixedSize()
      }
    }
  }

  @ViewBuilder var patterns: some View {
    let current = glow.pattern ?? .rainbow
    LazyVGrid(columns: [GridItem(spacing: 8), GridItem()], spacing: 8) {
      ForEach(Pattern.allCases, id: \.self) { p in
        PatternButton(glow: glow, pattern: p, selected: p == current)
      }
    }
    if current == .palette {
      WaveEditor(glow: glow, stop: $stop)
    } else if current != .rainbow {
      ColourPicker(rgb: glow.rgb, change: glow.setColour, more: glow.showColourPanel)
    }
    SpeedSlider(value: glow.prefs.double(forKey: "speed")) { glow.apply($0, "speed") }
    // Breathe lights the whole strip at once, so it has no direction.
    if current != .breathe {
      Row("Reverse direction") {
        Toggle(
          "Reverse direction",
          isOn: Binding(
            get: { glow.prefs.bool(forKey: "backwards") }, set: { glow.apply($0, "backwards") })
        )
        .toggleStyle(.switch).controlSize(.small).labelsHidden()
      }
    }
  }
}

extension Glow {
  var rgb: [Double] { baseRGB.map { $0 / 255 } }
}

struct BrightnessSlider: View {
  let value: Double
  let change: (Double) -> Void

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "sun.min").foregroundStyle(.secondary).accessibilityHidden(true)
      Slider(value: Binding(get: { value }, set: change), in: 0.01...1) { Text("Brightness") }
        .labelsHidden()
      Image(systemName: "sun.max").foregroundStyle(.secondary).accessibilityHidden(true)
      Text(value, format: .percent.precision(.fractionLength(0)))
        .monospacedDigit().foregroundStyle(.secondary).frame(width: 38, alignment: .trailing)
    }
    .help("Brightness")
  }
}

struct SpeedSlider: View {
  let value: Double
  let change: (Double) -> Void

  var body: some View {
    let cycle = String(format: "%.1f s", cycleSeconds(speed: value))
    HStack(spacing: 8) {
      Text("Slow").foregroundStyle(.secondary).accessibilityHidden(true)
      Slider(value: Binding(get: { value }, set: change), in: 0...2) { Text("Speed") }
        .labelsHidden().accessibilityValue("\(cycle) per cycle")
      Text("Fast").foregroundStyle(.secondary).accessibilityHidden(true)
      Text(cycle)
        .monospacedDigit().foregroundStyle(.secondary).frame(width: 42, alignment: .trailing)
    }
    .help("Speed: seconds per cycle")
  }
}

// A label on the left with its control aligned to the right edge.
struct Row<Control: View>: View {
  let title: String
  @ViewBuilder let control: Control
  init(_ title: String, @ViewBuilder control: () -> Control) {
    self.title = title
    self.control = control()
  }
  var body: some View {
    HStack {
      Text(title).accessibilityHidden(true)
      Spacer(minLength: 8)
      control
    }
  }
}

// SwiftUI's segmented picker cannot fill its width on macOS 14.
struct ModePicker: NSViewRepresentable {
  let mode: Mode
  let change: (Mode) -> Void

  final class Target: NSObject {
    var change: (Mode) -> Void = { _ in }
    @objc func pick(_ sender: NSSegmentedControl) { change(Mode.allCases[sender.selectedSegment]) }
  }
  func makeCoordinator() -> Target { Target() }
  func makeNSView(context: Context) -> NSSegmentedControl {
    let control = NSSegmentedControl(
      labels: Mode.allCases.map(\.rawValue), trackingMode: .selectOne, target: context.coordinator,
      action: #selector(Target.pick(_:)))
    control.segmentDistribution = .fillEqually
    control.setContentHuggingPriority(.defaultLow, for: .horizontal)
    control.setAccessibilityLabel("Mode")
    return control
  }
  func updateNSView(_ control: NSSegmentedControl, context: Context) {
    context.coordinator.change = change
    control.selectedSegment = Mode.allCases.firstIndex(of: mode) ?? 0
  }
}

struct NoticeRow: View {
  let notice: Notice
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(notice.title).fontWeight(.semibold)
        Text(notice.help).font(.callout).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        if let (title, action) = notice.button {
          Button(title, action: action).padding(.top, 4)
        }
      }
    }
  }
}

struct PatternButton: View {
  let glow: Glow
  let pattern: Pattern
  let selected: Bool
  @State var hovering = false

  var body: some View {
    Button {
      glow.setPattern(pattern)
    } label: {
      VStack(alignment: .leading, spacing: 5) {
        PatternSwatch(
          pattern: pattern, base: glow.baseRGB, palette: glow.wavePalette
        ).frame(height: 22)
        Text(pattern.title).fontWeight(selected ? .semibold : .regular)
      }
      .padding(6)
      .background(
        Color.primary.opacity(selected ? 0.1 : hovering ? 0.05 : 0),
        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

// MARK: Colour

struct Swatch: View {
  let name: String
  let rgb: [Double]
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Circle()
        .fill(Color(.sRGB, red: rgb[0], green: rgb[1], blue: rgb[2]))
        .overlay { Circle().strokeBorder(Color.primary.opacity(0.2)) }
        .padding(3)
        .overlay {
          if selected { Circle().strokeBorder(Color.primary, lineWidth: 2) }
        }
        .frame(width: 30, height: 30)
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .help(name)
    .accessibilityLabel(name)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

struct ColourPicker: View {
  static let presets: [(String, [Double])] = [
    ("Warm white", [1, 0.68, 0.36]), ("White", [1, 1, 1]), ("Red", [1, 0, 0]),
    ("Orange", [1, 0.5, 0]), ("Green", [0, 1, 0]), ("Cyan", [0, 1, 1]), ("Blue", [0, 0, 1]),
    ("Pink", [1, 0, 1]),
  ]
  let rgb: [Double]
  let change: ([Double]) -> Void
  var more: (() -> Void)?

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ColourField(rgb: rgb, change: change)
      HStack(spacing: 0) {
        ForEach(Self.presets, id: \.0) { name, value in
          Swatch(name: name, rgb: value, selected: close(value, rgb)) { change(value) }
          if name != "Pink" || more != nil { Spacer(minLength: 0) }
        }
        if let more {
          Button(action: more) {
            Image(systemName: "eyedropper").frame(width: 26, height: 30).contentShape(Rectangle())
          }
          .buttonStyle(.borderless)
          .help("Open the Mac colour picker").accessibilityLabel("Open the Mac colour picker")
        }
      }
    }
  }

  func close(_ a: [Double], _ b: [Double]) -> Bool {
    zip(a, b).allSatisfy { abs($0 - $1) < 0.004 }
  }
}

// Hue runs across, white rises from the bottom.
struct ColourField: View {
  let rgb: [Double]
  let change: ([Double]) -> Void
  // Hue is undefined for white, so remember where the pointer was.
  @State var held: Tone?
  @FocusState var focused: Bool

  var tone: Tone {
    if let held, zip(held.rgb, rgb).allSatisfy({ abs($0 - $1) < 0.004 }) { return held }
    return Tone(rgb)
  }

  var body: some View {
    GeometryReader { box in
      let size = box.size
      ZStack {
        LinearGradient(
          colors: (0...12).map {
            let c = Tone(hue: Double($0) / 12, saturation: 1).rgb
            return Color(.sRGB, red: c[0], green: c[1], blue: c[2])
          }, startPoint: .leading, endPoint: .trailing)
        LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom)
      }
      .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .strokeBorder(
            focused ? Color.accentColor : Color.primary.opacity(0.15), lineWidth: focused ? 3 : 1)
      }
      .overlay {
        Circle()
          .fill(Color(.sRGB, red: rgb[0], green: rgb[1], blue: rgb[2]))
          .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
          .frame(width: 22, height: 22)
          .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
          .position(
            x: 11 + tone.hue * (size.width - 22),
            y: 11 + (1 - tone.saturation) * (size.height - 22))
      }
      .contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 0).onChanged { drag in
          set(
            (drag.location.x - 11) / (size.width - 22),
            1 - (drag.location.y - 11) / (size.height - 22))
        })
    }
    .frame(height: 92)
    .focusable(interactions: .activate)
    .focused($focused)
    .focusEffectDisabled()
    .onMoveCommand { direction in
      switch direction {
      case .left: set(tone.hue - 0.02, tone.saturation)
      case .right: set(tone.hue + 0.02, tone.saturation)
      case .up: set(tone.hue, tone.saturation + 0.05)
      case .down: set(tone.hue, tone.saturation - 0.05)
      @unknown default: break
      }
    }
    .accessibilityElement()
    .accessibilityLabel("Colour")
    .accessibilityValue(
      "Hue \(Int(tone.hue * 360)) degrees, saturation \(Int(tone.saturation * 100)) percent"
    )
    .accessibilityAdjustableAction { direction in
      set(tone.hue + (direction == .increment ? 0.03 : -0.03), tone.saturation)
    }
  }

  func set(_ hue: Double, _ saturation: Double) {
    // Stop just short of 1, where hue wraps back to 0.
    let next = Tone(hue: min(0.999, max(0, hue)), saturation: min(1, max(0, saturation)))
    held = next
    change(next.rgb)
  }
}

// Pick a stop, then change its colour in place.
struct WaveEditor: View {
  @ObservedObject var glow: Glow
  @Binding var stop: Int

  var body: some View {
    let palette = glow.palette
    let index = min(stop, palette.count - 1)
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 2) {
        ForEach(palette.indices, id: \.self) { i in
          Swatch(
            name: "Wave colour \(i + 1)", rgb: palette[i].map { $0 / 255 }, selected: i == index
          ) { stop = i }
        }
        if palette.count < 8 {
          Button {
            let last = Tone((palette.last ?? glow.baseRGB).map { $0 / 255 })
            let next = Tone(
              hue: (last.hue + 0.15).truncatingRemainder(dividingBy: 1), saturation: 1)
            stop = palette.count
            glow.setPalette(palette + [next.rgb.map { $0 * 255 }])
          } label: {
            Image(systemName: "plus").frame(width: 26, height: 30).contentShape(Rectangle())
          }
          .buttonStyle(.borderless).help("Add a colour").accessibilityLabel("Add a colour")
        }
        Spacer(minLength: 0)
        Button {
          var next = palette
          next.remove(at: index)
          stop = max(0, index - 1)
          glow.setPalette(next)
        } label: {
          Image(systemName: "trash").frame(width: 24, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(palette.count <= 2)
        .help(palette.count <= 2 ? "A wave needs two colours" : "Remove this colour")
        .accessibilityLabel("Remove this colour")
      }
      if palette.indices.contains(index) {
        ColourField(rgb: palette[index].map { $0 / 255 }) { rgb in
          var next = palette
          next[index] = rgb.map { $0 * 255 }
          glow.setPalette(next)
        }
        .id(index)
      }
    }
  }
}

// MARK: Setup

struct SetupPage: View {
  @ObservedObject var glow: Glow
  let done: () -> Void

  var body: some View {
    let three = glow.prefs.bool(forKey: "three")
    let reverse = glow.prefs.bool(forKey: "reverse")
    HStack {
      VStack(alignment: .leading, spacing: 1) {
        Text("Strip Setup").font(.headline)
        Text(
          glow.strip.count > 0
            ? "\(glow.strip.inches)″ strip with \(glow.strip.count) LEDs" : "No strip connected"
        )
        .font(.callout).foregroundStyle(.secondary)
      }
      Spacer()
      Button("Done", action: done).keyboardShortcut(.defaultAction)
    }

    VStack(alignment: .leading, spacing: 8) {
      MonitorPreview(glow: glow, setup: true)
        .overlay { corners(three, reverse) }
      Text("Facing the screen, click the corner where the USB cable joins the strip.")
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    Row("Strip covers") {
      Picker("Strip covers", selection: Binding(get: { three }, set: glow.setThreeSides)) {
        Text("4 sides").tag(false)
        Text("3 sides").tag(true)
      }
      .pickerStyle(.segmented).labelsHidden().fixedSize()
    }
    .help("Choose 3 sides if there are no lights along the bottom")
    // With three sides, the starting corner already fixes the direction.
    if !three {
      Row("Direction from USB") {
        Picker(
          "Direction from USB",
          selection: Binding(get: { reverse }, set: { glow.apply($0, "reverse") })
        ) {
          Text("Clockwise").tag(false)
          Text("Counterclockwise").tag(true)
        }
        .labelsHidden().fixedSize()
      }
    }
    Divider()
    Row("Turn off when") {
      Picker("Turn off when", selection: Binding(get: { glow.offWith }, set: glow.setOffWith)) {
        Text("All displays are off").tag(String?.none)
        ForEach(displays, id: \.self) { Text("\($0) is off").tag(String?.some($0)) }
        Text("Never").tag(String?.some(""))
      }
      .labelsHidden().frame(maxWidth: 200, alignment: .trailing)
    }
    .help("Screen mode always turns off with the display")
    Row("Open at login") {
      Toggle(
        "Open at login",
        isOn: Binding(get: { SMAppService.mainApp.status == .enabled }, set: glow.setLogin)
      )
      .toggleStyle(.switch).controlSize(.small).labelsHidden()
    }
  }

  // Naming a display only matters with several, but keep a saved choice visible.
  var displays: [String] {
    var names = NSScreen.screens.count > 1 ? NSScreen.screens.map(\.localizedName) : []
    if let name = glow.offWith, name != "" { names.append(name) }
    return Set(names).sorted()
  }

  func corners(_ three: Bool, _ reverse: Bool) -> some View {
    let box = MonitorPreview.screen.insetBy(dx: -7, dy: -7)
    let names = ["Top left", "Top right", "Bottom right", "Bottom left"]
    let points = [
      CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
      CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY),
    ]
    let current = three ? (reverse ? 2 : 3) : glow.prefs.integer(forKey: "corner")
    return ForEach(three ? [2, 3] : [0, 1, 2, 3], id: \.self) { i in
      CornerButton(name: names[i], selected: i == current) {
        if three { glow.apply(i == 2, "reverse") } else { glow.apply(i, "corner") }
      }
      .position(points[i])
    }
  }
}

struct CornerButton: View {
  let name: String
  let selected: Bool
  let action: () -> Void
  @State var hovering = false

  var body: some View {
    Button(action: action) {
      ZStack {
        Circle().fill(selected ? Color.accentColor : Color(white: hovering ? 0.4 : 0.22))
        Circle().strokeBorder(.white.opacity(selected ? 1 : 0.55), lineWidth: 1.5)
        if selected {
          Image(systemName: "cable.connector").font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
        }
      }
      .frame(width: selected ? 24 : 16, height: selected ? 24 : 16)
      .frame(width: 36, height: 36)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .help(name)
    .accessibilityLabel("USB cable at \(name.lowercased())")
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}
