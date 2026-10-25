import Testing
import Foundation
@testable import GlideCore

private func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
    Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
}

private func parsedTasks(_ lines: [String], note: String = "Today") -> [NoteTask] {
    fetchTasks(lines: lines, noteName: note)
}

@Test func anyDateKeepsOnlyDatedTasks() {
    let all = parsedTasks(["[] a @due(2026-10-01)", "[] b @due(nil)", "[] c @due(2027-01-01)"])
    let result = filterByScope(all, scope: .anyDate)
    #expect(result.map { $0.task.text } == ["a", "c"])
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

@Test func carrySkipsPlainEventsKeepsRecurringEvents() {
    let lines = ["2:00pm class", "9:00 standup @weekday", "[] plain", "[x] done"]
    #expect(findNeedToCarry(lines: lines, includePlainUnchecked: true) == ["9:00 standup @weekday", "[] plain @carried"])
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
