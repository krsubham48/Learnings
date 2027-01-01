import Foundation

/// The shape each step's answer must have, as JSON Schema. Parts used by several are in `definitions.json`.
enum AnswerFormat: String, CaseIterable {
    case collect = "syllabus-collect", arrange = "syllabus-arrange", sources, lesson, factcheck, gaps
    /// Only the parts of a lesson that change.
    case lessonChanges = "lesson-changes"

    var schema: String {
        get throws {
            var schema = try Self.load(self == .lessonChanges ? "lesson" : rawValue)
            var all = try Self.load("definitions")["$defs"] as? [String: Any] ?? [:]
            if self == .lessonChanges { schema["required"] = ["lesson"] }
            if [.lessonChanges, .factcheck].contains(self), var lesson = all["lesson"] as? [String: Any] {
                lesson["required"] = [String]()
                lesson["description"] = "Only the parts that change, each of them complete. What is left out stays as it is."
                all["lesson"] = lesson
            }
            var used: [String: Any] = [:]
            func follow(_ value: Any) {
                if let object = value as? [String: Any] {
                    if let name = (object["$ref"] as? String)?.split(separator: "/").last.map(String.init), used[name] == nil, let part = all[name] {
                        used[name] = part
                        follow(part)
                    }
                    object.values.forEach(follow)
                } else if let list = value as? [Any] {
                    list.forEach(follow)
                }
            }
            follow(schema)
            if !used.isEmpty { schema["$defs"] = used }
            let data = try JSONSerialization.data(withJSONObject: schema, options: [.sortedKeys, .withoutEscapingSlashes])
            return String(decoding: data, as: UTF8.self)
        }
    }

    private static func load(_ name: String) throws -> [String: Any] {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Schemas"),
              let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
        return object
    }
}
