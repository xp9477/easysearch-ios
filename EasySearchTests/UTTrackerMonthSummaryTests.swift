import Foundation
import XCTest
@testable import EasySearch

final class UTTrackerMonthSummaryTests: XCTestCase {
    func testMonthSummaryUsesChineseHolidaysAndMakeupWorkdays() throws {
        let userDefaults = makeUserDefaults()
        let calendar = Calendar.utTracker
        let holidayCalendar = UTHolidayCalendar.chinaPRC2026(calendar: calendar)
        let formatter = makeFormatter(calendar: calendar)

        let normalWorkday = try XCTUnwrap(formatter.date(from: "2026-10-08"))
        let nationalHoliday = try XCTUnwrap(formatter.date(from: "2026-10-02"))
        let makeupWorkday = try XCTUnwrap(formatter.date(from: "2026-10-10"))
        let now = try XCTUnwrap(formatter.date(from: "2026-10-10"))

        let entries = [
            UTEntry(date: normalWorkday, hours: 8, note: "normal"),
            UTEntry(date: nationalHoliday, hours: 8, note: "holiday"),
            UTEntry(date: makeupWorkday, hours: 8, note: "makeup")
        ]
        userDefaults.set(try JSONEncoder().encode(entries), forKey: UTTrackerStorage.entriesKey)

        let summary = UTTrackerSnapshot.currentMonthSummary(
            userDefaults: userDefaults,
            calendar: calendar,
            now: now,
            holidayCalendar: holidayCalendar
        )

        XCTAssertEqual(summary.totalHours, 24)
        XCTAssertFalse(calendar.isUTWorkingDay(nationalHoliday, holidayCalendar: holidayCalendar))
        XCTAssertTrue(calendar.isUTWorkingDay(makeupWorkday, holidayCalendar: holidayCalendar))
        XCTAssertGreaterThan(summary.targetProgress, 0)
        XCTAssertEqual(summary.targetHours, summary.elapsedMonthHours * UTTrackerMetrics.targetRatio, accuracy: 0.001)
        XCTAssertLessThanOrEqual(summary.elapsedWorkingDays, summary.totalWorkingDays)
    }

    func testOctober2026ScheduleIncludesTodayOnceInElapsedHours() throws {
        let userDefaults = makeUserDefaults()
        let calendar = makeShanghaiCalendar()
        let holidayCalendar = UTHolidayCalendar.chinaPRC2026(calendar: calendar)
        let formatter = makeFormatter(calendar: calendar)

        for day in 1...7 {
            let date = try XCTUnwrap(formatter.date(from: String(format: "2026-10-%02d", day)))
            XCTAssertFalse(
                calendar.isUTWorkingDay(date, holidayCalendar: holidayCalendar),
                "2026-10-\(day) should be a National Day holiday"
            )
        }

        for day in [8, 9, 12, 13] {
            let date = try XCTUnwrap(formatter.date(from: String(format: "2026-10-%02d", day)))
            XCTAssertTrue(
                calendar.isUTWorkingDay(date, holidayCalendar: holidayCalendar),
                "2026-10-\(day) should be a working day"
            )
        }

        let makeup = try XCTUnwrap(formatter.date(from: "2026-10-10"))
        let sunday = try XCTUnwrap(formatter.date(from: "2026-10-11"))
        XCTAssertTrue(calendar.isUTWorkingDay(makeup, holidayCalendar: holidayCalendar))
        XCTAssertTrue(calendar.isDateInWeekend(makeup))
        XCTAssertFalse(calendar.isUTWorkingDay(sunday, holidayCalendar: holidayCalendar))

        let startOfToday = try XCTUnwrap(formatter.date(from: "2026-10-13"))
        let midday = startOfToday.addingTimeInterval(15 * 60 * 60)
        let endOfToday = startOfToday.addingTimeInterval(24 * 60 * 60 - 1)

        for probe in [startOfToday, midday, endOfToday] {
            let summary = UTTrackerSnapshot.currentMonthSummary(
                userDefaults: userDefaults,
                calendar: calendar,
                now: probe,
                holidayCalendar: holidayCalendar
            )

            let monthInterval = try XCTUnwrap(calendar.dateInterval(of: .month, for: probe))
            let elapsedDays = calendar.utWorkingDays(
                in: calendar.utMonthElapsedInterval(in: monthInterval, asOf: probe),
                holidayCalendar: holidayCalendar
            )
            XCTAssertEqual(
                elapsedDays.map { formatter.string(from: $0) },
                ["2026-10-08", "2026-10-09", "2026-10-10", "2026-10-12", "2026-10-13"]
            )
            XCTAssertEqual(summary.elapsedWorkingDays, 5)
            XCTAssertEqual(summary.elapsedMonthHours, 40, accuracy: 0.001)
            XCTAssertEqual(summary.targetHours, 28, accuracy: 0.001)
            XCTAssertEqual(elapsedDays.filter { $0 == startOfToday }.count, 1)
        }

        let monthInterval = try XCTUnwrap(calendar.dateInterval(of: .month, for: startOfToday))
        let completedDays = calendar.utWorkingDays(
            in: calendar.utMonthElapsedInterval(in: monthInterval, asOf: monthInterval.end),
            holidayCalendar: holidayCalendar
        )
        XCTAssertEqual(completedDays.filter { $0 == startOfToday }.count, 1)
        XCTAssertGreaterThan(completedDays.count, 5)
    }

