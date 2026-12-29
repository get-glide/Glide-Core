import Foundation

public struct TaskOccurrence {
    public let sourceLine: String
    public let sourceNoteName: String
    public let sourceLineIndex: Int
    public let occurrenceDate: Date
    public let task: TaskLine

    public init(
        sourceLine: String,
        sourceNoteName: String,
        sourceLineIndex: Int,
        occurrenceDate: Date,
        task: TaskLine
    ) {
        let calendar = Calendar.current
        self.sourceLine = sourceLine
        self.sourceNoteName = sourceNoteName
        self.sourceLineIndex = sourceLineIndex
        self.occurrenceDate = calendar.startOfDay(for: occurrenceDate)

        var occurrenceTask = task
        occurrenceTask.checked = task.recurrence == .none
            ? task.checked
            : task.isCompleted(on: occurrenceDate)
        self.task = occurrenceTask
    }

    public var occurrenceID: String {
        let formatter = makeTagDateFormatter()
        return "\(sourceNoteName)#\(sourceLineIndex)#\(formatter.string(from: occurrenceDate))"
    }

    public var railID: String { occurrenceID }
}
