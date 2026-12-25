import AppIntents
import Flutter
import UIKit
import flutter_local_notifications
import flutter_secure_storage
import home_widget

@available(iOS 17, *)
extension WidgetTap: ForegroundContinuableIntent {}

/// Runs each widget tap in a Flutter engine of its own (`widgetActionMain`).
///
/// `HomeWidgetBackgroundWorker` waits for the app's Dart `main`, which never
/// runs when iOS starts a closed app only for a widget tap.
@MainActor
final class WidgetActionRunner {
  private static var last: Task<Void, Never>?

  /// Returns when the tick is saved. Taps run one after the other.
  static func run(_ link: URL) async {
    let previous = last
    let task = Task { @MainActor in
      await previous?.value
      await WidgetActionRunner().start(link)
    }
    last = task
    await task.value
  }

  private var engine: FlutterEngine?
  private var saved: CheckedContinuation<Void, Never>?
  private var background: UIBackgroundTaskIdentifier = .invalid

  private func start(_ link: URL) async {
    // Keeps the app awake for the sync that follows the tick.
    background = UIApplication.shared.beginBackgroundTask(withName: "widget tap") {
      Task { @MainActor in self.finish() }
    }
    let engine = FlutterEngine(name: "widget_action", project: nil, allowHeadlessExecution: true)
    self.engine = engine
    await withCheckedContinuation { continuation in
      saved = continuation
      let started = engine.run(
        withEntrypoint: "widgetActionMain", libraryURI: nil, initialRoute: nil,
        entrypointArgs: [link.absoluteString])
      guard started else {
        finish()
        return
      }
      BackgroundPlugins.register(with: engine) { method in
        switch method {
        case "widgetActionApplied": self.resumeOnce()
        case "widgetActionFinished": self.finish()
        default: break
        }
      }
    }
  }

  private func resumeOnce() {
    saved?.resume()
    saved = nil
  }

  private func finish() {
    resumeOnce()
    // The Dart call that got here still needs its reply.
    let engine = self.engine
    self.engine = nil
    DispatchQueue.main.async { engine?.destroyContext() }
    if background != .invalid {
      UIApplication.shared.endBackgroundTask(background)
      background = .invalid
    }
  }
}

/// Plugins for engines that run without the app's screen.
///
/// Not `GeneratedPluginRegistrant`: registering `WorkmanagerPlugin` again would
/// point its one-off tasks at an engine that is about to end.
enum BackgroundPlugins {
  static func register(
    with registry: FlutterPluginRegistry, onWidgetAction: ((String) -> Void)? = nil
  ) {
    if let registrar = registry.registrar(forPlugin: "FlutterLocalNotificationsPlugin") {
      FlutterLocalNotificationsPlugin.register(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "FlutterSecureStoragePlugin") {
      FlutterSecureStoragePlugin.register(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "HomeWidgetPlugin") {
      HomeWidgetPlugin.register(with: registrar)
    }
    NativeChannel.register(with: registry, onWidgetAction: onWidgetAction)
  }
}

/// The `iosNative` channel in `lib/core/platform.dart`.
enum NativeChannel {
  /// The id in Info.plist: sideloading tools rewrite it with the bundle id.
  static let periodicSyncTask: String = {
    let key = "BGTaskSchedulerPermittedIdentifiers"
    let ids = Bundle.main.object(forInfoDictionaryKey: key) as? [String] ?? []
    return ids.first { $0.hasSuffix(".periodic_sync") } ?? "dev.selfhostit.tasks.periodic_sync"
  }()

  static func register(
    with registry: FlutterPluginRegistry, onWidgetAction: ((String) -> Void)? = nil
  ) {
    guard let registrar = registry.registrar(forPlugin: "TasksNative") else { return }
    let channel = FlutterMethodChannel(
      name: "dev.selfhostit.tasks/native", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "appGroup": result(AppGroup.id)
      case "periodicSyncTask": result(periodicSyncTask)
      case "widgetActionApplied", "widgetActionFinished":
        result(nil)
        onWidgetAction?(call.method)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }
}