    func testFirstDayOfMonthStartsCountingTodayWhenWorkingDayAndStaysZeroOnHoliday() throws {
        let userDefaults = makeUserDefaults()
        let calendar = makeShanghaiCalendar()
        let holidayCalendar = UTHolidayCalendar.chinaPRC2026(calendar: calendar)
        let formatter = makeFormatter(calendar: calendar)

        // 2026-07-01 is Wednesday (normal working day)
        let julyFirstStart = try XCTUnwrap(formatter.date(from: "2026-07-01"))
        let julyFirstNoon = julyFirstStart.addingTimeInterval(12 * 60 * 60)
        userDefaults.set(
            try JSONEncoder().encode([UTEntry(date: julyFirstStart, hours: 8, note: "day1")]),
            forKey: UTTrackerStorage.entriesKey
        )
        let julySummary = UTTrackerSnapshot.currentMonthSummary(
            userDefaults: userDefaults,
            calendar: calendar,
            now: julyFirstNoon,
            holidayCalendar: holidayCalendar
        )
        XCTAssertEqual(julySummary.elapsedWorkingDays, 1)
        XCTAssertEqual(julySummary.elapsedMonthHours, 8, accuracy: 0.001)
        XCTAssertEqual(julySummary.targetHours, 5.6, accuracy: 0.001)
        XCTAssertEqual(julySummary.elapsedMonthProgress, 1.0, accuracy: 0.001)

        // 2026-10-01 is National Day holiday -> elapsed working days remains 0
        let octFirst = try XCTUnwrap(formatter.date(from: "2026-10-01")).addingTimeInterval(10 * 60 * 60)
        let octFirstSummary = UTTrackerSnapshot.currentMonthSummary(
            userDefaults: userDefaults,
            calendar: calendar,
            now: octFirst,
            holidayCalendar: holidayCalendar
        )
        XCTAssertEqual(octFirstSummary.elapsedWorkingDays, 0)
        XCTAssertEqual(octFirstSummary.elapsedMonthHours, 0, accuracy: 0.001)
    }

