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
