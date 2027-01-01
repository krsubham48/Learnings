import Foundation

/// One broken rule, with where it is and what to change. Sent back to Claude when it wrote the lesson.
public struct ValidationIssue: Equatable, Sendable {
    /// Like "how[2].visual.steps[1]".
    public var path: String
    public var message: String

    public init(path: String, message: String) {
        self.path = path
        self.message = message
    }
}

public enum LessonValidator {
    public static func issues(in lesson: Lesson, ref: LessonRef, mediaFolder: URL?) -> [ValidationIssue] {
        var check = Checker(mediaFolder: mediaFolder)
        check.ids(lesson, ref)
        check.shape(lesson)
        check.length(lesson)
        for section in lesson.sections {
            for (index, block) in section.blocks.enumerated() { check.block(block, at: "\(section.name)[\(index)]") }
        }
        check.quiz(lesson.quiz)
        for (index, source) in lesson.sources.enumerated() { check.link(source.url, at: "sources[\(index)]") }
        return check.found
    }

    public static func issues(in topic: Topic) -> [ValidationIssue] {
        var check = Checker(mediaFolder: nil)
        let lessons = topic.lessons
        check.unique(lessons.map { ("lessons", $0.id) })
        let byID = Dictionary(lessons.map { ($0.id, $0) }) { first, _ in first }
        for lesson in lessons {
            check.require(lesson.id.isSafeID, lesson.id, "an id can only have \(String.safeIDRule)")
            for id in lesson.dependsOn where byID[id] == nil {
                check.add(lesson.id, "'\(id)' is not a lesson in this topic")
            }
            check.require((1...10).contains(lesson.minutes), lesson.id, "must take 1 to 10 minutes")
        }

        // Peel off lessons whose prerequisites are all settled. Whatever is left is in a loop.
        var left = lessons
        var settled: Set<String> = []
        while let index = left.firstIndex(where: { $0.dependsOn.allSatisfy { settled.contains($0) || byID[$0] == nil } }) {
            settled.insert(left.remove(at: index).id)
        }
        check.require(left.isEmpty, "lessons", "these depend on each other: \(left.map(\.id).joined(separator: ", "))")
        return check.found
    }
}

private struct Checker {
    var mediaFolder: URL?
    var found: [ValidationIssue] = []

    init(mediaFolder: URL?) {
        self.mediaFolder = mediaFolder
    }

    mutating func add(_ path: String, _ message: String) {
        found.append(ValidationIssue(path: path, message: message))
    }

    mutating func require(_ isFine: Bool, _ path: String, _ message: String) {
        if !isFine { add(path, message) }
    }

    mutating func unique(_ ids: [(path: String, id: String)]) {
        var seen: Set<String> = []
        for (path, id) in ids where !seen.insert(id).inserted {
            add(path, "the id '\(id)' is used more than once")
        }
    }

