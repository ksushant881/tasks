import Foundation

// CI check, not part of the app: decodes the fixture that
// `test/domain/widget_timeline_test.dart` keeps equal to the app's output.
let json = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
let entries = try TimedSnapshot.decode(json)
precondition(entries.count > 1)
precondition(entries.map(\.at) == entries.map(\.at).sorted())
let first = entries[0].snapshot
precondition(first.configured && !first.habits.isEmpty && !first.reminders.isEmpty)
precondition(first.habits.contains { $0.kind == "number" && !$0.displayValue.isEmpty })
precondition(entries.contains { $0.snapshot.showWakeButton && $0.snapshot.wakeHabitId != nil })
print("decoded \(entries.count) snapshots")
