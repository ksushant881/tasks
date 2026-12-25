import '../reminders/reminder_groups.dart';
import '../sync/models.dart';

const _weekdayCodes = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

/// Whether [habit] is something to avoid ("No sugar"): done unless unticked.
bool isDoneByDefault(Habit habit) =>
    habit.kind == 'check' && habit.name.trim().toLowerCase().startsWith('no ');

/// Ticks to add for today: one per active "No ..." habit that has no entry yet.
///
/// They are stamped with local midnight, so any real edit made today on any
/// device wins under last-writer-wins, even one this device has not seen yet.
List<HabitEntry> defaultTicksForToday({
  required List<Habit> habits,
  required List<HabitEntry> entries,
  required DateTime now,
}) {
  final today = formatIsoDate(now);
  final weekday = _weekdayCodes[now.weekday - 1];
  final withEntry = {
    for (final e in entries)
      if (e.date == today) e.habitId,
  };
  return [
    for (final h in habits)
      if (h.active &&
          isDoneByDefault(h) &&
          !h.skipWeekdays.contains(weekday) &&
          !withEntry.contains(h.id))
        HabitEntry(
          date: today,
          habitId: h.id,
          value: 'x',
          updatedAt: DateTime(
            now.year,
            now.month,
            now.day,
          ).millisecondsSinceEpoch,
          dirty: true,
        ),
  ];
}
