import LearningsCore
import LearningsEngine
import LearningsUI
import SwiftUI

/// One topic's research: what is happening, what it waits for and what the person can decide.
struct ResearchView: View {
    let topic: String
    var app: AppModel
    var research: ResearchModel

    var body: some View {
        if let snapshot = research.snapshots[topic] {
            ScrollView {
                ResearchPage(topic: topic, snapshot: snapshot, app: app, research: research)
                    .frame(maxWidth: 680)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 36)
                    .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if snapshot.job.phase == .review, let syllabus = snapshot.syllabus { ReviewBar(topic: topic, syllabus: syllabus, research: research) }
            }
            .background(Color.page)
        } else {
            ContentUnavailableView("Nothing is being researched here", systemImage: "sparkles")
        }
    }
}

/// Always in sight while the syllabus is checked.
struct ReviewBar: View {
    let topic: String
    let syllabus: Syllabus
    var research: ResearchModel

    var body: some View {
        HStack(spacing: 16) {
            Text("Claude first writes one lesson for you to judge: “\(syllabus.pilot?.title ?? "")”.").foregroundStyle(.secondary)
            Spacer()
            Button("Undo") { research.undo(topic) }.disabled(!research.canUndo(topic)).keyboardShortcut("z")
            Button("Start") { Task { await research.approve(topic: topic) } }
                .buttonStyle(.borderedProminent)
                .disabled(syllabus.lessons.isEmpty)
                .accessibilityIdentifier("start-research")
        }
        .controlSize(.large)
        .padding(.horizontal, 32)
        .padding(.vertical, 14)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}

struct ResearchPage: View {
    let topic: String
    let snapshot: ResearchSnapshot
    var app: AppModel
    var research: ResearchModel

    private var job: ResearchJob { snapshot.job }

    var body: some View {
        VStack(alignment: .leading, spacing: 30) {
            VStack(alignment: .leading, spacing: 6) {
                Text(job.title).font(.largeTitle.bold())
                Text(snapshot.headline).font(.title3).foregroundStyle(.secondary).accessibilityIdentifier("research-headline")
            }
            notice
            switch job.phase {
            case .collecting, .arranging:
                steps([("Find sources and list everything they teach", 0), ("Put it into lessons", 1), ("You check the syllabus", 2)], now: job.phase == .collecting ? 0 : 1)
                Text("This takes 5 to 15 minutes. You can go on reading, or close the window.").foregroundStyle(.secondary)
            case .review:
                if let syllabus = snapshot.syllabus { SyllabusView(topic: topic, syllabus: syllabus, research: research) }
            case .pilot:
                let pilot = snapshot.syllabus?.pilot
                steps([("Gather facts", 0), ("Write “\(pilot?.title ?? "")”", 1), ("Check every claim against its source", 2), ("You judge the lesson", 3)], now: pilotStep(pilot))
            case .pilotReview: judge
            case .writing: progress
            case .finished: progress
            }
            attention
            if ![.review, .finished].contains(job.phase) { allowance }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: What it waits for

    @ViewBuilder private var notice: some View {
        switch snapshot.waiting {
        case .needsYou(let text):
            box(.danger) {
                Text(text).textSelection(.enabled)
                Button("Try again") { Task { await research.resume(topic: topic) } }.accessibilityIdentifier("try-again")
            }
        case .unmeasured:
            box(.danger) {
                Text("Claude Code didn't say how much of your allowance is used, so Learnings can't pause at your limits. If you go on without limits, research may use up the whole allowance.")
                HStack {
                    Button("Try again") { Task { await research.resume(topic: topic) } }.accessibilityIdentifier("try-again")
                    Button("Go on without limits") { Task { await research.goOnUnmeasured(topic: topic) } }
                }
            }
        case .usage(let until, let reason) where !job.isPaused:
            box(.control) { Text("\(reason) It goes on by itself \(until.spoken()).") }
        case .retry(let at, let reason) where !job.isPaused:
            box(.control) { Text("\(reason) It tries again \(at.spoken()).") }
        default:
            if job.isPaused {
                box(.control) {
                    Text(snapshot.running.isEmpty ? "Paused. Nothing is running." : "What is running now is still finished. Then it pauses.")
                    Button("Go on") { Task { await research.resume(topic: topic) } }
                }
            }
        }
    }

    private func box(_ tone: Tone, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tone.color.opacity(0.12), in: .rect(cornerRadius: 10))
    }

    // MARK: Steps

    private func pilotStep(_ pilot: PlannedLesson?) -> Int {
        guard let pilot else { return 0 }
        return job.step(pilot.id) == .drafted ? 2 : job.researched.contains(pilot.id) ? 1 : 0
    }

    private func steps(_ steps: [(String, Int)], now: Int) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(steps, id: \.1) { text, index in
                HStack(spacing: 12) {
                    Group {
                        if index == now, !snapshot.running.isEmpty {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: index < now ? "checkmark.circle.fill" : "circle").foregroundStyle(index < now ? Tone.success.color : .secondary)
                        }
                    }
                    .frame(width: 20)
                    Text(text).foregroundStyle(index > now ? .secondary : .primary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(index < now ? "done" : index == now ? "now" : "later")
            }
        }
    }

