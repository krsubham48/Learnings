import Foundation
import LearningsCore

// MARK: Rules

extension Syllabus {
    /// What breaks the rules, in words Claude can act on. Without modules, only the checklist is checked.
    public func issues() -> [ValidationIssue] {
        var found: [ValidationIssue] = []
        func add(_ path: String, _ message: String) { found.append(ValidationIssue(path: path, message: message)) }
        func checkIDs(_ ids: [String], _ kind: String) {
            var seen: Set<String> = []
            for id in ids {
                if !id.isSafeID { add("\(kind) \(id)", "an id can only have \(String.safeIDRule)") }
                if !seen.insert(id).inserted { add("\(kind) \(id)", "this id is used more than once") }
            }
        }
        checkIDs(sources.map(\.id), "source")
        checkIDs(items.map(\.id), "item")
        let sourceIDs = Set(sources.map(\.id)), itemIDs = Set(items.map(\.id))

        if sources.count < 3 { add("sources", "needs at least 3 sources") }
        if !sources.contains(where: { [.official, .standard].contains($0.kind) }) { add("sources", "needs at least one that is official or a standard") }
        for source in sources {
            if !source.url.isWeb { add("source \(source.id)", "its address must start with https") }
            if source.sections.isEmpty { add("source \(source.id)", "its table of contents is missing") }
            for section in source.sections {
                for item in section.items where !itemIDs.contains(item) {
                    add("source \(source.id)", "section '\(section.title)' leads to '\(item)', which is not on the checklist")
                }
                if section.items.isEmpty, section.skipped?.isBlank != false {
                    add("source \(source.id)", "section '\(section.title)' of '\(source.id)' leads to no item and has no reason in skipped")
                }
            }
        }
        for item in items {
            if item.text.isBlank { add("item \(item.id)", "its text is empty") }
            // One the person added has no source, and is taught by the lesson they added it with.
            if item.sources.isEmpty { add("item \(item.id)", "has no source") }
            for source in item.sources where !sourceIDs.contains(source) { add("item \(item.id)", "names the source '\(source)', which does not exist") }
        }
        for level in LevelID.allCases where !items.contains(where: { $0.level == level }) { add("items", "there are none for the level \(level.rawValue)") }
        return modules.isEmpty ? found : found + lessonIssues(itemIDs)
    }

    private func lessonIssues(_ itemIDs: Set<String>) -> [ValidationIssue] {
        var found: [ValidationIssue] = []
        func add(_ path: String, _ message: String) { found.append(ValidationIssue(path: path, message: message)) }
        for (kind, ids) in [("module", modules.map(\.id)), ("lesson", lessons.map(\.id))] {
            for id in ids where !id.isSafeID { add("\(kind) \(id)", "an id can only have \(String.safeIDRule)") }
            for (id, count) in Dictionary(grouping: ids, by: \.self).mapValues(\.count).sorted(by: { $0.key < $1.key }) where count > 1 {
                add("\(kind) \(id)", "this id is used more than once")
            }
        }
        for level in LevelID.allCases where !modules.contains(where: { $0.level == level && !$0.lessons.isEmpty }) {
            add("modules", "there are no lessons for the level \(level.rawValue)")
        }
        for module in modules where !(1...7).contains(module.lessons.count) { add("module \(module.id)", "has \(module.lessons.count) lessons; it needs 1 to 7 lessons") }

        let position = Dictionary(lessons.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (index, lesson) in lessons.enumerated() {
            let path = "lesson \(lesson.id)"
            if lesson.title.isBlank || lesson.goal.isBlank { add(path, "its title or goal is empty") }
            if !(1...6).contains(lesson.items.count) { add(path, "teaches \(lesson.items.count) items; it must teach 1 to 6") }
            if !(5...10).contains(lesson.minutes) { add(path, "must take 5 to 10 minutes") }
            for item in lesson.items where !itemIDs.contains(item) { add(path, "teaches '\(item)', which is not on the checklist") }
            for needed in lesson.dependsOn {
                if let place = position[needed] {
                    if place >= index { add(path, "depends on '\(needed)', which must come before it") }
                } else {
                    add(path, "depends on '\(needed)', which is not a lesson")
                }
            }
        }
        if items.count >= 20, lessons.count * 5 > items.count * 2 {
            add("lessons", "\(lessons.count) lessons for \(items.count) items is too many, because nobody has time for it; combine items that belong together into at most \(items.count / 3)")
        }
        let essential = lessons.count(where: \.essential)
        if essential == 0 { add("lessons", "none is marked as essential") }
        if essential * 2 > lessons.count { add("lessons", "\(essential) of \(lessons.count) are essential; at most half may be") }
        let taught = Set(lessons.flatMap(\.items))
        for item in items where item.leftOut != true && !taught.contains(item.id) { add("item \(item.id)", "no lesson teaches it") }
        return found
    }
}

extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}

