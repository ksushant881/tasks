import SwiftUI
import WidgetKit

@main
struct TasksWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "TasksWidget", provider: Provider()) { entry in
      TasksWidgetView(snapshot: entry.snapshot)
        .containerBackground(Palette.surface, for: .widget)
    }
    .configurationDisplayName("Tasks")
    .description("Today's habits and reminders.")
    .supportedFamilies([
      .systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular,
    ])
  }
}

struct TasksEntry: TimelineEntry {
  let date: Date
  let snapshot: Snapshot
}

struct Provider: TimelineProvider {
  func placeholder(in context: Context) -> TasksEntry { TasksEntry(date: .now, snapshot: .empty) }

  func getSnapshot(in context: Context, completion: @escaping (TasksEntry) -> Void) {
    completion(entries()[0])
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<TasksEntry>) -> Void) {
    // The app reloads the timeline after every change and sync.
    completion(Timeline(entries: entries(), policy: .never))
  }

  /// The entry that is due now, then the later ones. Never empty.
  private func entries() -> [TasksEntry] {
    let json = UserDefaults(suiteName: AppGroup.id)?.string(forKey: "tasks_timeline") ?? "[]"
    let all = ((try? TimedSnapshot.decode(json)) ?? []).map {
      TasksEntry(date: $0.date, snapshot: $0.snapshot)
    }
    let current = all.lastIndex { $0.date <= .now } ?? 0
    return all.isEmpty ? [TasksEntry(date: .now, snapshot: .empty)] : Array(all[current...])
  }
}

// MARK: - Layouts

struct TasksWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let snapshot: Snapshot

  var body: some View {
    switch family {
    case .accessoryCircular: CircularView(snapshot: snapshot)
    case .accessoryRectangular: RectangularView(snapshot: snapshot)
    case .systemSmall: SmallView(snapshot: snapshot)
    default:
      if !snapshot.configured && snapshot.habits.isEmpty && snapshot.reminders.isEmpty {
        Text("Open Tasks to connect").font(.subheadline.weight(.medium))
          .foregroundStyle(Palette.onSurface)
      } else if family == .systemLarge {
        LargeView(snapshot: snapshot)
      } else {
        MediumView(snapshot: snapshot)
      }
    }
  }
}

struct SmallView: View {
  let snapshot: Snapshot

  var body: some View {
    VStack(spacing: 6) {
      ProgressRing(snapshot: snapshot, size: 56)
      Text(snapshot.dateLabel).font(.system(size: 13, weight: .semibold))
        .foregroundStyle(Palette.onSurface)
      Text(snapshot.summaryLabel).font(.system(size: 12))
        .foregroundStyle(Palette.onSurfaceVariant)
      StaleLabel(snapshot: snapshot)
    }
    .lineLimit(1)
    .minimumScaleFactor(0.7)
  }
}

struct MediumView: View {
  let snapshot: Snapshot

  var body: some View {
    VStack(spacing: 10) {
      Header(snapshot: snapshot)
      HabitRow(snapshot: snapshot, showCaptions: true)
    }
  }
}

struct LargeView: View {
  let snapshot: Snapshot

  var body: some View {
    VStack(spacing: 10) {
      Header(snapshot: snapshot)
      HabitRow(snapshot: snapshot, showCaptions: true)
      Divider().overlay(Palette.outlineVariant)
      if snapshot.reminders.isEmpty {
        Spacer()
        Text("Nothing due today").font(.system(size: 14))
          .foregroundStyle(Palette.onSurfaceVariant)
        Spacer()
      } else {
        VStack(spacing: 2) {
          ForEach(snapshot.reminders.prefix(snapshot.staleLabel == nil ? 5 : 4)) { ReminderRow(reminder: $0) }
        }
        Spacer(minLength: 0)
      }
      StaleLabel(snapshot: snapshot)
    }
  }
}

struct CircularView: View {
  let snapshot: Snapshot

