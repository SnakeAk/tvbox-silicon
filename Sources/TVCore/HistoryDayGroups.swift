import Foundation

/// Playback History grouped by the day each title was last watched (#11800), so the page can
/// show a date over each day's titles. Pure logic over `updatedAt`, which history already
/// keeps newest first; grouping changes nothing saved or synced.
public enum HistoryDayGroups {
    /// One day's titles, in the order they were given (newest first on the History page).
    public struct Group: Identifiable, Sendable {
        /// The start of the day, in the calendar the grouping used.
        public let day: Date
        public let entries: [PlaybackHistoryEntry]
        public var id: Date { day }
    }

    /// The start of the day an entry belongs to. A record stamped in the future (a device
    /// whose clock ran ahead, brought in by sync) counts as today, so it never opens a
    /// group dated after today at the top of the page.
    public static func day(of entry: PlaybackHistoryEntry, calendar: Calendar = .current, now: Date = Date()) -> Date {
        min(calendar.startOfDay(for: entry.updatedAt), calendar.startOfDay(for: now))
    }

    /// Entries grouped by day, newest day first. Entries keep their given order inside a
    /// day, and a day's entries gather into one group even if the input interleaves days
    /// (a filtered or merged list need not be perfectly sorted). History holds at most
    /// 200 entries, so this stays a single small pass with no caching.
    public static func groups(_ entries: [PlaybackHistoryEntry], calendar: Calendar = .current,
                              now: Date = Date()) -> [Group] {
        var byDay: [Date: [PlaybackHistoryEntry]] = [:]
        for entry in entries {
            byDay[day(of: entry, calendar: calendar, now: now), default: []].append(entry)
        }
        return byDay.keys.sorted(by: >).map { Group(day: $0, entries: byDay[$0] ?? []) }
    }
}
