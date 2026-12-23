import 'package:tasks/domain/habits/habit_progress.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:test/test.dart';

Habit _habit(
  String id, {
  String kind = 'check',
  List<String> skip = const [],
  bool active = true,
}) => Habit(
  id: id,
  name: id,
  kind: kind,
  position: 0,
  skipWeekdays: skip,
  active: active,
  updatedAt: 1,
);

void main() {
  test('skip-day habits count only when done anyway', () {
    final progress = countHabitProgress(
      habits: [
        _habit('swim'),
        _habit('nap', skip: ['MON']),
        _habit('walk', skip: ['MON']),
        _habit('weight', kind: 'number'),
        _habit('old', active: false),
      ],
      valueByHabit: {'swim': 'x', 'walk': 'x', 'weight': '', 'old': 'x'},
      weekdayCode: 'MON',
    );
    expect(progress.done, 2);
    expect(progress.total, 3);
  });

  test('number habits are done once a value is logged', () {
    expect(isHabitValueDone('number', '71.4'), isTrue);
    expect(isHabitValueDone('number', ''), isFalse);
    expect(isHabitValueDone('check', '-'), isFalse);
    expect(isHabitValueDone('check', 'x'), isTrue);
  });
}
