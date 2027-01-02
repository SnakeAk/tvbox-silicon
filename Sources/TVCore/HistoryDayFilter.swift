import Foundation

/// Narrowing Playback History to chosen days (#11800): which days hold titles (the
/// calendar marks them), which entries a set of chosen days keeps, the drag that picks
/// days on the calendar, and the month grid the calendar draws. Pure logic over
/// `updatedAt`; the view only renders it. Days are starts of day, so a choice made in
/// one month is still the same choice after the calendar moves to another.
public enum HistoryDayFilter {
    /// The natural day an entry was last watched; future stamps clamp to today, as the
    /// page's own day grouping does.
    static func day(of entry: PlaybackHistoryEntry, calendar: Calendar, now: Date) -> Date {
        min(calendar.startOfDay(for: entry.updatedAt), calendar.startOfDay(for: now))
    }

    /// The days that hold at least one of these entries, for marking on the calendar.
    public static func daysWithRecords(_ entries: [PlaybackHistoryEntry], calendar: Calendar = .current,
                                       now: Date = Date()) -> Set<Date> {
        Set(entries.map { day(of: $0, calendar: calendar, now: now) })
    }

    /// The entries watched on one of the chosen days. No chosen day keeps everything,
    /// as the source and kind filters do when they are not narrowing the page.
    public static func filter(_ entries: [PlaybackHistoryEntry], pickedDays: Set<Date>,
                              calendar: Calendar = .current, now: Date = Date()) -> [PlaybackHistoryEntry] {
        guard !pickedDays.isEmpty else { return entries }
        let picked = Set(pickedDays.map { calendar.startOfDay(for: $0) })
        return entries.filter { picked.contains(day(of: $0, calendar: calendar, now: now)) }
    }

    /// One drag across the calendar's day cells, as `HistorySwipeSelection` is for cards:
    /// the first day touched decides whether the drag picks or unpicks, and every day the
    /// finger crosses takes that state once. Crossing back over a day in the same drag
    /// does not flip it again.
    public struct DragSelection: Sendable {
        private let picking: Bool
        private var visited = Set<Date>()

        /// Starts a drag on `day`: unpicked days start a picking drag, picked days an
        /// unpicking one. The starting day itself is applied by the first `visit`.
        public init(startingOn day: Date, picked: Set<Date>, calendar: Calendar = .current) {
            picking = !picked.contains(calendar.startOfDay(for: day))
        }

        public mutating func visit(_ day: Date, picked: inout Set<Date>, calendar: Calendar = .current) {
            let day = calendar.startOfDay(for: day)
            guard visited.insert(day).inserted else { return }
            if picking { picked.insert(day) } else { picked.remove(day) }
        }
    }

    /// The cells of one month page: leading blanks so the 1st falls under its weekday
    /// (the calendar's first weekday leads), then every day of the month as its start
    /// of day. No trailing blanks; the grid simply ends after the last day.
    public static func monthCells(containing date: Date, calendar: Calendar = .current) -> [Date?] {
        guard let month = calendar.dateInterval(of: .month, for: date),
              let days = calendar.range(of: .day, in: .month, for: date) else { return [] }
        let first = month.start
        let blanks = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: blanks)
            // Normalized to start-of-day: adding days across a DST shift that skips
            // midnight can land at 01:00, which would miss the picked/recorded sets.
            + days.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: first) }
                .map { calendar.startOfDay(for: $0) }
    }

    /// The start of the month `offset` months from the month holding `date`, for the
    /// calendar's month swipe. Nil only if the calendar cannot name that month.
    public static func month(containing date: Date, offsetBy offset: Int, calendar: Calendar = .current) -> Date? {
        guard let month = calendar.dateInterval(of: .month, for: date)?.start else { return nil }
        return calendar.date(byAdding: .month, value: offset, to: month)
    }
}
