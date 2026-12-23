import SwiftUI

extension Glow {
  static func savedSchedules(_ prefs: UserDefaults) -> [Schedule] {
    guard let data = prefs.data(forKey: "schedules") else { return [] }
    do { return try JSONDecoder().decode([Schedule].self, from: data) } catch {
      NSLog("EdgeGlow could not read schedules: %@", error.localizedDescription)
      return []
    }
  }

  func setSchedules(_ all: [Schedule]) {
    schedules = all
    prefs.set(scheduleChecked, forKey: "scheduleChecked")  // Not kept up to date without any.
    do { prefs.set(try JSONEncoder().encode(all), forKey: "schedules") } catch {
      NSLog("EdgeGlow could not save schedules: %@", error.localizedDescription)
    }
    changed()
  }

  // Picks up where the last run left off, so a change missed while EdgeGlow was closed still
  // happens, and lights that a schedule turned off stay off.
  func resumeSchedules() {
    scheduleChecked = prefs.object(forKey: "scheduleChecked") as? Date ?? date()
    if prefs.bool(forKey: "scheduledOff"), schedules.contains(where: \.active) { enabled = false }
  }

  func runSchedules() {
    let time = date()
    let last = min(scheduleChecked ?? time, time)  // The clock may have been set back.
    scheduleChecked = time
    let due = Schedule.due(schedules, after: last, upTo: time)
    // Without schedules there is nothing to catch up on, so leave the disk alone.
    let stale = time.timeIntervalSince(scheduleSaved) >= 60 || time < scheduleSaved
    if !due.isEmpty || (stale && schedules.contains(where: \.active)) {
      scheduleSaved = time
      prefs.set(time, forKey: "scheduleChecked")
    }
    guard !due.isEmpty else { return }

    let before = (enabled, mode, pattern)
    for schedule in due { perform(schedule) }
    if before != (enabled, mode, pattern) {
      if !enabled || mode != .colour { NSColorPanel.shared.orderOut(nil) }
      restart()
    } else {
      if pattern == nil { displayColor() }
      output()
    }
    changed()
  }

  private func perform(_ schedule: Schedule) {
    NSLog("EdgeGlow schedule: %@", schedule.summary)
    if schedule.action == .off {
      if enabled { prefs.set(true, forKey: "scheduledOff") }
      enabled = false
      return
    }
    if schedule.action == .on { enabled = true }
    if let look = schedule.look {
      if look.usesColour, let colour = schedule.colour { prefs.set(colour, forKey: "rgb") }
      choose(look)
    }
    if let brightness = schedule.brightness { prefs.set(brightness, forKey: "brightness") }
  }

  // For example, "Turns off tomorrow at 22:00".
  var upcoming: String? {
    let time = date()
    guard let (due, schedule) = Schedule.upcoming(schedules, after: time) else { return nil }
    let calendar = Calendar.current
    let days = calendar.dateComponents(
      [.day], from: calendar.startOfDay(for: time), to: calendar.startOfDay(for: due)).day ?? 0
    let day =
      days == 0
      ? "" : days == 1 ? "tomorrow " : "on \(due.formatted(.dateTime.weekday(.wide))) "
    let verb = [.on: "Turns on", .off: "Turns off", .adjust: "Changes"][schedule.action]!
    return "\(verb) \(day)at \(due.formatted(date: .omitted, time: .shortened))"
  }
}

// MARK: Wording

extension Schedule.Action {
  var title: String {
    switch self {
    case .on: return "Turn on"
    case .adjust: return "Adjust"
    case .off: return "Turn off"
    }
  }
}

extension Schedule {
  // The time on a day without a clock change, for display and editing.
  var clock: Date {
    get {
      Calendar.current.date(
        from: DateComponents(year: 2001, month: 1, day: 1, hour: minutes / 60, minute: minutes % 60)
      )!
    }
    set {
      let parts = Calendar.current.dateComponents([.hour, .minute], from: newValue)
      minutes = parts.hour! * 60 + parts.minute!
    }
  }