    func testCrossDayBoundaryRespectsBusinessTimeZone() throws {
        let userDefaults = makeUserDefaults()
        let shanghaiCalendar = makeShanghaiCalendar()
        let holidayCalendar = UTHolidayCalendar.chinaPRC2026(calendar: shanghaiCalendar)

        let isoFormatter = ISO8601DateFormatter()
        // 2026-10-12 23:59:59+08:00 (still Oct 12 in Asia/Shanghai)
        let beforeMidnight = try XCTUnwrap(isoFormatter.date(from: "2026-10-12T23:59:59+08:00"))
        // 2026-10-13 00:00:00+08:00 (= 2026-10-12T16:00:00Z, already Oct 13 in Asia/Shanghai)
        let atMidnight = try XCTUnwrap(isoFormatter.date(from: "2026-10-13T00:00:00+08:00"))

        let beforeSummary = UTTrackerSnapshot.currentMonthSummary(
            userDefaults: userDefaults,
            calendar: shanghaiCalendar,
            now: beforeMidnight,
            holidayCalendar: holidayCalendar
        )
        let afterSummary = UTTrackerSnapshot.currentMonthSummary(
            userDefaults: userDefaults,
            calendar: shanghaiCalendar,
            now: atMidnight,
            holidayCalendar: holidayCalendar
        )

        XCTAssertEqual(beforeSummary.elapsedWorkingDays, 4) // Oct 8, 9, 10, 12
        XCTAssertEqual(afterSummary.elapsedWorkingDays, 5)  // Oct 8, 9, 10, 12, 13
        XCTAssertEqual(afterSummary.elapsedMonthHours, 40, accuracy: 0.001)
    }

    func testCrossMonthBoundaryExcludesNextMonthEntriesAndClampsLastDay() throws {
        let userDefaults = makeUserDefaults()
        let calendar = makeShanghaiCalendar()
        let holidayCalendar = UTHolidayCalendar.chinaPRC2026(calendar: calendar)
        let formatter = makeFormatter(calendar: calendar)

        let oct13 = try XCTUnwrap(formatter.date(from: "2026-10-13"))
        let nov01 = try XCTUnwrap(formatter.date(from: "2026-11-01"))
        let sep30End = try XCTUnwrap(formatter.date(from: "2026-09-30")).addingTimeInterval(24 * 60 * 60 - 1)

        // Entry normalized to startOfDay(2026-11-01) equals October's monthInterval.end.
        // It must NOT leak into October's totalHours.
        let entries = [
            UTEntry(date: oct13, hours: 8, note: "oct"),
            UTEntry(date: nov01, hours: 6, note: "nov1")
        ]
        userDefaults.set(try JSONEncoder().encode(entries), forKey: UTTrackerStorage.entriesKey)

        let octSummary = UTTrackerSnapshot.currentMonthSummary(
            userDefaults: userDefaults,
            calendar: calendar,
            now: oct13,
            holidayCalendar: holidayCalendar
        )
        XCTAssertEqual(octSummary.totalHours, 8, accuracy: 0.001)

        let novSummary = UTTrackerSnapshot.currentMonthSummary(
            userDefaults: userDefaults,
            calendar: calendar,
            now: nov01,
            holidayCalendar: holidayCalendar
        )
        XCTAssertEqual(novSummary.totalHours, 6, accuracy: 0.001)

        // Last day of September (Wednesday 2026-09-30) should equal full month working days without overflowing.
        let sepSummary = UTTrackerSnapshot.currentMonthSummary(
            userDefaults: userDefaults,
            calendar: calendar,
            now: sep30End,
            holidayCalendar: holidayCalendar
        )
        XCTAssertEqual(sepSummary.elapsedWorkingDays, sepSummary.totalWorkingDays)

        // `asOf` strictly before month start produces 0 elapsed days.
        let octInterval = try XCTUnwrap(calendar.dateInterval(of: .month, for: oct13))
        let beforeOctElapsed = calendar.utWorkingDays(
            in: calendar.utMonthElapsedInterval(in: octInterval, asOf: sep30End),
            holidayCalendar: holidayCalendar
        )
        XCTAssertTrue(beforeOctElapsed.isEmpty)
    }

