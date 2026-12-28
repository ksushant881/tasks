import 'package:tasks/domain/claude/claude_usage.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:test/test.dart';

void main() {
  int s(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;
  final checked = DateTime(2026, 12, 28, 21, 7);
  ClaudeUsage? parse(String name) => ClaudeUsage.fromHabits([
    const Habit(
      id: 'swim',
      name: '1 2 3 4',
      kind: 'check',
      position: 0,
      updatedAt: 1,
    ),
    Habit(
      id: 'claude-usage',
      name: name,
      kind: 'check',
      position: 0,
      active: false,
      updatedAt: checked.millisecondsSinceEpoch,
    ),
  ]);
  final name =
      '30 ${s(DateTime(2026, 12, 28, 22, 30))} '
      '31 ${s(DateTime(2027, 1, 2, 12, 30))}';

  test('shows what is left and when each limit resets', () {
    final u = parse(name)!;
    expect(u.title(checked), 'Claude: 5 h 70% left · week 69% left');
    expect(u.resets(checked), '5 h resets 22:30 · week resets Sat 2 Jan 12:30');
    expect(u.footer(checked), startsWith('2x limits until '));
    expect(u.footer(checked), endsWith(' · checked 21:07'));
  });

  test('a passed reset counts as full again', () {
    final u = parse(name)!;
    final at = DateTime(2026, 12, 28, 22, 30);
    expect(u.title(at), 'Claude: 5 h 100% left · week 69% left');
    expect(u.resets(at), startsWith('5 h was reset 22:30'));
  });

  test('pace: too slow, on track, too fast, too early', () {
    // 5 h window 17:30-22:30, week from Sat 26 Dec 12:30.
    ClaudeUsage at(DateTime checked, int session, int week) => ClaudeUsage(
      session: ClaudeLimit(
        session,
        DateTime(2026, 12, 28, 22, 30),
        const Duration(hours: 5),
      ),
      week: ClaudeLimit(
        week,
        DateTime(2027, 1, 2, 12, 30),
        const Duration(days: 7),
      ),
      checkedAt: checked,
    );
    final half = DateTime(2026, 12, 28, 20);
    final slow = at(half, 30, 10);
    expect(
      slow.paceText(slow.session, half),
      'Too slow: about 40% may go unused. Use 28% an hour to finish it.',
    );
    expect(
      slow.paceText(slow.week, half),
      'Too slow: about 70% may go unused. Use 19% a day to finish it.',
    );
    // The projection uses the time of the check, not a later look.
    final later = DateTime(2026, 12, 28, 21, 45);
    expect(
      slow.paceText(slow.session, later),
      'Too slow: about 40% may go unused. '
      'Use 70% before the reset to finish it.',
    );

    final mixed = at(half, 48, 60);
    expect(
      mixed.shortPaces(half),
      '5 h on track · week runs out ~Wed 30 Dec 09:00',
    );
    expect(mixed.paceText(mixed.session, half), 'On track to use it all.');
    final out = at(half, 100, 33);
    expect(out.paceText(out.session, half), 'Fast: used up.');

    final early = DateTime(2026, 12, 28, 17, 50);
    final fresh = at(early, 1, 31);
    expect(fresh.paceText(fresh.session, early), isNull);
    expect(fresh.shortPaces(early), startsWith('5 h resets 22:30'));
    final reset = DateTime(2026, 12, 28, 22, 30);
    expect(slow.pace(slow.session, reset), isNull);
    expect(slow.details(reset), isNot(contains('5 h: ')));
  });

  test('alerts once, in the last day, when over 20% may go unused', () {
    final reset = DateTime(2027, 1, 2, 12, 30);
    ClaudeUsage week(int used, DateTime checked) => ClaudeUsage(
      session: const ClaudeLimit(0, null, Duration(hours: 5)),
      week: ClaudeLimit(used, reset, const Duration(days: 7)),
      checkedAt: checked,
    );
    final lastDay = reset.subtract(const Duration(days: 1));
    final before = lastDay.subtract(const Duration(minutes: 1));
    expect(week(60, lastDay).shouldAlert(lastDay, null), isTrue);
    expect(week(60, before).shouldAlert(before, null), isFalse);
    // 6 of 7 days: 70% used heads for 82%.
    expect(week(70, lastDay).shouldAlert(lastDay, null), isFalse);
    expect(week(60, lastDay).shouldAlert(reset, null), isFalse);

    final again = reset.add(const Duration(minutes: 1));
    expect(week(60, lastDay).shouldAlert(lastDay, again), isFalse);
    final weekAgo = reset.subtract(const Duration(days: 7));
    expect(week(60, lastDay).shouldAlert(lastDay, weekAgo), isTrue);
  });

  test('the holiday line ends with the offer', () {
    final u = parse(name)!;
    final end = ClaudeUsage.doubledUntil.toLocal();
    expect(
      u.footer(end.subtract(const Duration(minutes: 1))),
      contains('2x limits'),
    );
    expect(u.footer(end), 'checked Mon 28 Dec 21:07');
  });

  test('unused limit, and data that is missing or not understood', () {
    expect(
      parse('0 0 5 ${s(checked)}')!.resets(checked),
      startsWith('5 h not'),
    );
    expect(parse('30 1 31'), isNull);
    expect(parse('Something else'), isNull);
    expect(ClaudeUsage.fromHabits(const []), isNull);
  });

  test('the widget gets what is left, the reset and the pace', () {
    final json = parse(name)!.widgetJson(checked);
    expect(json['limits'], [
      {
        'name': '5 hours',
        'left': 70,
        'pace': 'slow',
        'reset': 'resets 22:30',
        'hint': '~59% may go unused',
      },
      {
        'name': 'Week',
        'left': 69,
        'pace': isNotNull,
        'reset': 'resets Sat 2 Jan 12:30',
        'hint': isNotEmpty,
      },
    ]);
    expect(json['footer'], endsWith('checked 21:07'));

    final later = parse(name)!.widgetJson(DateTime(2026, 12, 28, 23));
    expect((later['limits'] as List).first, {
      'name': '5 hours',
      'left': 100,
      'pace': null,
      'reset': 'was reset 22:30',
      'hint': null,
    });
  });

  test('finished weeks: newest first, without the running one', () {
    HabitEntry week(String date, String used) => HabitEntry(
      date: date,
      habitId: 'claude-week',
      value: used,
      updatedAt: 1,
    );
    final entries = [
      week('2026-12-19', '60'),
      week('2026-12-26', '85'),
      week('2027-01-02', '31'),
      const HabitEntry(
        date: '2026-12-20',
        habitId: 'swim',
        value: '7',
        updatedAt: 1,
      ),
    ];
    final u = parse(name)!;
    ClaudeWeeks at(DateTime now, {ClaudeUsage? usage, int max = 8}) =>
        ClaudeWeeks.from(entries, usage ?? u, now, max: max);

    expect([for (final w in at(checked).finished) w.used], [85, 60]);
    expect(at(checked).averageUsed, 73);
    expect(at(checked, max: 1).averageUsed, 85);

    // On the reset day the week counts once the reset has passed.
    expect(at(DateTime(2027, 1, 2, 12)).finished.length, 2);
    expect(at(DateTime(2027, 1, 2, 12, 30)).finished.length, 3);
    final next = parse('0 0 1 ${s(DateTime(2027, 1, 9, 12, 30))}')!;
    expect(at(DateTime(2027, 1, 2, 13), usage: next).finished.length, 3);

    expect(ClaudeWeeks.from(const [], u, checked).averageUsed, isNull);
  });
}
