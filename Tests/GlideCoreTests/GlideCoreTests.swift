import Testing
import Foundation
@testable import GlideCore

private func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12, minute: Int = 0) -> Date {
    Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: hour, minute: minute))!
}

private func parsedTasks(_ lines: [String], note: String = "Today") -> [NoteTask] {
    fetchTasks(lines: lines, noteName: note)
}

@Test func anyDateKeepsOnlyDatedTasks() {
    let all = parsedTasks(["[] a @due(2026-10-01)", "[] b @due(nil)", "[] c @due(2027-01-01)"])
    let result = filterByScope(all, scope: .anyDate)
    #expect(result.map { $0.task.text } == ["a", "c"])
}

@Test func monthScopeUsesRequestedMonth() {
    let february = day(2027, 2, 1)
    let tasks = parsedTasks([
        "[] january @due(2027-01-31)",
        "[] february @due(2027-02-14)",
        "[] march @due(2027-03-01)"
    ])

    #expect(filterByScope(tasks, scope: .month(february)).map { $0.task.text } == ["february"])
}

@Test func hasCheckboxFlag() {
    func flag(_ line: String) -> Bool? {
        if case .task(let t) = parseLine(line) { return t.hasCheckbox }
        return nil
    }
    #expect(flag("9:00 foo") == false)
    #expect(flag("9:00 [] foo") == true)
    #expect(flag("[] foo") == true)
    #expect(flag("[] 9:00 foo") == true)
    #expect(flag("just a note") == nil)
}

@Test func timeDoesNotEatWordsStartingWithAm() {
    guard case .task(let t) = parseLine("9:00 amazing") else {
        Issue.record("expected a task")
        return
    }
    #expect(t.text == "amazing")
    #expect(t.time?.hour == 9)
}

@Test func checkboxWithSpaceParses() {
    guard case .task(let t) = parseLine("[ ] foo") else {
        Issue.record("expected a task")
        return
    }
    #expect(t.checked == false)
    #expect(t.text == "foo")
}

@Test func parsesRepeatedDoneTagsAndRemovesThemFromText() {
    guard case .task(let task) = parseLine("[] exercise @done(2026-12-20) @done(2026-12-21) @daily") else {
        Issue.record("expected a recurring task")
        return
    }

    #expect(task.text == "exercise")
    #expect(task.completionDates.count == 2)
    #expect(task.latestCompletionDate.map { Calendar.current.startOfDay(for: $0) } == day(2026, 12, 21, hour: 0))
    #expect(task.isCompleted(on: day(2026, 12, 20)))
    #expect(task.isCompleted(on: day(2026, 12, 21)))
    #expect(task.isCompleted(on: day(2026, 12, 22)) == false)
}

@Test func doneTagParsingDeduplicatesAndIgnoresInvalidDates() {
    guard case .task(let task) = parseLine("[] exercise @done(2026-12-21) @done(2026-12-21) @done(2026-02-30)") else {
        Issue.record("expected a task")
        return
    }

    #expect(task.text == "exercise")
    #expect(task.completionDates.count == 1)
    #expect(task.isCompleted(on: day(2026, 12, 21)))
}

@Test func recurrenceEngineHandlesDailyWeekdayAndSpecificWeekday() {
    let calendar = Calendar(identifier: .gregorian)
    let anchor = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21))!
    let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21))!
    let end = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28))!

    let daily = recurringDates(recurrence: .daily, anchor: anchor, from: start, to: end, calendar: calendar)
    #expect(daily.count == 8)

    let weekdays = recurringDates(recurrence: .weekday, anchor: anchor, from: start, to: end, calendar: calendar)
    #expect(weekdays.count == 6)

    let monday = recurringDates(recurrence: .specificDay(.monday), anchor: anchor, from: start, to: end, calendar: calendar)
    #expect(monday.count == 2)
}

