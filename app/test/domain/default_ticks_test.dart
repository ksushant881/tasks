import 'package:tasks/domain/habits/default_ticks.dart';
import 'package:tasks/domain/sync/merge.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026, 12, 25, 9, 30); // Friday
  Habit habit(
    String name, {
    String kind = 'check',
    bool active = true,
    List<String> skip = const [],
  }) => Habit(
    id: name.toLowerCase().replaceAll(' ', '-'),
    name: name,
    kind: kind,
    position: 0,
    active: active,
    skipWeekdays: skip,
    updatedAt: 1,
  );
  HabitEntry entry(String date, String value) =>
      HabitEntry(date: date, habitId: 'no-sugar', value: value, updatedAt: 1);

  List<String> filled(List<Habit> habits, [List<HabitEntry> e = const []]) => [
    for (final t in defaultTicksForToday(habits: habits, entries: e, now: now))
      '${t.date} ${t.habitId} ${t.value}',
  ];

  test('ticks only active "No ..." check habits, for today only', () {
    expect(
      filled([
        habit('No sugar'),
        habit('NO soda'),
        habit('Swim'),
        habit('Nothing'),
        habit('No old', active: false),
        habit('No count', kind: 'number'),
        habit('No friday', skip: ['FRI']),
      ]),
      ['2026-12-25 no-sugar x', '2026-12-25 no-soda x'],
    );
  });

  test('never touches an existing entry, also an unticked one', () {
    expect(filled([habit('No sugar')], [entry('2026-12-25', '')]), isEmpty);
    expect(filled([habit('No sugar')], [entry('2026-12-25', 'x')]), isEmpty);
    expect(filled([habit('No sugar')], [entry('2026-12-24', '')]), [
      '2026-12-25 no-sugar x',
    ]);
  });

  test('a slip marked elsewhere earlier today wins over the default', () {
    final tick = defaultTicksForToday(
      habits: [habit('No sugar')],
      entries: const [],
      now: now,
    ).single;
    expect(tick.dirty, isTrue);
    expect(tick.updatedAt, DateTime(2026, 12, 25).millisecondsSinceEpoch);

    final slip = HabitEntry(
      date: '2026-12-25',
      habitId: 'no-sugar',
      value: '',
      updatedAt: DateTime(2026, 12, 25, 0, 1).millisecondsSinceEpoch,
    );
    expect(mergeHabitEntry(tick, slip).value, '');
  });
}
