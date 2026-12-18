import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasks/main.dart';

void main() {
  testWidgets('LicenseRegistry includes bundled Roboto font licence', (
    tester,
  ) async {
    registerAppLicenses();
    final entries = await LicenseRegistry.licenses.toList();
    final hasRoboto = entries.any((e) => e.packages.contains('Roboto'));
    expect(hasRoboto, isTrue);
  });
}