@Test func weekdayRecurrenceTagsGenerateForEachNamedDay() {
    let calendar = Calendar(identifier: .gregorian)
    let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21))!
    let sunday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 27))!
    let cases: [(String, Weekday, Int)] = [
        ("mon", .monday, 21),
        ("tue", .tuesday, 22),
        ("wed", .wednesday, 23),
        ("thu", .thursday, 24),
        ("fri", .friday, 25),
        ("sat", .saturday, 26),
        ("sun", .sunday, 27)
    ]

    for (tag, weekday, dayOfMonth) in cases {
        guard case .task(let task) = parseLine("[] check @\(tag)") else {
            Issue.record("expected @\(tag) to parse as a task")
            continue
        }
        #expect(task.recurrence == .specificDay(weekday))
        #expect(task.text == "check")

        let dates = generateOccurrences(
            lines: ["[] check @\(tag)"],
            noteName: "Today",
            from: monday,
            to: sunday,
            fallbackAnchor: monday,
            calendar: calendar
        ).map(\.occurrenceDate)
        let expected = calendar.date(from: DateComponents(year: 2026, month: 12, day: dayOfMonth))!
        #expect(dates == [expected])
    }
}

@Test func weekdayRangeTagsAndMultipleWeekdaysParseTogether() {
    let calendar = Calendar(identifier: .gregorian)
    let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21))!
    let sunday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 27))!

    guard case .task(let rangeTask) = parseLine("[] check @mon-@sun") else {
        Issue.record("expected weekday range to parse as a task")
        return
    }
    #expect(rangeTask.recurrence == .specificDays(Set([
        .monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday
    ])))
    #expect(rangeTask.text == "check")

    let allWeek = generateOccurrences(
        lines: ["[] check @mon-@sun"],
        noteName: "Today",
        from: monday,
        to: sunday,
        fallbackAnchor: monday,
        calendar: calendar
    )
    #expect(allWeek.count == 7)

    guard case .task(let selectedDaysTask) = parseLine("[] check @mon @wed @fri") else {
        Issue.record("expected multiple weekday tags to parse as a task")
        return
    }
    #expect(selectedDaysTask.recurrence == .specificDays(Set([.monday, .wednesday, .friday])))
    #expect(selectedDaysTask.text == "check")
}

@Test func recurrenceEngineHandlesWeeklyAndMonthlyRules() {
    let calendar = Calendar(identifier: .gregorian)
    let anchor = calendar.date(from: DateComponents(year: 2026, month: 1, day: 31))!

    let weeklyEnd = calendar.date(from: DateComponents(year: 2026, month: 2, day: 14))!
    let weekly = recurringDates(recurrence: .weekly, anchor: anchor, from: anchor, to: weeklyEnd, calendar: calendar)
    #expect(weekly.count == 3)

    let monthStart = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
    let monthEnd = calendar.date(from: DateComponents(year: 2026, month: 3, day: 31))!
    let monthly = recurringDates(recurrence: .monthly, anchor: anchor, from: monthStart, to: monthEnd, calendar: calendar)
    #expect(monthly.map { calendar.component(.day, from: $0) } == [31, 28, 31])
}

@Test func completionHistoryCanAddAndRemoveOneOccurrence() {
    let line = "[] exercise @daily @due(2026-12-21) @done(2026-12-22)"
    let december21 = day(2026, 12, 21)
    let december22 = day(2026, 12, 22)

    let added = addingCompletionDate(line, date: december21)
    guard case .task(let addedTask) = parseLine(added) else {
        Issue.record("expected a task")
        return
    }
    #expect(addedTask.completionDates.count == 2)

    let removed = removingCompletionDate(added, date: december22)
    guard case .task(let removedTask) = parseLine(removed) else {
        Issue.record("expected a task")
        return
    }
    #expect(removedTask.completionDates.count == 1)
    #expect(removedTask.isCompleted(on: december21))
    #expect(removedTask.isCompleted(on: december22) == false)
}

