import Foundation

public func expandTasksAsNoteTasks(
    lines: [String],
    noteName: String,
    from start: Date,
    to end: Date,
    fallbackAnchor: Date,
    calendar: Calendar = .current
) -> [NoteTask] {
    generateOccurrences(
        lines: lines,
        noteName: noteName,
        from: start,
        to: end,
        fallbackAnchor: fallbackAnchor,
        calendar: calendar
    ).map { occurrence in
        var occurrenceTask = occurrence.task
        occurrenceTask.dueDate = occurrence.occurrenceDate

        return NoteTask(
            line: occurrence.sourceLine,
            task: occurrenceTask,
            noteName: occurrence.sourceNoteName,
            lineIndex: occurrence.sourceLineIndex
        )
    }
}
