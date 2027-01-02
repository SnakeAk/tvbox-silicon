import Foundation
import Testing
@testable import TVCore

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

@Test func historyDayFilterMarksDaysWithRecordsAndKeepsPickedDays() {
    let now = date(2027, 1, 2, 20)
    let entries = [entry("a", watchedAt: date(2027, 1, 2, 9)), entry("b", watchedAt: date(2027, 1, 1)),
                   entry("c", watchedAt: date(2026, 12, 30))]
    #expect(HistoryDayFilter.daysWithRecords(entries, calendar: calendar, now: now)
        == [date(2027, 1, 2, 0), date(2027, 1, 1, 0), date(2026, 12, 30, 0)])
    // Picked days from two months keep both months' titles: the choice is by day,
    // not by the month page it was made on.
    let picked: Set<Date> = [date(2027, 1, 2, 0), date(2026, 12, 30, 0)]
    #expect(HistoryDayFilter.filter(entries, pickedDays: picked, calendar: calendar, now: now)
        .map(\.context.videoID) == ["a", "c"])
    // No picked day narrows nothing, and a picked day without records keeps nothing.
    #expect(HistoryDayFilter.filter(entries, pickedDays: [], calendar: calendar, now: now).count == 3)
    #expect(HistoryDayFilter.filter(entries, pickedDays: [date(2026, 12, 25, 0)], calendar: calendar, now: now).isEmpty)
    // A future record is kept by picking today, as grouping clamps it there.
    let future = [entry("f", watchedAt: date(2027, 1, 9))]
    #expect(HistoryDayFilter.filter(future, pickedDays: [date(2027, 1, 2, 0)], calendar: calendar, now: now).count == 1)
}

@Test func historyDayDragPicksAndUnpicksFromTheStartingDay() {
    var picked: Set<Date> = [date(2027, 1, 1, 0)]
    var drag = HistoryDayFilter.DragSelection(startingOn: date(2027, 1, 2), picked: picked, calendar: calendar)
    for day in [2, 3, 4, 3] { drag.visit(date(2027, 1, day), picked: &picked, calendar: calendar) }
    // Crossing back over the 3rd in the same drag does not flip it off again.
    #expect(picked == [date(2027, 1, 1, 0), date(2027, 1, 2, 0), date(2027, 1, 3, 0), date(2027, 1, 4, 0)])
    // Starting on a picked day unpicks every day crossed, across the month edge too.
    var unpick = HistoryDayFilter.DragSelection(startingOn: date(2027, 1, 1), picked: picked, calendar: calendar)
    for day in [date(2027, 1, 1), date(2026, 12, 31), date(2027, 1, 2)] {
        unpick.visit(day, picked: &picked, calendar: calendar)
    }
    #expect(picked == [date(2027, 1, 3, 0), date(2027, 1, 4, 0)])
}

@Test func historyMonthCellsAlignTheFirstDayAndStepMonths() {
    // 1 January 2027 is a Friday; with Monday first, four blanks lead it.
    let january = HistoryDayFilter.monthCells(containing: date(2027, 1, 15), calendar: calendar)
    #expect(january.count == 4 + 31)
    #expect(january.prefix(4).allSatisfy { $0 == nil })
    #expect(january[4] == date(2027, 1, 1, 0))
    #expect(january.last == date(2027, 1, 31, 0))
    // February in a leap year, and stepping over the year edge both ways.
    #expect(HistoryDayFilter.monthCells(containing: date(2028, 2, 1), calendar: calendar)
        .compactMap { $0 }.count == 29)
    #expect(HistoryDayFilter.month(containing: date(2027, 1, 15), offsetBy: -1, calendar: calendar)
        == date(2026, 12, 1, 0))
    #expect(HistoryDayFilter.month(containing: date(2026, 12, 15), offsetBy: 1, calendar: calendar)
        == date(2027, 1, 1, 0))
}