@Test func occurrenceToggleUpdatesOnlyRequestedDate() throws {
    let (store, _) = try tempStore()
    try store.write("[] exercise @daily @due(2026-12-21)", to: "Today")

    let checked = try toggleOccurrence(
        sourceNoteName: "Today",
        sourceLineIndex: 0,
        sourceLine: "[] exercise @daily @due(2026-12-21)",
        occurrenceDate: day(2026, 12, 22),
        isCompleted: false,
        in: store
    )
    #expect(checked)

    let updated = try store.read("Today")
    guard case .task(let task) = parseLine(updated) else {
        Issue.record("expected a task")
        return
    }
    #expect(task.isCompleted(on: day(2026, 12, 22)))
    #expect(task.isCompleted(on: day(2026, 12, 23)) == false)

    let unchecked = try toggleOccurrence(
        sourceNoteName: "Today",
        sourceLineIndex: 0,
        sourceLine: updated,
        occurrenceDate: day(2026, 12, 22),
        isCompleted: true,
        in: store
    )
    #expect(unchecked)

    guard case .task(let afterRemoval) = parseLine(try store.read("Today")) else {
        Issue.record("expected a task")
        return
    }
    #expect(afterRemoval.completionDates.isEmpty)
}

@Test func fourReportedLineFormatsParseAndGenerateForToday() {
    let calendar = Calendar(identifier: .gregorian)
    let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 26))!

    let lines = [
        "[] test",
        "[] hello @daily",
        "8:00 am test again",
        "9:00 am [] check what day it is"
    ]

    let occurrences = generateOccurrences(
        lines: lines,
        noteName: "Today",
        from: today,
        to: today,
        fallbackAnchor: today,
        calendar: calendar
    )

    #expect(occurrences.count == 4)
    #expect(occurrences.map { $0.task.text }.sorted() == ["check what day it is", "hello", "test", "test again"])

    guard case .task(let event) = parseLine("8:00 am test again") else {
        Issue.record("timed event did not parse")
        return
    }
    #expect(event.time?.hour == 8)
    #expect(event.text == "test again")
    #expect(event.hasCheckbox == false)
}

@Test func untimedTaskAndTimedEventAppearInRangeWithoutExplicitDueDate() {
    let calendar = Calendar(identifier: .gregorian)
    let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21))!
    let end = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21))!

    let occurrences = generateOccurrences(
        lines: ["[] test", "8:00 am test event"],
        noteName: "Today",
        from: start,
        to: end,
        fallbackAnchor: start,
        calendar: calendar
    )

    #expect(occurrences.count == 2)
    #expect(occurrences.map { $0.task.text }.sorted() == ["test", "test event"])
}

@Test func rescheduleReplacesDateAndTimeForTaskAndEvent() {
    let calendar = Calendar(identifier: .gregorian)
    let oldDate = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21))!
    let newDate = calendar.date(from: DateComponents(year: 2026, month: 12, day: 26))!

    let taskLine = rescheduledLine(
        "9:00 am [] check @due(2026-12-21)",
        occurrenceDate: oldDate,
        to: newDate,
        time: TaskTime(hour: 10, minute: 30),
        calendar: calendar
    )
    #expect(taskLine?.contains("@due(2026-12-26)") == true)
    #expect(taskLine?.contains("10:30") == true)

    let eventLine = rescheduledLine(
        "8:00 am test again @due(2026-12-21)",
        occurrenceDate: oldDate,
        to: newDate,
        time: TaskTime(hour: 11, minute: 15),
        calendar: calendar
    )
    #expect(eventLine?.contains("@due(2026-12-26)") == true)
    #expect(eventLine?.contains("11:15") == true)
    #expect(eventLine?.contains("[]") == false)
}

@Test func rescheduleRecurringOccurrenceUsesSkipAndExtraDates() {
    let calendar = Calendar(identifier: .gregorian)
    let oldDate = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21))!
    let newDate = calendar.date(from: DateComponents(year: 2026, month: 12, day: 26))!

    let updated = rescheduledLine(
        "[] hello @daily @due(2026-12-21)",
        occurrenceDate: oldDate,
        to: newDate,
        calendar: calendar
    )

    #expect(updated?.contains("@skip(2026-12-21)") == true)
    #expect(updated?.contains("@extra(2026-12-26)") == true)

    let occurrences = generateOccurrences(
        lines: [updated ?? ""],
        noteName: "Today",
        from: calendar.date(from: DateComponents(year: 2026, month: 12, day: 21))!,
        to: newDate,
        fallbackAnchor: oldDate,
        calendar: calendar
    )
    let days = occurrences.map { calendar.component(.day, from: $0.occurrenceDate) }
    #expect(days.contains(21) == false)
    #expect(days.contains(26))
}

