import Foundation

/// The snapshot `widget_snapshot.dart` writes, with the same field names.
struct Snapshot: Decodable {
  struct Habit: Decodable, Identifiable {
    let id: String
    let name: String
    let caption: String
    let kind: String
    let done: Bool
    let skipped: Bool
    let displayValue: String
  }

  struct Reminder: Decodable, Identifiable {
    let id: String
    let title: String
    let badge: String
    let overdue: Bool
  }

  let configured: Bool
  let dateLabel: String
  let habitsDone: Int
  let habitsTotal: Int
  let allHabitsDone: Bool
  let leftCount: Int
  let summaryLabel: String
  let staleLabel: String?
  let showWakeButton: Bool
  let voiceNotes: Bool
  let wakeHabitId: String?
  let habits: [Habit]
  let reminders: [Reminder]

  static let empty = Snapshot(
    configured: false, dateLabel: "Tasks", habitsDone: 0, habitsTotal: 0, allHabitsDone: false,
    leftCount: 0, summaryLabel: "Open Tasks to connect", staleLabel: nil, showWakeButton: false,
    voiceNotes: false, wakeHabitId: nil, habits: [], reminders: [])
}

/// One entry of the list `WidgetBridge.pushSnapshot` saves on iOS: the snapshot
/// to show from `at` (milliseconds since 1970).
struct TimedSnapshot: Decodable {
  let at: Double
  let snapshot: Snapshot

  var date: Date { Date(timeIntervalSince1970: at / 1000) }

  static func decode(_ json: String) throws -> [TimedSnapshot] {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode([TimedSnapshot].self, from: Data(json.utf8))
  }
}
