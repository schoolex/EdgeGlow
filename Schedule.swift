import Foundation

// What the lights show, apart from whether they are on.
enum Look: Codable, Hashable {
  case screen, colour
  case pattern(Pattern)

  var title: String {
    switch self {
    case .screen: return "Screen"
    case .colour: return "Colour"
    case .pattern(let pattern): return pattern.title
    }
  }
  // Whether it is drawn in the single colour chosen by the user.
  var usesColour: Bool { [.colour, .pattern(.breathe), .pattern(.trail)].contains(self) }
}

// A change to make at the same time on chosen days of the week.
struct Schedule: Codable, Equatable, Identifiable {
  enum Action: String, Codable, CaseIterable {
    case on, adjust, off
  }
  var id = UUID()
  var active = true
  var minutes: Int  // After midnight, local time.
  var days = Set(1...7)  // As in Calendar: 1 is Sunday.
  var action: Action
  // Nil leaves that setting as it is. Colour components run from 0 to 1.
  var look: Look?
  var colour: [Double]?
  var brightness: Double?

  // The latest time this was due, up to and including `now`.
  func previous(upTo now: Date, _ calendar: Calendar = .current) -> Date? {
    (0...7).lazy.compactMap { due(-$0, from: now, calendar) }.first { $0 <= now }
  }
  func next(after now: Date, _ calendar: Calendar = .current) -> Date? {
    (0...7).lazy.compactMap { due($0, from: now, calendar) }.first { $0 > now }
  }
  // A time skipped by a clock change moves to the next one that exists.
  private func due(_ offset: Int, from now: Date, _ calendar: Calendar) -> Date? {
    guard
      let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)),
      days.contains(calendar.component(.weekday, from: day))
    else { return nil }
    return calendar.date(
      bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day)
  }

  // Everything that came due after `last`, oldest first. Each schedule appears at most once.
  static func due(
    _ all: [Schedule], after last: Date, upTo now: Date, _ calendar: Calendar = .current
  ) -> [Schedule] {
    all.enumerated().compactMap { i, schedule -> (Date, Int, Schedule)? in
      guard schedule.active, let date = schedule.previous(upTo: now, calendar), date > last
      else { return nil }
      return (date, i, schedule)
    }
    .sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
  }

  static func upcoming(
    _ all: [Schedule], after now: Date, _ calendar: Calendar = .current
  ) -> (Date, Schedule)? {
    all.filter(\.active).compactMap { s in s.next(after: now, calendar).map { ($0, s) } }
      .min { $0.0 < $1.0 }
  }
}