    /// Lesson text knows bold, italics, `code` and links. HTML would show up as it is written.
    mutating func plain(_ text: String, at path: String) {
        let tag = /<\/?(a|b|br|code|div|em|h[1-6]|i|img|li|ol|p|pre|span|strong|sub|sup|table|td|tr|u|ul)\b[^>]*>/.ignoresCase()
        if let found = text.replacing(/`[^`]*`/, with: "").firstMatch(of: tag) {
            add(path, "'\(found.output.0)' would be shown as plain text; use **bold**, *italics* or `code`")
        }
    }

    mutating func link(_ url: URL, at path: String) {
        require(url.isWeb, path, "links must start with https")
    }

    // MARK: Whole lesson

    mutating func ids(_ lesson: Lesson, _ ref: LessonRef) {
        require(lesson.id == ref.id, "id", "'\(lesson.id)' does not match '\(ref.id)' in the topic")
        var all: [(String, String)] = []
        for section in lesson.sections {
            all += section.blocks.enumerated().map { ("\(section.name)[\($0)]", $1.id) }
        }
        all += lesson.quiz.enumerated().map { ("quiz[\($0)]", $1.id) }
        all += lesson.cards.enumerated().map { ("cards[\($0)]", $1.id) }
        all += lesson.sources.enumerated().map { ("sources[\($0)]", $1.id) }
        unique(all)
    }

    mutating func shape(_ lesson: Lesson) {
        require((1...4).contains(lesson.outcomes.count), "outcomes", "needs 1 to 4 outcomes")
        require(!lesson.why.isEmpty, "why", "is empty")
        require(!lesson.example.isEmpty, "example", "is empty")
        require(!lesson.pitfalls.isEmpty, "pitfalls", "is empty")
        require(lesson.how.contains { $0.content.typeName == "visual" }, "how", "needs at least one visual")
        require(!lesson.sources.isEmpty, "sources", "needs at least 1 source")
        require((3...6).contains(lesson.quiz.count), "quiz", "needs 3 to 6 questions")
    }

    mutating func length(_ lesson: Lesson) {
        require(!lesson.point.isBlank, "point", "is empty")
        plain(lesson.point, at: "point")
        for (index, outcome) in lesson.outcomes.enumerated() { plain(outcome, at: "outcomes[\(index)]") }
        require(lesson.point.wordCount <= 30, "point", "must be at most 30 words")
        let words = lesson.point.wordCount + lesson.outcomes.map(\.wordCount).reduce(0, +)
            + lesson.sections.filter { $0.name != "deeper" }.flatMap(\.blocks).map(\.content.wordCount).reduce(0, +)
        require(words <= 1400, "lesson", "has \(words) words outside Go deeper; at most 1400 fit in 10 minutes")
    }

    // MARK: Blocks

    mutating func block(_ block: Block, at path: String) {
        for text in block.content.texts { plain(text, at: path) }
        switch block.content {
        case .paragraph(let text):
            require(text.wordCount <= 90, path, "a paragraph can have at most 90 words, this has \(text.wordCount)")
        case .code(let code):
            for line in code.highlight where !(1...code.code.lineCount).contains(line) {
                add(path, "can't highlight line \(line) of \(code.code.lineCount)")
            }
        case .table(let table):
            require(table.header.count <= 5, path, "a table can have at most 5 columns")
            for (index, row) in table.rows.enumerated() where row.count != table.header.count {
                add(path, "row \(index + 1) has \(row.count) cells, the header has \(table.header.count)")
            }
        case .image(let image):
            self.image(image, at: path)
        case .video(let video):
            link(video.url, at: path)
        case .visual(let visual):
            require((1...10).contains(visual.steps.count), path + ".visual", "needs 1 to 10 steps, has \(visual.steps.count)")
            self.visual(visual, at: path + ".visual")
        case .heading, .callout, .terminal, .steps, .term:
            break
        }
    }

    mutating func image(_ image: ImageBlock, at path: String) {
        require(!image.credit.isBlank && !image.licence.isBlank, path, "an image needs credit and licence")
        guard image.isInMedia else { return add(path, "'\(image.file)' must be a plain file name inside media") }
        let exists = mediaFolder.flatMap(image.location).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        require(exists, path, "the image '\(image.file)' was not found in media")
    }

    // MARK: Quiz

    mutating func quiz(_ questions: [Question]) {
        for (index, question) in questions.enumerated() {
            let path = "quiz[\(index)]"
            require(!question.explanation.isBlank, path, "needs an explanation")
            for text in [question.prompt, question.explanation] + question.body.options.flatMap({ [$0.text, $0.explanation] }) { plain(text, at: path) }
            options(of: question, at: path)
            switch question.body {
            case .order(let items):
                require(items.count >= 3, path, "needs at least 3 items")
                unique(items.map { (path, $0.id) })
                // Nobody could tell which of two equal lines comes first.
                different(items.map(\.text), at: path)
            case .match(let pairs):
                require(pairs.count >= 3, path, "needs at least 3 pairs")
                unique(pairs.map { (path, $0.id) })
                different(pairs.map(\.left), at: path)
                different(pairs.map(\.right), at: path)
            case .complete(let template, let accepted):
                require(template.components(separatedBy: "___").count == 2, path, "the template needs exactly one ___")
                require(!accepted.allSatisfy(\.isBlank), path, "needs at least one accepted answer")
            case .tapDiagram(let visual, let correct, let notes):
                self.visual(visual, at: path + ".visual")
                require(!correct.isEmpty, path, "needs a correct part")
                known(correct + notes.keys.sorted(), in: visual, at: path)
                let visible = visual.state(at: 0).visible
                for id in correct where visual.elementIDs.contains(id) {
                    if !visual.kind.tappableIDs.contains(id) {
                        add(path, "'\(id)' can't be tapped in this kind of visual")
                    } else if !visible.contains(id) {
                        add(path, "'\(id)' is hidden at the first step, so nobody can tap it")
                    }
                }
            case .single, .multiple, .predict, .diagnose: break
            }
        }
    }

    private mutating func different(_ texts: [String], at path: String) {
        var seen: Set<String> = []
        for text in texts where !seen.insert(text).inserted { add(path, "'\(text)' is there twice; each must be different") }
    }

    private mutating func options(of question: Question, at path: String) {
        let options = question.body.options
        let correct = options.count(where: \.correct)
        switch question.body {
        case .single, .predict, .diagnose:
            require(options.count >= 2, path, "needs at least 2 options")
            require(correct == 1, path, "needs exactly 1 correct option, has \(correct)")
        case .multiple:
            require(correct >= 1 && correct < options.count, path, "needs at least 1 correct and 1 wrong option")
        case .order, .match, .complete, .tapDiagram:
            return
        }
        unique(options.map { (path, $0.id) })
        for (index, option) in options.enumerated() {
            require(!option.explanation.isBlank, "\(path).options[\(index)]", "needs an explanation")
        }
    }

    // MARK: Visuals

    mutating func visual(_ visual: Visual, at path: String) {
        unique(visual.elementIDs.map { (path, $0) })
        let edges = if case .scene(let scene) = visual.kind { Set(scene.edges.map(\.id)) } else { Set<String>() }
        for element in visual.kind.elements where element.label.isBlank && !edges.contains(element.id) {
            add(path, "'\(element.id)' needs a label")
        }
        for (index, step) in visual.steps.enumerated() {
            let stepPath = "\(path).steps[\(index)]"
            require(!step.caption.isBlank, stepPath, "the caption is empty")
            plain(step.caption, at: stepPath)
            require(step.caption.count <= 140, stepPath, "a caption can have at most 140 characters, this has \(step.caption.count)")
            known(step.show + step.hide + step.highlight + step.relabel.map(\.id), in: visual, at: stepPath)
            for move in step.moves where !edges.contains(move.edge) {
                add(stepPath, "'\(move.edge)' is not an edge, so nothing can move along it")
            }
        }

        switch visual.kind {
        case .scene(let scene):
            self.scene(scene, visual, at: path)
        case .sequence(let sequence):
            known(sequence.messages.flatMap { [$0.from, $0.to] }, in: visual, at: path)
        case .grid(let grid):
            require(grid.fillsWholeRows, path, "the cell spans must add up to whole rows of \(grid.columns)")
        case .timeline(let timeline):
            for bar in timeline.lanes.flatMap(\.bars) where !(0 <= bar.start && bar.start < bar.end && bar.end <= timeline.end) {
                add(path, "'\(bar.id)' must start before it ends, between 0 and \(timeline.end)")
            }
            for marker in timeline.markers where !(0...max(0, timeline.end)).contains(marker.at) {
                add(path, "'\(marker.id)' must be between 0 and \(timeline.end.formatted())")
            }
        case .chart(let chart):
            for series in chart.series { require(series.points.count >= 2, path, "'\(series.id)' needs at least 2 points") }
        case .codeWalk(let walk):
            for note in walk.notes where !(1 <= note.from && note.from <= note.to && note.to <= walk.code.lineCount) {
                add(path, "'\(note.id)' points outside the code, which has \(walk.code.lineCount) lines")
            }
        case .layers, .tree:
            break
        }
    }

    private mutating func scene(_ scene: SceneVisual, _ visual: Visual, at path: String) {
        known(scene.edges.flatMap { [$0.from, $0.to] }, in: visual, at: path)
        var boxes = 0
        var deepest = 0
        func walk(_ items: [SceneItem], depth: Int) {
            for item in items {
                deepest = max(deepest, depth)
                if item.children.isEmpty { boxes += 1 }
                walk(item.children, depth: depth + 1)
            }
        }
        walk(scene.items, depth: 1)
        require(boxes <= 12, path, "a scene can have at most 12 boxes, this has \(boxes)")
        require(deepest <= 3, path, "a scene can be at most 3 levels deep, this is \(deepest)")
        let relabels = visual.steps.flatMap(\.relabel).map(\.label)
        for label in visual.kind.elements.map(\.label) + relabels where label.count > 28 {
            add(path, "'\(label)' is too long; a label can have at most 28 characters")
        }
    }

    private mutating func known(_ ids: [String], in visual: Visual, at path: String) {
        let all = Set(visual.elementIDs)
        for id in ids where !all.contains(id) { add(path, "'\(id)' is not part of this visual") }
    }
}

extension GridVisual {
    /// Cells grouped into rows, or nil when a span crosses the end of a row.
    public var rows: [[Cell]]? {
        var rows: [[Cell]] = []
        var row: [Cell] = []
        var used = 0
        for cell in cells {
            guard cell.span >= 1, used + cell.span <= columns else { return nil }
            row.append(cell)
            used += cell.span
            if used == columns {
                rows.append(row)
                (row, used) = ([], 0)
            }
        }
        return row.isEmpty ? rows : nil
    }

    fileprivate var fillsWholeRows: Bool { rows != nil }
}

extension BlockContent {
    /// Text that is drawn with bold, italics, code and links.
    var texts: [String] {
        switch self {
        case .heading(let text), .paragraph(let text), .callout(_, let text): [text]
        case .steps(let items): items
        case .term(let term, let definition): [term, definition]
        case .table(let table): table.header + table.rows.flatMap(\.self)
        case .video(let video): [video.why]
        case .code, .terminal, .image, .visual: []
        }
    }

    /// Words a person reads. Code and terminal output are looked at, not read through.
    var wordCount: Int {
        switch self {
        case .heading(let text), .paragraph(let text), .callout(_, let text): text.wordCount
        case .steps(let items): items.map(\.wordCount).reduce(0, +)
        case .term(let term, let definition): term.wordCount + definition.wordCount
        case .table(let table): (table.header + table.rows.flatMap(\.self)).map(\.wordCount).reduce(0, +)
        case .visual(let visual): visual.steps.map(\.caption.wordCount).reduce(0, +)
        case .video(let video): video.why.wordCount
        case .code, .terminal, .image: 0
        }
    }
}

extension String {
    public static let safeIDRule = "small letters, numbers and dashes, at most 60"

    /// Ids become file names, and they may come from Claude.
    public var isSafeID: Bool { count <= 60 && wholeMatch(of: /[a-z0-9]+(-[a-z0-9]+)*/) != nil }

    var wordCount: Int { split(whereSeparator: \.isWhitespace).count }
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
    var lineCount: Int { split(separator: "\n", omittingEmptySubsequences: false).count }
}
