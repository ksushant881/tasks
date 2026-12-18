import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';

/// Provides the current local [DateTime]. Overridden in tests for deterministic rendering.
final clockProvider = Provider<DateTime Function()>((ref) => systemNow);
