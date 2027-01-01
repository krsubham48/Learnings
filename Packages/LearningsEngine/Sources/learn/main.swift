import Foundation
import LearningsCore
import LearningsEngine

// Runs one research step from the terminal, on the same files as the app.
//   swift run learn syllabus "Docker" [--again] [--support-dir <folder>]
// --again arranges the lessons once more, from the same checklist.

func stop(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

var arguments = Array(CommandLine.arguments.dropFirst())
var support = URL.applicationSupportDirectory.appending(path: "Learnings")
if let flag = arguments.firstIndex(of: "--support-dir"), arguments.indices.contains(flag + 1) {
    support = URL(filePath: arguments[flag + 1])
    arguments.removeSubrange(flag...flag + 1)
}
let again = arguments.contains("--again")
arguments.removeAll { $0 == "--again" }
guard arguments.count == 2, arguments[0] == "syllabus" else { stop("Use: learn syllabus <topic>") }
guard let program = ClaudeCLI.find(chosen: nil) else { stop("Claude isn't installed.") }

let title = arguments[1], id = title.safeID()
let store = JobStore(folder: support.appending(path: "Topics/\(id)/research"))
let claude = ClaudeCLI(executable: program, workFolder: FileManager.default.temporaryDirectory, privateWords: await ClaudeCLI.privateWords(executable: program))
let today = Date.now.formatted(.iso8601.year().month().day())
let steps = Steps(claude: claude, models: Models(), store: store, today: today, onUsage: { usage in
    print("allowance used: 5-hour \(usage.fiveHour?.used ?? -1), week \(usage.weekly?.used ?? -1)")
})
setvbuf(stdout, nil, _IOLBF, 0)
do {
    var job = try store.loadJob() ?? ResearchJob(topic: id, title: title, focus: "")
    if again, job.phase == .review { job.phase = .arranging }
    guard [.collecting, .arranging].contains(job.phase) else { stop("\(title) already has a syllabus.") }
    let collected = try await steps.collect(topic: title, focus: job.focus)
    print("\(collected.sources.count) sources, \(collected.items.count) items")
    job.phase = .arranging
    try store.save(job, as: "job")
    let syllabus = try await steps.arrange(collected, focus: job.focus)
    try store.save(syllabus, as: "syllabus")
    job.phase = .review
    try store.save(job, as: "job")
    print("\(syllabus.modules.count) modules, \(syllabus.lessons.count) lessons")
} catch let problem as StepProblem {
    stop("\(problem.issues.count) faults are left:\n" + problem.issues.map { "- \($0.path): \($0.message)" }.joined(separator: "\n"))
} catch {
    stop("\(error)")
}
for run in store.runs() { print("\(run.step): \(run.cost.formatted(.number.precision(.fractionLength(2)))) in \(Int(run.seconds)) s") }