    func testViewModelAndSnapshotAgreeOnTodayInclusiveSummary() async throws {
        let userDefaults = makeUserDefaults()
        let calendar = makeShanghaiCalendar()
        let holidayCalendar = UTHolidayCalendar.chinaPRC2026(calendar: calendar)
        let formatter = makeFormatter(calendar: calendar)
        let makeupDay = try XCTUnwrap(formatter.date(from: "2026-10-10"))
        let oct08 = try XCTUnwrap(formatter.date(from: "2026-10-08"))

        await MainActor.run {
            let store = UTTrackerLocalStore(userDefaults: userDefaults)
            store.saveEntries([
                UTEntry(date: oct08, hours: 8, note: "d1"),
                UTEntry(date: makeupDay, hours: 8, note: "makeup")
            ])

            let vm = UTTrackerViewModel(
                store: store,
                userDefaults: userDefaults,
                calendar: calendar,
                holidayCalendar: holidayCalendar
            )

            let vmSummary = vm.summary(for: makeupDay)
            let snapshotSummary = UTTrackerSnapshot.currentMonthSummary(
                userDefaults: userDefaults,
                calendar: calendar,
                now: makeupDay,
                holidayCalendar: holidayCalendar
            )

            XCTAssertEqual(vmSummary, snapshotSummary)
            XCTAssertEqual(vmSummary.elapsedWorkingDays, 3) // Oct 8, 9, 10 (makeup Saturday included)
            XCTAssertEqual(vmSummary.elapsedMonthHours, 24, accuracy: 0.001)
            XCTAssertEqual(vmSummary.totalHours, 16, accuracy: 0.001)
            XCTAssertEqual(vmSummary.targetHours, 16.8, accuracy: 0.001)
        }
    }

