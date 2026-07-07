import Foundation
import Testing
@testable import social_media_blocker

struct StudyScheduleBlockTests {
    @Test func daytimeBlockMatchesOnlySelectedWeekdayAndTimeRange() throws {
        let block = StudyScheduleBlock(
            title: "Monday evening",
            weekdays: [2],
            startMinute: 18 * 60,
            endMinute: 20 * 60
        )

        #expect(block.contains(try date(year: 2026, month: 6, day: 15, hour: 18, minute: 30)))
        #expect(!block.contains(try date(year: 2026, month: 6, day: 15, hour: 20, minute: 0)))
        #expect(!block.contains(try date(year: 2026, month: 6, day: 16, hour: 18, minute: 30)))
    }

    @Test func overnightBlockMatchesStartDayAndFollowingMorning() throws {
        let block = StudyScheduleBlock(
            title: "Sunday night",
            weekdays: [1],
            startMinute: 22 * 60,
            endMinute: 2 * 60
        )

        #expect(block.contains(try date(year: 2026, month: 6, day: 14, hour: 23, minute: 30)))
        #expect(block.contains(try date(year: 2026, month: 6, day: 15, hour: 1, minute: 30)))
        #expect(!block.contains(try date(year: 2026, month: 6, day: 15, hour: 3, minute: 0)))
    }

    private func date(year: Int, month: Int, day: Int, hour: Int, minute: Int) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let components = DateComponents(
            calendar: calendar,
            timeZone: calendar.timeZone,
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        )

        return try #require(calendar.date(from: components))
    }
}
