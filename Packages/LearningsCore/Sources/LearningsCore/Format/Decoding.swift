import Foundation

// Lesson files leave out anything that is empty or ordinary. These overloads are picked up by the
// compiler-written `init(from:)` of every type in this module, so a missing list reads as empty, a
// missing flag as false and a missing tone as neutral. A value of the wrong type is still an error.
extension KeyedDecodingContainer {
    func decode<T: Decodable>(_ type: [T].Type, forKey key: Key) throws -> [T] {
        try decodeIfPresent(type, forKey: key) ?? []
    }

    func decode(_ type: Bool.Type, forKey key: Key) throws -> Bool {
        try decodeIfPresent(type, forKey: key) ?? false
    }

    func decode(_ type: Tone.Type, forKey key: Key) throws -> Tone {
        try decodeIfPresent(type, forKey: key) ?? .neutral
    }
}

/// What went wrong when reading a lesson file, in words a person (or Claude, on a retry) can act on.
public func plainDescription(of error: any Error) -> String {
    func place(_ context: DecodingError.Context) -> String {
        let path = context.codingPath.map { $0.intValue.map { "[\($0)]" } ?? "." + $0.stringValue }.joined()
        return path.isEmpty ? "" : " at " + path.trimmingCharacters(in: CharacterSet(charactersIn: "."))
    }
    switch error {
    case DecodingError.keyNotFound(let key, let context):
        return "'\(key.stringValue)' is missing" + place(context)
    case DecodingError.typeMismatch(_, let context), DecodingError.valueNotFound(_, let context):
        return context.debugDescription + place(context)
    case DecodingError.dataCorrupted(let context):
        return context.debugDescription + place(context)
    default:
        return error.localizedDescription
    }
}