// MARK: Changes by the person

extension Syllabus {
    private func place(of id: String) -> (module: Int, lesson: Int)? {
        for (m, module) in modules.enumerated() { if let l = module.lessons.firstIndex(where: { $0.id == id }) { return (m, l) } }
        return nil
    }

    public mutating func remove(lesson id: String) {
        guard let place = place(of: id) else { return }
        let removed = modules[place.module].lessons.remove(at: place.lesson)
        // Whoever needed it still needs what came before it.
        changeLessons { lesson in
            guard let index = lesson.dependsOn.firstIndex(of: id) else { return }
            lesson.dependsOn.replaceSubrange(index...index, with: removed.dependsOn.filter { !lesson.dependsOn.contains($0) })
        }
        modules.removeAll(where: \.lessons.isEmpty)
        let taught = Set(lessons.flatMap(\.items))
        for index in items.indices where removed.items.contains(items[index].id) && !taught.contains(items[index].id) { items[index].leftOut = true }
    }

    /// Adds a lesson at the end of a module and returns its id.
    @discardableResult public mutating func add(title: String, goal: String, to module: String) -> String {
        guard let index = modules.firstIndex(where: { $0.id == module }) else { return "" }
        let id = title.safeID(taken: Set(lessons.map(\.id)))
        let item = id.safeID(taken: Set(items.map(\.id)))
        items.append(ChecklistItem(id: item, text: goal, level: modules[index].level, sources: []))
        modules[index].lessons.append(PlannedLesson(id: id, title: title, goal: goal, items: [item]))
        return id
    }

    /// `index` counts the lessons of the new module without the one that moves.
    public mutating func move(lesson id: String, to module: String, at index: Int) {
        guard let place = place(of: id), let target = modules.firstIndex(where: { $0.id == module }) else { return }
        let lesson = modules[place.module].lessons.remove(at: place.lesson)
        modules[target].lessons.insert(lesson, at: min(max(0, index), modules[target].lessons.count))
        modules.removeAll(where: \.lessons.isEmpty)
        var earlier: Set<String> = []
        changeLessons { lesson in
            lesson.dependsOn.removeAll { !earlier.contains($0) }
            earlier.insert(lesson.id)
        }
    }

    public mutating func setEssential(_ isEssential: Bool, lesson id: String) {
        changeLessons { if $0.id == id { $0.essential = isEssential } }
    }

    private mutating func changeLessons(_ change: (inout PlannedLesson) -> Void) {
        for m in modules.indices { for l in modules[m].lessons.indices { change(&modules[m].lessons[l]) } }
    }

    /// The file the reader opens.
    public func topic(id: String) -> Topic {
        let levels = LevelID.allCases.map { level in
            Level(level, modules: modules.filter { $0.level == level }.map { module in
                Module(module.id, title: module.title, lessons: module.lessons.map {
                    LessonRef($0.id, title: $0.title, minutes: $0.minutes, essential: $0.essential, dependsOn: $0.dependsOn)
                })
            })
        }
        return Topic(id: id, title: title, summary: summary, levels: levels.filter { !$0.modules.isEmpty })
    }
}

// MARK: Answers

extension Syllabus {
    /// Adds an answer to what is there already. Sources, sections and items it names again are replaced.
    mutating func merge(_ answer: CollectAnswer) {
        if title.isEmpty { (title, summary) = (answer.title, answer.summary) }
        for var source in answer.sources {
            let index = sources.firstIndex { $0.id == source.id }
            var sections = index.map { sources[$0].sections } ?? []
            for section in source.sections {
                if let same = sections.firstIndex(where: { $0.title == section.title }) { sections[same] = section } else { sections.append(section) }
            }
            source.sections = sections
            if let index { sources[index] = source } else { sources.append(source) }
        }
        for item in answer.items {
            if let same = items.firstIndex(where: { $0.id == item.id }) { items[same] = item } else { items.append(item) }
        }
        // A section that leads to an item is a source of it, whether or not the item says so.
        for source in sources {
            let named = Set(source.sections.flatMap(\.items))
            for index in items.indices where named.contains(items[index].id) && !items[index].sources.contains(source.id) { items[index].sources.append(source.id) }
        }
    }
}