    // MARK: Judging the first lesson

    @ViewBuilder private var judge: some View {
        let left = snapshot.lessonCount - 1
        if let pilot = snapshot.syllabus?.pilot {
            VStack(alignment: .leading, spacing: 14) {
                Text("“\(pilot.title)” is ready. Read it and decide whether the other \(left) lessons should be like this. If something is wrong, report it at the end of the lesson before you go on.")
                Button("Read the lesson") { app.selection = LessonKey(topic: topic, lesson: pilot.id) }.controlSize(.large).accessibilityIdentifier("read-pilot")
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("What the other \(left) lessons need").font(.headline)
                if let estimate = snapshot.estimate {
                    ForEach(estimate.sentences(limits: research.settings.limits), id: \.self) { Text($0) }
                    Text("Measured on one lesson, so this is rough. Other use of Claude at the same time counts too.").font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("There is no estimate, because the first lesson didn't get finished.").foregroundStyle(.secondary)
                }
            }
            Button("Write the other \(left) lessons") { Task { await research.continueAfterPilot(topic: topic) } }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!snapshot.running.isEmpty)
                .accessibilityIdentifier("continue-research")
        }
    }

    // MARK: Writing

    private var progress: some View {
        VStack(alignment: .leading, spacing: 18) {
            ProgressView(value: Double(snapshot.finished), total: Double(max(1, snapshot.lessonCount)))
                .accessibilityLabel("\(snapshot.finished) of \(snapshot.lessonCount) lessons are ready")
            ForEach(snapshot.running, id: \.self) { task in
                HStack(spacing: 12) {
                    ProgressView().controlSize(.small).frame(width: 20)
                    Text(snapshot.text(task))
                }
            }
            HStack {
                if job.phase == .writing, !job.isPaused { Button("Pause", systemImage: "pause") { Task { await research.pause(topic: topic) } } }
                Button("Show what is covered", systemImage: "checklist") { app.place = .coverage(topic) }
            }
        }
    }

    // MARK: Attention

    @ViewBuilder private var attention: some View {
        if !snapshot.needsAttention.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Lessons that need attention").font(.headline)
                    Text("Claude tried more than once and something is still not right.").foregroundStyle(.secondary)
                }
                ForEach(snapshot.needsAttention) { lesson in
                    let key = LessonKey(topic: topic, lesson: lesson.id)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(lesson.title).fontWeight(.medium)
                        Text(job.lessons[lesson.id]?.note ?? "").font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        HStack {
                            Button("Write it again") { Task { await research.retry(key) } }
                            if case .ready = app.state(of: key) { Button("Read it anyway") { app.selection = key } }
                        }
                    }
                }
            }
        }
    }

    // MARK: Allowance

    @ViewBuilder private var allowance: some View {
        if let usage = snapshot.usage, usage.fiveHour != nil || usage.weekly != nil {
            VStack(alignment: .leading, spacing: 12) {
                Text("Your Claude allowance").font(.headline)
                window("5 hours", usage.fiveHour, limit: research.settings.limits.fiveHour)
                window("This week", usage.weekly, limit: research.settings.limits.weekly)
            }
        }
    }

    @ViewBuilder private func window(_ name: String, _ window: UsageWindow?, limit: Double) -> some View {
        if let window {
            let percent = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(0))
            ProgressView(value: min(1, window.used)) {
                HStack {
                    Text(name)
                    Spacer()
                    Text("\(window.used.formatted(percent)) used").monospacedDigit()
                }
            } currentValueLabel: {
                Text("Pauses at \(limit.formatted(percent)). Starts again \(window.resetsAt.spoken()).")
            }
        }
    }
}
