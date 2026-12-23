import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasks/data/db/app_database.dart';
import 'package:tasks/domain/sync/models.dart';

void main() {
  test(
    'open screens see writes made by another connection after refresh',
    () async {
      final dir = await Directory.systemTemp.createTemp('tasks_ext_');
      final file = File('${dir.path}/tasks.db');
      // The app's connection and a second one, like the widget's background
      // isolate, on the same file.
      final app = AppDatabase(NativeDatabase(file));
      final widget = AppDatabase(NativeDatabase(file));
      addTearDown(() async {
        await app.close();
        await widget.close();
        await dir.delete(recursive: true);
      });

      final seen = <int>[];
      final sub = app.watchLiveReminders().listen((r) => seen.add(r.length));
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(seen, [0]);

      await widget.upsertReminder(
        const Reminder(
          id: '33333333-3333-4333-8333-333333333333',
          title: 'Added elsewhere',
          updatedAt: 1,
        ),
      );
      await pumpEventQueue();
      expect(seen, [0], reason: 'drift cannot know about the other connection');

      app.refreshAfterExternalWrites();
      await pumpEventQueue();
      expect(seen.last, 1);
    },
  );
}
