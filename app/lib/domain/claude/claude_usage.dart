import '../reminders/reminder_groups.dart';
import '../sync/models.dart';

/// One plan limit: percent used and when it resets (null when unused).
class ClaudeLimit {
  const ClaudeLimit(this.used, this.resetsAt);

  final int used;
  final DateTime? resetsAt;

  /// Percent left at [now]. After the reset the last known use is gone.
  int leftAt(DateTime now) => isResetBy(now) ? 100 : (100 - used).clamp(0, 100);

  bool isResetBy(DateTime now) => resetsAt != null && !now.isBefore(resetsAt!);
}

/// Claude plan limits as last read by the laptop tool.
class ClaudeUsage {
  const ClaudeUsage({
    required this.session,
    required this.week,
    required this.checkedAt,
  });

  /// Inactive habit whose name carries the numbers (`cmd/tasks-vault/claude.go`).
  static const habitId = 'claude-usage';

  /// Holiday offer: use counts half until 3 January 2027, 4 pm US Pacific.
  static final doubledUntil = DateTime.utc(2027, 1, 4);

  static ClaudeUsage? fromHabits(Iterable<Habit> habits) {
    final habit = habits.where((h) => h.id == habitId).firstOrNull;
    final n = [...?habit?.name.split(' ').map(int.tryParse)].nonNulls.toList();
    if (habit == null || n.length != 4) return null;
    ClaudeLimit limit(int used, int reset) => ClaudeLimit(
      used,
      reset == 0 ? null : DateTime.fromMillisecondsSinceEpoch(reset * 1000),
    );
    return ClaudeUsage(
      session: limit(n[0], n[1]),
      week: limit(n[2], n[3]),
      checkedAt: DateTime.fromMillisecondsSinceEpoch(habit.updatedAt),
    );
  }

  /// 5-hour limit.
  final ClaudeLimit session;
  final ClaudeLimit week;
  final DateTime checkedAt;

  String title(DateTime now) =>
      'Claude: 5 h ${session.leftAt(now)}% left · '
      'week ${week.leftAt(now)}% left';

  String resets(DateTime now) =>
      '5 h ${resetText(session, now)} · week ${resetText(week, now)}';

  static String resetText(ClaudeLimit limit, DateTime now) {
    final at = limit.resetsAt;
    if (at == null) return 'not started';
    return '${limit.isResetBy(now) ? 'was reset' : 'resets'} '
        '${_when(at, now)}';
  }

  String footer(DateTime now) => [
    if (now.isBefore(doubledUntil))
      '2x limits until ${_when(doubledUntil.toLocal(), now)}',
    'checked ${_when(checkedAt, now)}',
  ].join(' · ');

  /// `22:30` today, else `Sat 2 Jan 12:30`.
  static String _when(DateTime t, DateTime now) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final time =
        '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}';
    if (formatIsoDate(t) == formatIsoDate(now)) return time;
    return '${days[t.weekday - 1]} ${t.day} ${months[t.month - 1]} $time';
  }
}