  static var week: [Int] { (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 } }

  var dayNames: String {
    switch days {
    case Set(1...7): return "Every day"
    case Set(2...6): return "Weekdays"
    case [1, 7]: return "Weekends"
    default:
      return Self.week.filter(days.contains)
        .map { Calendar.current.shortWeekdaySymbols[$0 - 1] }.joined(separator: ", ")
    }
  }

  var summary: String {
    var parts = [action.title]
    if action != .off {
      if let look { parts.append(look.title) }
      if let brightness {
        parts.append(brightness.formatted(.percent.precision(.fractionLength(0))))
      }
    }
    return parts.joined(separator: " · ")
  }
}

// MARK: Pages

struct SchedulePage: View {
  @ObservedObject var glow: Glow
  let done: () -> Void
  @State var editing: UUID?

  var body: some View {
    if let schedule = glow.schedules.first(where: { $0.id == editing }) {
      ScheduleEditor(
        schedule: schedule, glow: glow, change: save,
        delete: {
          editing = nil
          glow.setSchedules(glow.schedules.filter { $0.id != schedule.id })
        }, done: { editing = nil })
    } else {
      list
    }
  }

  func save(_ schedule: Schedule) {
    glow.setSchedules(glow.schedules.map { $0.id == schedule.id ? schedule : $0 })
  }

  func add() {
    // Suggest whichever half of an evening-off, morning-on pair is missing.
    let off = !glow.schedules.contains { $0.action == .off }
    let new = Schedule(minutes: off ? 22 * 60 : 8 * 60, action: off ? .off : .on)
    glow.setSchedules(glow.schedules + [new])
    editing = new.id
  }

  @ViewBuilder var list: some View {
    HStack {
      VStack(alignment: .leading, spacing: 1) {
        Text("Schedule").font(.headline)
        Text(glow.upcoming ?? "Nothing scheduled").font(.callout).foregroundStyle(.secondary)
      }
      Spacer()
      Button("Done", action: done).keyboardShortcut(.defaultAction)
    }

    if glow.schedules.isEmpty {
      Text("Turn the lights on or off, or change how they look, at set times.")
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    } else if glow.schedules.count > 6 {
      ScrollView { rows }.frame(height: 340)
    } else {
      rows
    }

    Button(action: add) { Label("Add Schedule", systemImage: "plus") }.buttonStyle(.borderless)

    if !glow.schedules.isEmpty {
      Divider()
      Text(
        "Changes you make yourself last until the next scheduled time. If your Mac is asleep, "
          + "the change happens when it wakes."
      )
      .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
  }

  var rows: some View {
    VStack(spacing: 6) {
      ForEach(glow.schedules.sorted { $0.minutes < $1.minutes }) { schedule in
        ScheduleRow(schedule: schedule, change: save) { editing = schedule.id }
      }
    }
  }
}

struct ScheduleRow: View {
  let schedule: Schedule
  let change: (Schedule) -> Void
  let edit: () -> Void
  @State var hovering = false

