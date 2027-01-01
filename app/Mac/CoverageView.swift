import LearningsCore
import LearningsEngine
import LearningsUI
import SwiftUI

/// Shows that nothing was forgotten: each thing to learn, where it comes from and which lesson teaches it.
struct CoverageView: View {
    let topic: String
    var app: AppModel
    var research: ResearchModel

    var body: some View {
        if let snapshot = research.snapshots[topic], let syllabus = snapshot.syllabus {
            ScrollView {
                CoveragePage(topic: topic, title: snapshot.job.title, rows: Coverage.rows(syllabus, snapshot.job)) { app.selection = LessonKey(topic: topic, lesson: $0) }
                    .frame(maxWidth: 680)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 36)
                    .frame(maxWidth: .infinity)
            }
            .background(Color.page)
        } else {
            ContentUnavailableView("There is no checklist yet", systemImage: "checklist")
        }
    }
}

struct CoveragePage: View {
    enum Filter: String, CaseIterable { case all = "All", open = "Not covered", leftOut = "Left out" }

    let topic: String
    let title: String
    let rows: [CoverageRow]
    let open: (String) -> Void
    @State private var filter: Filter

    init(topic: String, title: String, rows: [CoverageRow], filter: Filter = .all, open: @escaping (String) -> Void) {
        (self.topic, self.title, self.rows, self.open) = (topic, title, rows, open)
        _filter = State(initialValue: filter)
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text("What \(title) covers").font(.largeTitle.bold())
                Text(summary).font(.title3).foregroundStyle(.secondary).accessibilityIdentifier("coverage-summary")
            }
            Picker("Show", selection: $filter) { ForEach(Filter.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).labelsHidden().fixedSize()
            let shown = rows.filter(isShown)
            if shown.isEmpty { Text("Nothing here.").foregroundStyle(.secondary) }
            ForEach(LevelID.allCases, id: \.self) { level in
                let rows = shown.filter { $0.item.level == level }
                if !rows.isEmpty {
                    Text(level.title).font(.title2.bold())
                    ForEach(rows) { row($0) }
                }
            }
        }
    }

    private var summary: String {
        let counts = Dictionary(grouping: rows, by: \.status.kind).mapValues(\.count)
        return [
            "\(counts["covered"] ?? 0) of \(rows.count) covered", counts["waiting"].map { "\($0) not written yet" }, counts["missing"].map { "\($0) missing" }, counts["leftOut"].map { "\($0) left out by you" },
        ].compactMap(\.self).joined(separator: ", ") + "."
    }

    private func isShown(_ row: CoverageRow) -> Bool {
        switch filter {
        case .all: true
        case .open: ["waiting", "missing"].contains(row.status.kind)
        case .leftOut: row.status == .leftOut
        }
    }

    private func row(_ row: CoverageRow) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: row.status.symbol).foregroundStyle(row.status.tone.color).frame(width: 18).accessibilityLabel(row.status.text)
            VStack(alignment: .leading, spacing: 4) {
                Text(row.item.text).fixedSize(horizontal: false, vertical: true)
                if row.status != .covered { Text(row.status.text).font(.callout).foregroundStyle(row.status.tone.color) }
                ForEach(row.lessons) { lesson in
                    Button(lesson.title) { open(lesson.id) }.buttonStyle(.link).font(.callout)
                }
                Text(row.sources.isEmpty ? "Added by you" : row.sources.map(\.title).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

extension CoverageStatus {
    fileprivate var kind: String {
        switch self {
        case .covered: "covered"
        case .notWrittenYet: "waiting"
        case .leftOut: "leftOut"
        case .missing: "missing"
        }
    }

    fileprivate var text: String {
        switch self {
        case .covered: "Covered"
        case .notWrittenYet: "Not written yet"
        case .leftOut: "Left out by you"
        case .missing(let why): "Missing: \(why)"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .covered: "checkmark.circle.fill"
        case .notWrittenYet: "circle"
        case .leftOut: "minus.circle"
        case .missing: "exclamationmark.circle.fill"
        }
    }

    fileprivate var tone: Tone {
        switch self {
        case .covered: .success
        case .notWrittenYet, .leftOut: .neutral
        case .missing: .danger
        }
    }
}
