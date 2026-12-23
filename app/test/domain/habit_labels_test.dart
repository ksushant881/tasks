import 'package:tasks/domain/sync/models.dart';
import 'package:tasks/domain/widget/widget_snapshot.dart';
import 'package:test/test.dart';

Habit _habit(
  String id,
  String name,
  int pos, {
  String? mark,
  String kind = 'check',
}) => Habit(
  id: id,
  name: name,
  kind: kind,
  position: pos,
  shortLabel: mark,
  updatedAt: 1,
);

void main() {
  test('default marks are unique among active habits', () {
    final labels = assignShortLabels([
      _habit('walk', 'Walking', 0),
      _habit('gym', 'Gym', 1),
      _habit('write', 'Writing', 2),
    ]);
    expect(labels, {'walk': 'Wa', 'gym': 'G', 'write': 'Wr'});
  });

  test('user-set marks are kept and defaults move out of their way', () {
    final labels = assignShortLabels([
      _habit('swim', 'Swim', 0, mark: 'G'),
      _habit('gym', 'Gym', 1),
      _habit('nap', 'Nap', 2, mark: ' z '),
    ]);
    expect(labels, {'swim': 'G', 'gym': 'Gy', 'nap': 'z'});
  });

  test('inactive habits do not take a mark', () {
    final labels = assignShortLabels([
      _habit('walk', 'Walking', 0),
      const Habit(
        id: 'old',
        name: 'Writing',
        kind: 'check',
        position: 1,
        active: false,
        updatedAt: 1,
      ),
    ]);
    expect(labels, {'walk': 'W'});
  });

  test('caption under a circle never repeats the circle text', () {
    expect(widgetHabitCaption('Gym', 'G'), 'Gym');
    expect(widgetHabitCaption('Home cooked', 'HC'), 'Home');
    expect(widgetHabitCaption('ML study', 'ML'), '');
    expect(widgetHabitCaption('Hydration tracking', 'HT'), '');
    expect(widgetHabitCaption('Body mass', 'BM'), 'Body');
  });

  test('widget snapshot carries unique marks and captions', () {
    final snap = buildWidgetSnapshot(
      now: DateTime(2026, 12, 22, 9),
      configured: true,
      reminders: const [],
      habits: [
        _habit('walk', 'Walking', 0),
        _habit('write', 'Writing', 1),
        _habit('ml', 'ML study', 2),
      ],
      entries: const [],
    );
    final json = snap.toJson();
    final habits = (json['habits'] as List).cast<Map<String, dynamic>>();
    expect(habits.map((h) => h['short']), ['Wa', 'Wr', 'ML']);
    expect(habits.map((h) => h['caption']), ['Walking', 'Writing', '']);
  });
}