    private func makeShanghaiCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "zh_CN")
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    func testNonWorkingDayHoursStillMoveTargetProgress() throws {
        let userDefaults = makeUserDefaults()
        let calendar = Calendar.utTracker
        let holidayCalendar = UTHolidayCalendar(holidays: [], makeupWorkdays: [])
        let formatter = makeFormatter(calendar: calendar)

        let weekday = try XCTUnwrap(formatter.date(from: "2026-09-25"))
        let weekend = try XCTUnwrap(formatter.date(from: "2026-09-27"))
        let now = weekend

        userDefaults.set(
            try JSONEncoder().encode([UTEntry(date: weekday, hours: 8, note: "weekday")]),
            forKey: UTTrackerStorage.entriesKey
        )
        let before = UTTrackerSnapshot.currentMonthSummary(
            userDefaults: userDefaults,
            calendar: calendar,
            now: now,
            holidayCalendar: holidayCalendar
        )

        userDefaults.set(
            try JSONEncoder().encode([
                UTEntry(date: weekday, hours: 8, note: "weekday"),
                UTEntry(date: weekend, hours: 8, note: "weekend")
            ]),
            forKey: UTTrackerStorage.entriesKey
        )
        let after = UTTrackerSnapshot.currentMonthSummary(
            userDefaults: userDefaults,
            calendar: calendar,
            now: now,
            holidayCalendar: holidayCalendar
        )

        XCTAssertFalse(calendar.isUTWorkingDay(weekend, holidayCalendar: holidayCalendar))
        XCTAssertEqual(after.totalHours, before.totalHours + 8, accuracy: 0.001)
        XCTAssertEqual(after.elapsedWorkingDays, before.elapsedWorkingDays)
        XCTAssertGreaterThan(after.targetProgress, before.targetProgress)
        XCTAssertGreaterThan(after.elapsedMonthProgress, before.elapsedMonthProgress)
    }

    func testTargetUsesElapsedWorkingDaysNotWholeMonth() throws {
        let userDefaults = makeUserDefaults()
        let calendar = Calendar.utTracker
        let holidayCalendar = UTHolidayCalendar(holidays: [], makeupWorkdays: [])
        let formatter = makeFormatter(calendar: calendar)

        let now = try XCTUnwrap(formatter.date(from: "2026-07-06"))
        let first = try XCTUnwrap(formatter.date(from: "2026-07-01"))
        let second = try XCTUnwrap(formatter.date(from: "2026-07-02"))

        let entries = [
            UTEntry(date: first, hours: 8, note: "d1"),
            UTEntry(date: second, hours: 8, note: "d2")
        ]
        userDefaults.set(try JSONEncoder().encode(entries), forKey: UTTrackerStorage.entriesKey)

        let summary = UTTrackerSnapshot.currentMonthSummary(
            userDefaults: userDefaults,
            calendar: calendar,
            now: now,
            holidayCalendar: holidayCalendar
        )

        XCTAssertLessThan(summary.elapsedWorkingDays, summary.totalWorkingDays)
        XCTAssertEqual(summary.targetHours, Double(summary.elapsedWorkingDays) * 8 * UTTrackerMetrics.targetRatio, accuracy: 0.001)
        XCTAssertEqual(summary.elapsedMonthProgress, summary.totalHours / summary.elapsedMonthHours, accuracy: 0.001)
    }

    func testLegacyJSONWithoutMachineDecodesToEmptyString() throws {
        let legacyJSON = """
        {
            "id": "E621E1F8-C36C-495A-93FC-0C247A3E6E5F",
            "date": 700000000.0,
            "hours": 8.0,
            "note": "legacy entry",
            "createdAt": 700000000.0
        }
        """
        let data = try XCTUnwrap(legacyJSON.data(using: .utf8))
        let entry = try JSONDecoder().decode(UTEntry.self, from: data)
        XCTAssertEqual(entry.machine, "")
        XCTAssertEqual(entry.hours, 8.0)
        XCTAssertEqual(entry.note, "legacy entry")

        let encoded = try JSONEncoder().encode(entry)
        let roundTripped = try JSONDecoder().decode(UTEntry.self, from: encoded)
        XCTAssertEqual(roundTripped.machine, "")
    }

    func testMachineDurationTotalsWithinOneYearWindow() throws {
        let calendar = Calendar.utTracker
        let formatter = makeFormatter(calendar: calendar)

        let now = try XCTUnwrap(formatter.date(from: "2026-10-10"))
        let startOfToday = calendar.startOfDay(for: now)
        let windowStart = try XCTUnwrap(calendar.date(byAdding: .year, value: -1, to: startOfToday))
        let beforeWindow = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: windowStart))
        let midDate1 = try XCTUnwrap(formatter.date(from: "2026-05-01"))
        let midDate2 = try XCTUnwrap(formatter.date(from: "2026-06-01"))
        let emptyDate1 = try XCTUnwrap(formatter.date(from: "2026-07-01"))
        let emptyDate2 = try XCTUnwrap(formatter.date(from: "2026-07-02"))

        let entries = [
            // Machine A: windowStart (included), today (included), beforeWindow (excluded)
            UTEntry(date: windowStart, hours: 4, note: "start of window", machine: "ECI-01"),
            UTEntry(date: startOfToday, hours: 6, note: "today", machine: "ECI-01"),
            UTEntry(date: beforeWindow, hours: 8, note: "one day before window", machine: "ECI-01"),

            // Machine B: two entries in window
            UTEntry(date: midDate1, hours: 5, note: "mid1", machine: "ECI-02"),
            UTEntry(date: midDate2, hours: 7, note: "mid2", machine: "ECI-02"),

            // Empty machine entries: should not enter totals
            UTEntry(date: emptyDate1, hours: 8, note: "no machine", machine: ""),
            UTEntry(date: emptyDate2, hours: 8, note: "whitespace machine", machine: "   ")
        ]

        let totals = UTMachineDuration.totals(entries: entries, now: now, calendar: calendar)

        XCTAssertEqual(totals.count, 2)
        XCTAssertEqual(totals.first?.machine, "ECI-02")
        XCTAssertEqual(totals.first?.totalHours, 12.0)
        XCTAssertEqual(totals.last?.machine, "ECI-01")
        XCTAssertEqual(totals.last?.totalHours, 10.0)

        // Equal hours tie-break: sorted by machine name ascending
        let tieEntries = [
            UTEntry(date: now, hours: 5, note: "", machine: "Machine-B"),
            UTEntry(date: now, hours: 5, note: "", machine: "Machine-A")
        ]
        let tieTotals = UTMachineDuration.totals(entries: tieEntries, now: now, calendar: calendar)
        XCTAssertEqual(tieTotals.map(\.machine), ["Machine-A", "Machine-B"])
    }

    func testFactoryHoursGroupsSeparatesFactoriesAndAssignsUnassignedToOneFactory() throws {
        let calendar = Calendar.utTracker
        let formatter = makeFormatter(calendar: calendar)
        let now = try XCTUnwrap(formatter.date(from: "2026-10-10"))

        let entries = [
            UTEntry(date: now, hours: 5.0, note: "m1", machine: "M-A"),
            UTEntry(date: now, hours: 8.0, note: "m2", machine: "M-B"),
            UTEntry(date: now, hours: 3.5, note: "m3", machine: "M-C")
        ]
        let factories = ["一厂", "二厂"]
        let machines = ["M-A", "M-B", "M-C"]
        let assignments = ["M-B": "二厂", "M-C": "未知厂"]

        let groups = UTFactoryLayout.groups(
            factories: factories,
            machines: machines,
            assignments: assignments,
            entries: entries,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups[0].factory, "一厂")
        XCTAssertEqual(groups[1].factory, "二厂")

        XCTAssertEqual(groups[0].totalHours, 8.5, accuracy: 0.001)
        let f1Machines = groups[0].totals.map(\.machine)
        XCTAssertTrue(f1Machines.contains("M-A"))
        XCTAssertTrue(f1Machines.contains("M-C"))
        XCTAssertFalse(f1Machines.contains("M-B"))

        XCTAssertEqual(groups[1].totalHours, 8.0, accuracy: 0.001)
        let f2Machines = groups[1].totals.map(\.machine)
        XCTAssertEqual(f2Machines, ["M-B"])
    }

    func testFactoryHoursGroupsIncludesEmptyFactory() throws {
        let calendar = Calendar.utTracker
        let formatter = makeFormatter(calendar: calendar)
        let now = try XCTUnwrap(formatter.date(from: "2026-10-10"))

        let entries = [
            UTEntry(date: now, hours: 6.0, note: "m1", machine: "M-1")
        ]
        let factories = ["一厂", "二厂"]
        let machines = ["M-1"]
        let assignments = ["M-1": "一厂"]

        let groups = UTFactoryLayout.groups(
            factories: factories,
            machines: machines,
            assignments: assignments,
            entries: entries,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups[0].factory, "一厂")
        XCTAssertEqual(groups[0].totals.count, 1)
        XCTAssertEqual(groups[0].totalHours, 6.0, accuracy: 0.001)

        XCTAssertEqual(groups[1].factory, "二厂")
        XCTAssertTrue(groups[1].totals.isEmpty)
        XCTAssertEqual(groups[1].totalHours, 0.0, accuracy: 0.001)
    }

    func testFactoryRenameUpdatesAssignmentsAndPersists() async throws {
        let userDefaults = makeUserDefaults()
        let calendar = Calendar.utTracker

        await MainActor.run {
            let store = UTTrackerLocalStore(userDefaults: userDefaults)
            let vm = UTTrackerViewModel(
                store: store,
                userDefaults: userDefaults,
                calendar: calendar,
                holidayCalendar: UTHolidayCalendar.empty
            )

            XCTAssertEqual(vm.factories, ["一厂", "二厂"])

            let added1 = vm.addMachine("M1", factory: "一厂")
            let added2 = vm.addMachine("M2", factory: "二厂")
            XCTAssertEqual(added1, "M1")
            XCTAssertEqual(added2, "M2")
            XCTAssertEqual(vm.factoryByMachine["M1"], "一厂")
            XCTAssertEqual(vm.factoryByMachine["M2"], "二厂")
            XCTAssertEqual(vm.machines(in: "一厂"), ["M1"])
            XCTAssertEqual(vm.machines(in: "二厂"), ["M2"])

            let renamed = vm.renameFactory("二厂", to: "东厂")
            XCTAssertTrue(renamed)
            XCTAssertEqual(vm.factories, ["一厂", "东厂"])
            XCTAssertEqual(vm.factoryByMachine["M2"], "东厂")
            XCTAssertEqual(vm.factoryByMachine["M1"], "一厂")
            XCTAssertEqual(vm.machines(in: "东厂"), ["M2"])

            let reloadedVM = UTTrackerViewModel(
                store: store,
                userDefaults: userDefaults,
                calendar: calendar,
                holidayCalendar: UTHolidayCalendar.empty
            )
            XCTAssertEqual(reloadedVM.factories, ["一厂", "东厂"])
            XCTAssertEqual(reloadedVM.factoryByMachine["M2"], "东厂")
            XCTAssertEqual(reloadedVM.factoryByMachine["M1"], "一厂")
            XCTAssertEqual(reloadedVM.machines(in: "东厂"), ["M2"])

            XCTAssertFalse(vm.renameFactory("一厂", to: "东厂"))
            XCTAssertFalse(vm.renameFactory("一厂", to: "   "))
            XCTAssertEqual(vm.factories, ["一厂", "东厂"])
        }
    }

    func testMachinesWhenFactoryIsEmptyReturnsAllMachines() async throws {
        await MainActor.run {
            let userDefaults = makeUserDefaults()
            let calendar = Calendar.utTracker
            let store = UTTrackerLocalStore(userDefaults: userDefaults)
            let vm = UTTrackerViewModel(
                store: store,
                userDefaults: userDefaults,
                calendar: calendar,
                holidayCalendar: UTHolidayCalendar.empty
            )

            _ = vm.addMachine("ECI-01", factory: "一厂")
            _ = vm.addMachine("ECI-02", factory: "二厂")

            XCTAssertEqual(vm.machines(in: "一厂"), ["ECI-01"])
            XCTAssertEqual(vm.machines(in: "二厂"), ["ECI-02"])
            XCTAssertEqual(vm.machines(in: ""), ["ECI-01", "ECI-02"])

            vm.rememberFactory("")
            XCTAssertEqual(vm.lastFactory, "")

            vm.rememberFactory("一厂")
            XCTAssertEqual(vm.lastFactory, "一厂")

            vm.rememberFactory("无效厂名")
            XCTAssertEqual(vm.lastFactory, "")

            let addedWithoutFactory = vm.addMachine("ECI-03")
            XCTAssertEqual(addedWithoutFactory, "ECI-03")
            XCTAssertTrue(vm.machines(in: "").contains("ECI-03"))
        }
    }

    func testMachineDurationTotalsIncludesConfiguredMachinesWithZeroHours() async throws {
        await MainActor.run {
            let userDefaults = makeUserDefaults()
            let calendar = Calendar.utTracker
            let store = UTTrackerLocalStore(userDefaults: userDefaults)
            let vm = UTTrackerViewModel(
                store: store,
                userDefaults: userDefaults,
                calendar: calendar,
                holidayCalendar: UTHolidayCalendar.empty
            )

            _ = vm.addMachine("ECI-01")
            _ = vm.addMachine("ECI-02")
            vm.addEntry(date: Date(), hours: 6.5, note: "run eci 1", machine: "ECI-01")

            let totals = vm.machineDurationTotals
            XCTAssertEqual(totals.count, 2)
            XCTAssertEqual(totals[0].machine, "ECI-01")
            XCTAssertEqual(totals[0].totalHours, 6.5, accuracy: 0.001)
            XCTAssertEqual(totals[1].machine, "ECI-02")
            XCTAssertEqual(totals[1].totalHours, 0.0, accuracy: 0.001)
        }
    }

    private func makeUserDefaults() -> UserDefaults {
        let suiteName = "UTTrackerMonthSummaryTests.\(UUID().uuidString)"
        let userDefaults = UserDefaults(suiteName: suiteName)!
        userDefaults.removePersistentDomain(forName: suiteName)
        addTeardownBlock {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        return userDefaults
    }

    private func makeFormatter(calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }
}
