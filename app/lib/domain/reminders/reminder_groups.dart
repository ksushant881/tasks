import '../sync/models.dart';

/// Grouped reminder lists for the main app views.
class GroupedReminders {
  const GroupedReminders({
    required this.overdue,
    required this.today,
    required this.noDate,
    required this.upcoming,
    required this.someday,
    required this.done,
  });

  final List<Reminder> overdue;
  final List<Reminder> today;
  final List<Reminder> noDate;
  final List<Reminder> upcoming;
  final List<Reminder> someday;
  final List<Reminder> done;
}

/// Formats a local [DateTime] as `YYYY-MM-DD`.
String formatIsoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Formats a count with singular/plural noun (never "1 days left").
String formatCount(int count, String singular, String plural) =>
    '$count ${count == 1 ? singular : plural}';

/// Groups live [reminders] relative to [now] into overdue, today, noDate,
/// upcoming, someday, and done (completed within the last 30 days).
GroupedReminders groupReminders(List<Reminder> reminders, DateTime now) {
  final todayStr = formatIsoDate(now);
  final cutoffMs = now
      .subtract(const Duration(days: 30))
      .millisecondsSinceEpoch;

  final overdue = <Reminder>[];
  final today = <Reminder>[];
  final noDate = <Reminder>[];
  final upcoming = <Reminder>[];
  final someday = <Reminder>[];
  final done = <Reminder>[];

  for (final r in reminders) {
    if (r.deleted) continue;
    if (r.completedAt != null) {
      if (r.completedAt! >= cutoffMs) {
        done.add(r);
      }
      continue;
    }
    final due = r.dueDate;
    if (due == null || due.isEmpty) {
      if (r.someday) {
        someday.add(r);
      } else {
        noDate.add(r);
      }
    } else if (due.compareTo(todayStr) < 0) {
      overdue.add(r);
    } else if (due == todayStr) {
      today.add(r);
    } else {
      upcoming.add(r);
    }
  }

  int byDueThenTime(Reminder a, Reminder b) {
    final d = (a.dueDate ?? '').compareTo(b.dueDate ?? '');
    if (d != 0) return d;
    final t = (a.remindTime ?? '99:99').compareTo(b.remindTime ?? '99:99');
    if (t != 0) return t;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }

  overdue.sort(byDueThenTime);
  today.sort(byDueThenTime);
  noDate.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  upcoming.sort(byDueThenTime);
  someday.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  done.sort((a, b) => (b.completedAt ?? 0).compareTo(a.completedAt ?? 0));

  return GroupedReminders(
    overdue: overdue,
    today: today,
    noDate: noDate,
    upcoming: upcoming,
    someday: someday,
    done: done,
  );
}

/// Returns true if [value] differs by more than 3.0 kg from the average of [recentValues].
bool isWeightSuspicious(double value, List<double> recentValues) {
  if (recentValues.isEmpty) return false;
  final sum = recentValues.fold<double>(0, (acc, v) => acc + v);
  final avg = sum / recentValues.length;
  return (value - avg).abs() > 3.0;
}

/// Formats `N left · M overdue` or `N left` for headers and widgets.
String formatLeftSummary({required int leftCount, required int overdueCount}) {
  final leftText = '$leftCount left';
  if (overdueCount <= 0) return leftText;
  return '$leftText · $overdueCount overdue';
}
