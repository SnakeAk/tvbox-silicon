import Foundation
import Testing
@testable import TVCore

/// A fixed calendar and clock, so grouping never depends on where or when tests run.
private var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
    calendar.firstWeekday = 2 // Monday
    return calendar
}

private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

private func entry(_ video: String, watchedAt: Date) -> PlaybackHistoryEntry {
    let context = PlaybackHistoryContext(origin: URL(string: "https://example.com/sub.json")!, sourceKey: "source",
        sourceName: "Movies", videoID: video, videoName: video, episodeID: "1", episodeName: "Episode 1",
        episodeFlag: "line")
    return PlaybackHistoryEntry(context: context, position: 10, duration: 100, updatedAt: watchedAt)
}

@Test func historyGroupsByDayNewestFirstKeepingOrderInsideADay() {
    let now = date(2027, 1, 2, 20)
    let entries = [entry("a", watchedAt: date(2027, 1, 2, 9)),
                   entry("b", watchedAt: date(2027, 1, 2, 8)),
                   entry("c", watchedAt: date(2026, 12, 31, 23)),
                   entry("d", watchedAt: date(2026, 12, 30, 1))]
    let groups = HistoryDayGroups.groups(entries, calendar: calendar, now: now)
    #expect(groups.map(\.day) == [date(2027, 1, 2, 0), date(2026, 12, 31, 0), date(2026, 12, 30, 0)])
    #expect(groups.map { $0.entries.map(\.context.videoID) } == [["a", "b"], ["c"], ["d"]])
}

@Test func historyGroupingHandlesEmptyAndInterleavedDays() {
    let now = date(2027, 1, 2, 20)
    #expect(HistoryDayGroups.groups([], calendar: calendar, now: now).isEmpty)
    // A merged or filtered list need not be perfectly sorted; a day still gathers once.
    let entries = [entry("a", watchedAt: date(2027, 1, 2)), entry("b", watchedAt: date(2027, 1, 1)),
                   entry("c", watchedAt: date(2027, 1, 2, 8))]
    let groups = HistoryDayGroups.groups(entries, calendar: calendar, now: now)
    #expect(groups.count == 2)
    #expect(groups.first?.entries.map(\.context.videoID) == ["a", "c"])
}

@Test func historyGroupingClampsFutureRecordsToToday() {
    let now = date(2027, 1, 2, 20)
    // A device whose clock ran ahead must not open a group dated after today.
    let entries = [entry("future", watchedAt: date(2027, 1, 5)), entry("today", watchedAt: date(2027, 1, 2, 9))]
    let groups = HistoryDayGroups.groups(entries, calendar: calendar, now: now)
    #expect(groups.count == 1)
    #expect(groups.first?.day == date(2027, 1, 2, 0))
}

@Test func historyGroupingSplitsAtMidnightInItsCalendar() {
    let now = date(2027, 1, 2, 20)
    let entries = [entry("after", watchedAt: date(2027, 1, 2, 0)), entry("before", watchedAt: date(2027, 1, 1, 23))]
    let groups = HistoryDayGroups.groups(entries, calendar: calendar, now: now)
    #expect(groups.map(\.day) == [date(2027, 1, 2, 0), date(2027, 1, 1, 0)])
}

@Test func historyDayLabelReadsTodayAllDayNeverHoursAgo() {
    // Watched just after midnight, read that evening: still "Today", not "15 hours ago".
    let evening = date(2027, 1, 2, 20)
    #expect(HistoryDayGroups.label(for: date(2027, 1, 2, 0), calendar: calendar, now: evening) == .today)
    #expect(HistoryDayGroups.label(for: date(2027, 1, 2, 23), calendar: calendar, now: evening) == .today)
    // Previous day, even at 23:59, is yesterday; two days back is the day before
    // yesterday; three days back is just its date.
    #expect(HistoryDayGroups.label(for: date(2027, 1, 1, 23), calendar: calendar, now: evening) == .yesterday)
    #expect(HistoryDayGroups.label(for: date(2026, 12, 31, 23), calendar: calendar, now: evening) == .dayBeforeYesterday)
    #expect(HistoryDayGroups.label(for: date(2026, 12, 30, 23), calendar: calendar, now: evening) == .date)
}

@Test func historyDayLabelTurnsOverAtMidnight() {
    // One minute either side of midnight flips today/yesterday.
    let justAfter = calendar.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 0, minute: 1))!
    #expect(HistoryDayGroups.label(for: date(2027, 1, 2, 0), calendar: calendar, now: justAfter) == .today)
    #expect(HistoryDayGroups.label(for: date(2027, 1, 1, 23), calendar: calendar, now: justAfter) == .yesterday)
    // The whole ladder shifts at midnight: what was yesterday becomes the day
    // before, and what was the day before becomes a plain date.
    #expect(HistoryDayGroups.label(for: date(2026, 12, 31, 23), calendar: calendar, now: justAfter) == .dayBeforeYesterday)
    #expect(HistoryDayGroups.label(for: date(2026, 12, 30, 23), calendar: calendar, now: justAfter) == .date)
}

@Test func historyDayLabelUsesItsCalendarsTimezone() {
    // 2027-01-02 04:00 in Shanghai is still 2027-01-01 in UTC: the same instant is
    // today in one calendar and a future (clamped today) / yesterday boundary in the other.
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let now = date(2027, 1, 2, 4) // Shanghai
    #expect(HistoryDayGroups.label(for: date(2027, 1, 2, 1), calendar: calendar, now: now) == .today)
    #expect(HistoryDayGroups.label(for: date(2027, 1, 1, 20), calendar: calendar, now: now) == .yesterday)
    // In UTC that "yesterday evening" record is the same UTC day as now.
    #expect(HistoryDayGroups.label(for: date(2027, 1, 1, 20), calendar: utc, now: now) == .today)
    // Two calendar days back in Shanghai is only one in UTC.
    #expect(HistoryDayGroups.label(for: date(2026, 12, 31, 20), calendar: calendar, now: now) == .dayBeforeYesterday)
    #expect(HistoryDayGroups.label(for: date(2026, 12, 31, 20), calendar: utc, now: now) == .yesterday)
}

@Test func historyDayLabelClampsFutureToToday() {
    let now = date(2027, 1, 2, 20)
    #expect(HistoryDayGroups.label(for: date(2027, 1, 5), calendar: calendar, now: now) == .today)
}