@Test func explicitDueNilTaskStaysOutOfDatedOccurrences() {
    let calendar = Calendar(identifier: .gregorian)
    let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 26))!
    let documents = ["Today": ["[] someday @due(nil)"]]

    let panel = getTaskPanel(
        documents: documents,
        currentNoteName: "Today",
        scope: .today,
        source: .currentNote(name: "Today"),
        calendar: calendar
    )

    #expect(panel.groups.flatMap(\.tasks).isEmpty)
    #expect(panel.all.map { $0.task.text } == ["someday"])
}

@Test func generatedOccurrencesUseCompletionDates() {
    let calendar = Calendar(identifier: .gregorian)
    let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21))!
    let end = calendar.date(from: DateComponents(year: 2026, month: 12, day: 24))!
    let lines = ["[] exercise @daily @due(2026-12-21) @done(2026-12-22) @done(2026-12-24)"]

    let occurrences = generateOccurrences(
        lines: lines,
        noteName: "Today",
        from: start,
        to: end,
        fallbackAnchor: start,
        calendar: calendar
    )

    #expect(occurrences.count == 4)
    #expect(occurrences.map { $0.task.checked } == [false, true, false, true])
}

@Test func malformedDoneTagRemainsInTaskText() {
    guard case .task(let task) = parseLine("[] exercise @done(not-a-date)") else {
        Issue.record("expected a task")
        return
    }

    #expect(task.text == "exercise @done(not-a-date)")
    #expect(task.completionDates.isEmpty)
}

@Test func currentTaskIgnoresOtherDays() {
    let now = day(2026, 10, 5, hour: 8)
    let both = parsedTasks(["9:00am [] today @due(2026-10-05)", "7:00pm [] later @due(2026-10-08)"])
    #expect(currentTask(from: both, at: now)?.task.text == "today")
    
    let onlyLater = parsedTasks(["7:00pm [] later @due(2026-10-08)"])
    #expect(currentTask(from: onlyLater, at: now) == nil)
}

@Test func currentTaskUsesUpcomingEventButDropsPastEvent() {
    let events = parsedTasks(["2:00pm class @due(2026-10-05)"])
    #expect(currentTask(from: events, at: day(2026, 10, 5, hour: 8))?.task.text == "class")
    #expect(currentTask(from: events, at: day(2026, 10, 5, hour: 15)) == nil)
}

@Test func currentTaskChoosesEarliestUpcomingInsteadOfOverdue() {
    let tasks = parsedTasks([
        "9:00am [] overdue @due(2026-10-05)",
        "12:00pm [] noon @due(2026-10-05)",
        "11:00am [] next @due(2026-10-05)"
    ])

    #expect(currentTask(from: tasks, at: day(2026, 10, 5, hour: 10, minute: 30))?.task.text == "next")
}

@Test func currentTaskReturnsNilWhenNoFutureTimedItemExists() {
    let tasks = parsedTasks([
        "9:00am [] past @due(2026-10-05)",
        "11:00am [x] completed @due(2026-10-05)",
        "[] anytime @due(2026-10-05)"
    ])

    #expect(currentTask(from: tasks, at: day(2026, 10, 5, hour: 12)) == nil)
}

@Test func chronologicalSortMatchesSortAndGroupOrdering() {
    let nextDay = parsedTasks(["8:00am [] next day @due(2026-10-06)"], note: "A")
    let late = parsedTasks(["11:00am [] late @due(2026-10-05)"], note: "A")
    let tieZulu = parsedTasks(["9:00am [] zulu @due(2026-10-05)"], note: "Zulu")
    let tieAlpha = parsedTasks(["9:00am [] alpha @due(2026-10-05)"], note: "Alpha")
    let untimed = parsedTasks(["[] anytime @due(2026-10-05)"], note: "Alpha")
    let unsorted = nextDay + late + tieZulu + untimed + tieAlpha

    let sorted = sortTasksChronologically(unsorted)
    #expect(sorted.map { $0.task.text } == ["alpha", "zulu", "late", "anytime", "next day"])

    let groups = sortAndGroup(unsorted)
    #expect(groups.map(\.title) == ["scheduled", "anytime"])
    #expect(groups[0].tasks.map { $0.task.text } == ["alpha", "zulu", "late", "next day"])
    #expect(groups[1].tasks.map { $0.task.text } == ["anytime"])
}

