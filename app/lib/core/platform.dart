import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// True when running on iOS (or when `debugDefaultTargetPlatformOverride` is
/// set to [TargetPlatform.iOS] in widget tests).
bool get isIOS => defaultTargetPlatform == TargetPlatform.iOS;

/// Channel to the iOS runner (`AppDelegate.swift`).
///
/// `appGroup` and `periodicSyncTask` return ids that change when the app is
/// re-signed for another team, so they can't be constants in Dart.
const MethodChannel iosNative = MethodChannel('dev.selfhostit.tasks/native');
