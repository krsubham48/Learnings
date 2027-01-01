import Foundation
import LearningsCore

extension String {
    /// A name that is safe for a file, made from any text: "C++ & friends" becomes "c-plus-plus-and-friends".
    public func safeID(taken: Set<String> = []) -> String {
        let signs = ["+": " plus ", "#": " sharp ", "&": " and "]
        let latin = (applyingTransform(.toLatin, reverse: false) ?? self).folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en"))
        let words = latin.lowercased().map { signs[String($0)] ?? String($0) }.joined()
            .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        var base = ""
        for word in words where base.count + word.count < 56 { base += (base.isEmpty ? "" : "-") + word }
        if base.isEmpty { base = words.first.map { String($0.prefix(56)) } ?? "topic" }
        return taken.contains(base) ? (2...).lazy.map { "\(base)-\($0)" }.first { !taken.contains($0) }! : base
    }
}
