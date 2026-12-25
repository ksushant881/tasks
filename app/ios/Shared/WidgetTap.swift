import AppIntents
import Foundation

/// The App Group shared by the app and the widget.
///
/// Sideloading tools add the team id to the bundle id and to the group, so the
/// group is derived from the installed app's bundle id.
enum AppGroup {
  static let id: String = {
    let bundleId = Bundle.main.bundleIdentifier ?? "dev.selfhostit.tasks"
    let suffix = ".TasksWidget"
    let appId = bundleId.hasSuffix(suffix) ? String(bundleId.dropLast(suffix.count)) : bundleId
    let ids = ["group." + appId, "group.dev.selfhostit.tasks"]
    return ids.first {
      FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
    } ?? ids[0]
  }()
}

/// A tap on a habit or a reminder checkbox in the widget.
///
/// Compiled into both targets; `ForegroundContinuableIntent` in the app target
/// makes iOS run it in the app's process, also when the app was closed.
@available(iOS 17, *)
struct WidgetTap: AppIntent {
  static var title: LocalizedStringResource = "Tick in Tasks"
  static var isDiscoverable: Bool = false

  @Parameter(title: "Link")
  var link: URL?

  init() {}

  init(host: String, id: String) {
    var parts = URLComponents()
    parts.scheme = "tasks"
    parts.host = host
    parts.queryItems = [URLQueryItem(name: "id", value: id)]
    link = parts.url
  }

  func perform() async throws -> some IntentResult {
    #if !WIDGET_EXTENSION
      if let link { await WidgetActionRunner.run(link) }
    #endif
    return .result()
  }
}
