import Foundation

enum Prompt {
    /// A prompt file with its `{{blanks}}` filled in.
    static func load(_ name: String, _ values: [String: String] = [:]) throws -> String {
        guard let url = Bundle.module.url(forResource: name, withExtension: "md", subdirectory: "Prompts") else { throw CocoaError(.fileNoSuchFile) }
        let text = try String(contentsOf: url, encoding: .utf8)
        // In one pass, so that a value which looks like a blank is left alone.
        return text.replacing(/\{\{([a-z]+)\}\}/) { match in
            guard let value = values[String(match.1)] else { preconditionFailure("prompt '\(name)' has no value for '\(match.1)'") }
            return value
        }
    }
}
