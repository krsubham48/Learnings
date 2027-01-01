import Foundation

public struct Question: Equatable, Identifiable, Sendable {
    public var id: String
    public var prompt: String
    /// Shown after answering, whatever the answer was.
    public var explanation: String
    /// Also used in the topic's placement check.
    public var placement: Bool
    public var body: QuestionBody
}

public struct Option: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var text: String
    public var explanation: String
    public var correct: Bool
}

/// Listed in the correct order; the app shuffles them.
public struct OrderItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var text: String
}

public struct MatchPair: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var left: String
    public var right: String
}

public enum QuestionBody: Equatable, Sendable {
    case single([Option])
    case multiple([Option])
    case order([OrderItem])
    case match([MatchPair])
    case complete(template: String, accepted: [String])
    case predict(command: String, options: [Option])
    case tapDiagram(visual: Visual, correct: [String], notes: [String: String])
    case diagnose(evidence: [TerminalEntry], options: [Option])
}

extension Question: Codable {
    private enum Key: String, CodingKey {
        case id, prompt, explanation, placement, type
        case options, items, pairs, template, accepted, command, visual, correct, notes, evidence
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        id = try c.decode(String.self, forKey: .id)
        prompt = try c.decode(String.self, forKey: .prompt)
        explanation = try c.decode(String.self, forKey: .explanation)
        placement = try c.decode(Bool.self, forKey: .placement)
        let type = try c.decode(String.self, forKey: .type)
        body = switch type {
        case "single": .single(try c.decode([Option].self, forKey: .options))
        case "multiple": .multiple(try c.decode([Option].self, forKey: .options))
        case "order": .order(try c.decode([OrderItem].self, forKey: .items))
        case "match": .match(try c.decode([MatchPair].self, forKey: .pairs))
        case "complete": .complete(
            template: try c.decode(String.self, forKey: .template), accepted: try c.decode([String].self, forKey: .accepted))
        case "predict": .predict(
            command: try c.decode(String.self, forKey: .command), options: try c.decode([Option].self, forKey: .options))
        case "tapDiagram": .tapDiagram(
            visual: try c.decode(Visual.self, forKey: .visual), correct: try c.decode([String].self, forKey: .correct),
            notes: try c.decodeIfPresent([String: String].self, forKey: .notes) ?? [:])
        case "diagnose": .diagnose(
            evidence: try c.decode([TerminalEntry].self, forKey: .evidence), options: try c.decode([Option].self, forKey: .options))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type, in: c, debugDescription: "unknown question type '\(type)' in question '\(id)'")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(id, forKey: .id)
        try c.encode(prompt, forKey: .prompt)
        try c.encode(explanation, forKey: .explanation)
        try c.encode(placement, forKey: .placement)
        try c.encode(body.typeName, forKey: .type)
        switch body {
        case .single(let options), .multiple(let options):
            try c.encode(options, forKey: .options)
        case .order(let items): try c.encode(items, forKey: .items)
        case .match(let pairs): try c.encode(pairs, forKey: .pairs)
        case .complete(let template, let accepted):
            try c.encode(template, forKey: .template)
            try c.encode(accepted, forKey: .accepted)
        case .predict(let command, let options):
            try c.encode(command, forKey: .command)
            try c.encode(options, forKey: .options)
        case .tapDiagram(let visual, let correct, let notes):
            try c.encode(visual, forKey: .visual)
            try c.encode(correct, forKey: .correct)
            try c.encode(notes, forKey: .notes)
        case .diagnose(let evidence, let options):
            try c.encode(evidence, forKey: .evidence)
            try c.encode(options, forKey: .options)
        }
    }
}

extension QuestionBody {
    public var typeName: String {
        switch self {
        case .single: "single"
        case .multiple: "multiple"
        case .order: "order"
        case .match: "match"
        case .complete: "complete"
        case .predict: "predict"
        case .tapDiagram: "tapDiagram"
        case .diagnose: "diagnose"
        }
    }

    /// The choices, for the question types that have them.
    public var options: [Option] {
        switch self {
        case .single(let options), .multiple(let options), .predict(_, let options), .diagnose(_, let options): options
        default: []
        }
    }
}