  var body: some View {
    Gauge(value: Double(snapshot.habitsDone), in: 0...Double(max(snapshot.habitsTotal, 1))) {
      Text("Habits")
    } currentValueLabel: {
      Text("\(snapshot.habitsDone)/\(snapshot.habitsTotal)")
    }
    .gaugeStyle(.accessoryCircularCapacity)
    .accessibilityLabel(snapshot.progressLabel)
  }
}

struct RectangularView: View {
  let snapshot: Snapshot

  var body: some View {
    VStack(alignment: .leading) {
      if let next = snapshot.reminders.first {
        Text(next.badge).font(.caption).foregroundStyle(.secondary)
        Text(next.title).font(.headline).lineLimit(2).privacySensitive()
      } else {
        let left = max(snapshot.habitsTotal - snapshot.habitsDone, 0)
        Text(snapshot.dateLabel).font(.caption).foregroundStyle(.secondary)
        Text(left == 0 ? "All habits done" : left == 1 ? "1 habit left" : "\(left) habits left")
          .font(.headline)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

// MARK: - Parts

extension Snapshot {
  var progressLabel: String { "\(habitsDone) of \(habitsTotal) habits done" }
}

struct StaleLabel: View {
  let snapshot: Snapshot

  var body: some View {
    if let label = snapshot.staleLabel {
      Text(label).font(.system(size: 10)).foregroundStyle(Palette.onSurfaceVariant)
    }
  }
}

struct ProgressRing: View {
  let snapshot: Snapshot
  let size: CGFloat

  var body: some View {
    let share = Double(snapshot.habitsDone) / Double(max(snapshot.habitsTotal, 1))
    ZStack {
      Circle().stroke(Palette.outlineVariant, lineWidth: 4)
      Circle().trim(from: 0, to: min(share, 1))
        .stroke(Palette.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
        .rotationEffect(.degrees(-90))
        .widgetAccentable()
      Text("\(snapshot.habitsDone)/\(snapshot.habitsTotal)")
        .font(.system(size: size * 0.27, weight: .bold))
        .foregroundStyle(Palette.onSurface)
    }
    .padding(2)
    .frame(width: size, height: size)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(snapshot.progressLabel)
  }
}

struct Header: View {
  let snapshot: Snapshot

  var body: some View {
    HStack(spacing: 8) {
      ProgressRing(snapshot: snapshot, size: 42)
      VStack(alignment: .leading, spacing: 2) {
        if snapshot.showWakeButton, let habit = snapshot.wakeHabitId {
          Button(intent: WidgetTap(host: "habit", id: habit)) {
            Text("I'm up").font(.system(size: 13, weight: .bold))
              .foregroundStyle(Palette.onPrimary)
              .padding(.horizontal, 12).padding(.vertical, 6)
              .background(Palette.primary, in: Capsule())
          }
          .buttonStyle(.plain)
        } else {
          Text(snapshot.dateLabel).font(.system(size: 16, weight: .bold))
            .foregroundStyle(Palette.onSurface)
        }
        Text(snapshot.summaryLabel).font(.system(size: 12))
          .foregroundStyle(Palette.onSurfaceVariant)
      }
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      Spacer(minLength: 0)
      if snapshot.voiceNotes {
        RoundLink(
          icon: "mic.fill", label: "Record voice journal", link: "tasks://journal/record",
          foreground: Palette.onSecondaryContainer, background: Palette.secondaryContainer)
      }
      RoundLink(
        icon: "plus", label: "Quick add reminder", link: "tasks://add",
        foreground: Palette.onPrimary, background: Palette.primary)
    }
  }
}

struct RoundLink: View {
  let icon: String
  let label: String
  let link: String
  let foreground: Color
  let background: Color

  var body: some View {
    Link(destination: URL(string: link)!) {
      Image(systemName: icon).font(.system(size: 18, weight: .semibold))
        .foregroundStyle(foreground)
        .frame(width: 44, height: 44)
        .background(background, in: Circle())
    }
    .accessibilityLabel(label)
  }
}

struct HabitRow: View {
  let snapshot: Snapshot
  let showCaptions: Bool

  var body: some View {
    if snapshot.allHabitsDone {
      Text("✓ All habits done").font(.system(size: 13, weight: .medium))
        .foregroundStyle(Palette.onSecondaryContainer)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Palette.secondaryContainer, in: RoundedRectangle(cornerRadius: 12))
    } else {
      HStack(alignment: .top, spacing: 0) {
        ForEach(snapshot.habits.prefix(7)) { habit in
          HabitMark(habit: habit, showCaption: showCaptions).frame(maxWidth: .infinity)
        }
      }
    }
  }
}

struct HabitMark: View {
  let habit: Snapshot.Habit
  let showCaption: Bool

  var body: some View {
    Group {
      if habit.kind == "number" {
        Link(destination: weightLink) { mark }
      } else {
        Button(intent: WidgetTap(host: "habit", id: habit.id)) { mark }.buttonStyle(.plain)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(habit.name)
    .accessibilityValue(habit.done ? "Done" : habit.skipped ? "Skipped today" : "Not done")
    .accessibilityAddTraits(.isButton)
  }

  private var weightLink: URL {
    var parts = URLComponents(string: "tasks://weight")!
    parts.queryItems = [URLQueryItem(name: "id", value: habit.id)]
    return parts.url!
  }

  private var mark: some View {
    VStack(spacing: 2) {
      Text(habit.displayValue)
        .font(.system(size: 12, weight: .bold))
        .minimumScaleFactor(0.6)
        .foregroundStyle(habit.done ? Palette.onPrimary : Palette.onSurface)
        .padding(.horizontal, 3)
        .frame(width: 40, height: 40)
        .background {
          if habit.done {
            Circle().fill(Palette.primary)
          } else if !habit.skipped {
            Circle().strokeBorder(Palette.outline, lineWidth: 1.5)
          }
        }
      if showCaption {
        // A blank caption keeps the row height.
        Text(habit.caption.isEmpty ? " " : habit.caption)
          .font(.system(size: 11)).foregroundStyle(Palette.onSurfaceVariant)
      }
    }
    .lineLimit(1)
    .contentShape(Rectangle())
  }
}

struct ReminderRow: View {
  let reminder: Snapshot.Reminder

  var body: some View {
    HStack(spacing: 6) {
      Button(intent: WidgetTap(host: "complete", id: reminder.id)) {
        Image(systemName: "square").font(.system(size: 18))
          .foregroundStyle(Palette.primary)
          .frame(width: 36, height: 34)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Mark \(reminder.title) done")
      Text(reminder.title).font(.system(size: 14)).foregroundStyle(Palette.onSurface)
      Spacer(minLength: 0)
      Text(reminder.badge).font(.system(size: 11, weight: .medium))
        .foregroundStyle(reminder.overdue ? Palette.onErrorContainer : Palette.onSurfaceVariant)
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(
          reminder.overdue ? Palette.errorContainer : Palette.outlineVariant,
          in: RoundedRectangle(cornerRadius: 8))
    }
    .lineLimit(1)
  }
}

// MARK: - Colours

/// The app's palette (`app_theme.dart`), light and dark.
enum Palette {
  static let primary = color(0x1F5C4F, 0x7FD6B8)
  static let onPrimary = color(0xFFFFFF, 0x00382B)
  static let secondaryContainer = color(0xDDE8E3, 0x2A3A35)
  static let onSecondaryContainer = color(0x13201C, 0xDDE8E3)
  static let errorContainer = color(0xFCDAD6, 0x7A1D14)
  static let onErrorContainer = color(0x410E0B, 0xFFDAD4)
  static let surface = color(0xF3F6F4, 0x0D1311)
  static let onSurface = color(0x101815, 0xEDF3F0)
  static let onSurfaceVariant = color(0x55635D, 0x9DADA6)
  static let outline = color(0x73807A, 0x6B7A74)
  static let outlineVariant = color(0xD3DBD7, 0x2A3833)

  private static func color(_ light: UInt32, _ dark: UInt32) -> Color {
    Color(
      uiColor: UIColor { traits in
        let hex = traits.userInterfaceStyle == .dark ? dark : light
        return UIColor(
          red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
          blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
      })
  }
}