  var body: some View {
    let time = schedule.clock.formatted(date: .omitted, time: .shortened)
    HStack(spacing: 8) {
      Button(action: edit) {
        HStack {
          VStack(alignment: .leading, spacing: 1) {
            Text(time).font(.title3.weight(.semibold)).monospacedDigit()
            Text(schedule.summary)
            Text(schedule.dayNames).font(.callout).foregroundStyle(.secondary)
          }
          .lineLimit(1)
          .opacity(schedule.active ? 1 : 0.45)
          Spacer(minLength: 4)
          Image(systemName: "chevron.right").font(.caption.weight(.semibold))
            .foregroundStyle(.tertiary).accessibilityHidden(true)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .help("Edit")
      Toggle(
        "\(schedule.summary) at \(time)",
        isOn: Binding(
          get: { schedule.active },
          set: {
            var next = schedule
            next.active = $0
            change(next)
          })
      )
      .toggleStyle(.switch).controlSize(.small).labelsHidden()
    }
    .padding(.horizontal, 10).padding(.vertical, 7)
    .background(
      Color.primary.opacity(hovering ? 0.09 : 0.05),
      in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    .onHover { hovering = $0 }
  }
}

// Saves each change as it is made, like the rest of the panel.
struct ScheduleEditor: View {
  let schedule: Schedule
  let glow: Glow
  let change: (Schedule) -> Void
  let delete: () -> Void
  let done: () -> Void

  func bind<Value>(_ key: WritableKeyPath<Schedule, Value>) -> Binding<Value> {
    Binding(get: { schedule[keyPath: key] }, set: { set(key, $0) })
  }
  func set<Value>(_ key: WritableKeyPath<Schedule, Value>, _ value: Value) {
    var next = schedule
    next[keyPath: key] = value
    // An adjustment has to change something.
    if next.action == .adjust, next.look == nil, next.brightness == nil {
      next.brightness = glow.prefs.double(forKey: "brightness")
    }
    if next.look?.usesColour == true, next.colour == nil { next.colour = glow.rgb }
    change(next)
  }

  var body: some View {
    HStack {
      Text("Edit Schedule").font(.headline)
      Spacer()
      Button("Done", action: done).keyboardShortcut(.defaultAction)
    }

    Row("Time") {
      DatePicker("Time", selection: bind(\.clock), displayedComponents: .hourAndMinute)
        .datePickerStyle(.stepperField).labelsHidden().fixedSize().padding(.trailing, 4)
    }
    days
    Row("Action") {
      Picker("Action", selection: bind(\.action)) {
        ForEach(Schedule.Action.allCases, id: \.self) { Text($0.title).tag($0) }
      }
      .pickerStyle(.segmented).labelsHidden().fixedSize()
    }

    if schedule.action == .adjust {
      Text("Changes the settings below without turning the lights on or off.")
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
    if schedule.action != .off { settings }

    Divider()
    Button("Delete Schedule", role: .destructive, action: delete).buttonStyle(.borderless)
  }

  var days: some View {
    HStack(spacing: 0) {
      ForEach(Schedule.week, id: \.self) { day in
        let on = schedule.days.contains(day)
        Button {
          let next = schedule.days.symmetricDifference([day])
          if !next.isEmpty { set(\.days, next) }
        } label: {
          Text(Calendar.current.veryShortWeekdaySymbols[day - 1])
            .fontWeight(on ? .semibold : .regular)
            .foregroundStyle(on ? Color.white : Color.primary)
            .frame(width: 30, height: 30)
            .background(on ? Color.accentColor : Color.primary.opacity(0.1), in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(Calendar.current.weekdaySymbols[day - 1])
        .accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
        .accessibilityAddTraits(on ? .isSelected : [])
        if day != Schedule.week.last { Spacer(minLength: 0) }
      }
    }
  }

  @ViewBuilder var settings: some View {
    Row("Show") {
      Picker("Show", selection: bind(\.look)) {
        Text("No change").tag(Look?.none)
        Divider()
        Text("Screen").tag(Look?.some(.screen))
        Text("Colour").tag(Look?.some(.colour))
        Divider()
        ForEach(Pattern.allCases, id: \.self) { Text($0.title).tag(Look?.some(.pattern($0))) }
      }
      .labelsHidden().fixedSize()
    }
    if schedule.look?.usesColour == true {
      ColourPicker(rgb: schedule.colour ?? glow.rgb) { set(\.colour, $0) }
    }
    Row("Set brightness") {
      Toggle(
        "Set brightness",
        isOn: Binding(
          get: { schedule.brightness != nil },
          set: { set(\.brightness, $0 ? glow.prefs.double(forKey: "brightness") : nil) })
      )
      .toggleStyle(.switch).controlSize(.small).labelsHidden()
      .disabled(schedule.action == .adjust && schedule.look == nil)
    }
    if let brightness = schedule.brightness {
      BrightnessSlider(value: brightness) { set(\.brightness, $0) }
    }
  }
}
