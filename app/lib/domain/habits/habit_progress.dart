import '../sync/models.dart';

/// Whether [value] counts as done for a habit of [kind].
bool isHabitValueDone(String kind, String value) =>
    kind == 'number' ? value.isNotEmpty : value == 'x';

/// Today's habit progress, as the widget ring shows it: habits on a skip
/// weekday only count when they were done anyway.
({int done, int total}) countHabitProgress({
  required Iterable<Habit> habits,
  required Map<String, String> valueByHabit,
  required String weekdayCode,
}) {
  var done = 0;
  var total = 0;
  for (final h in habits) {
    if (!h.active) continue;
    final isDone = isHabitValueDone(h.kind, valueByHabit[h.id] ?? '');
    final skipped = h.skipWeekdays.contains(weekdayCode);
    if (!skipped || isDone) {
      total++;
      if (isDone) done++;
    }
  }
  return (done: done, total: total);
}