@Test func carrySkipsPlainEventsAndKeepsRecurringTemplates() {
    let lines = ["2:00pm class", "9:00 standup @weekday", "[] plain", "[x] done"]
    #expect(findNeedToCarry(lines: lines, includePlainUnchecked: true) == ["[] plain @carried"])
}

@Test func recurringTemplateIsNotMovedByCarryForward() {
    let lines = ["9:00 standup @daily @due(2026-12-21)"]
    #expect(carryForwardSingle(lineIndex: 0, lines: lines) == lines)
    #expect(applyCarryForward(lines: lines) == lines)
}

@Test func carryForwardSingleIgnoresEvents() {
    let lines = ["2:00pm class", "[] x"]
    #expect(carryForwardSingle(lineIndex: 0, lines: lines) == lines)
}

@Test func overdueSkipsEvents() {
    let t = parsedTasks(["2:00pm class @due(2026-10-01)", "[] late @due(2026-10-01)"])
    #expect(overdueTasks(t, now: day(2026, 10, 5)).map { $0.task.text } == ["late"])
}

@Test func finalizeTreatsEventsLikeTasks() {
    let fixed = day(2026, 10, 5)
    #expect(finalizeLine("9:00 class", now: fixed) == "9:00 class @created(2026-10-05) @due(2026-10-05)")
}

@Test func finalizePromotesNilDueWhenTimeAppears() {
    let fixed = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 18, hour: 12))!
    let once = finalizeLine("[] 9:00 @created(2026-10-18) @due(nil)", now: fixed)
    #expect(once == "[] 9:00 @created(2026-10-18) @due(2026-10-18)")
    #expect(finalizeLine(once, now: fixed) == once)
}

@Test func finalizeKeepsNilDueWithoutTime() {
    let fixed = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 18, hour: 12))!
    let line = "[] lunch @created(2026-10-18) @due(nil)"
    #expect(finalizeLine(line, now: fixed) == line)
}

@Test func finalizeKeepsExplicitDueWhenTimeAppears() {
    let fixed = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 18, hour: 12))!
    let line = "[] 9:00 @created(2026-10-18) @due(2026-10-25)"
    #expect(finalizeLine(line, now: fixed) == line)
}

private func tempStore() throws -> (NoteStore, URL) {
    let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return (NoteStore(directory: dir), dir)
}

@Test func createNoteRejectsCaseInsensitiveDuplicate() throws {
    let (store, _) = try tempStore()
    _ = try store.createNote(named: "Calc")
    #expect(throws: NoteNameError.alreadyExists) { try store.createNote(named: "calc") }
}

@Test func createNoteTrimsAndReturnsName() throws {
    let (store, _) = try tempStore()
    #expect(try store.createNote(named: "  Calc  ") == "Calc")
}

@Test func createNoteRejectsBadNames() throws {
    let (store, _) = try tempStore()
    let bad = ["", "   ", "a/b", "../x", ".hidden", "a:b", "a\\b", "a\nb", String(repeating: "a", count: 101)]
    for name in bad {
        #expect(throws: NoteNameError.self) { try store.createNote(named: name) }
    }
}

@Test func existingNoteStillSaves() throws {
    let (store, _) = try tempStore()
    try store.write("one", to: "Today")
    try store.write("two", to: "Today")
    #expect(try store.read("Today") == "two")
}

@Test func writeCannotEscapeFolder() throws {
    let (store, dir) = try tempStore()
    let marker = "escape-\(UUID().uuidString)"
    let outside = dir.deletingLastPathComponent().appendingPathComponent("\(marker).md")
    defer { try? FileManager.default.removeItem(at: outside) }
    
    #expect(throws: NoteNameError.invalidCharacters) { try store.write("x", to: "../\(marker)") }
    #expect(!FileManager.default.fileExists(atPath: outside.path))
}

@Test func readCannotEscapeFolder() throws {
    let (store, _) = try tempStore()
    #expect(throws: NoteNameError.invalidCharacters) { _ = try store.read("../anything") }
}
