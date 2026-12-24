import 'package:flutter/foundation.dart';

/// True when running on iOS (or when `debugDefaultTargetPlatformOverride` is
/// set to [TargetPlatform.iOS] in widget tests).
bool get isIOS => defaultTargetPlatform == TargetPlatform.iOS;
