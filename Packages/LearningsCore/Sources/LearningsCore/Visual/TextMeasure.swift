import CoreGraphics
import CoreText
import Foundation

/// Text styles used inside visuals. The drawing code uses the same sizes, so what is measured is what is drawn.
public enum VisualText: Sendable {
    /// A box's name. Semibold.
    case label
    /// The smaller line under it. Regular.
    case detail
    /// Text on an arrow. Medium.
    case edge

    public var pointSize: CGFloat { self == .label ? 13 : 11 }

    fileprivate func font(scale: CGFloat) -> CTFont {
        let weight = switch self { case .label: 0.3; case .detail: 0.0; case .edge: 0.23 }
        let size = pointSize * scale
        let base = CTFontCreateUIFontForLanguage(.system, size, nil)!
        let traits = [kCTFontTraitsAttribute: [kCTFontWeightTrait: weight]] as CFDictionary
        return CTFontCreateCopyWithAttributes(base, size, nil, CTFontDescriptorCreateWithAttributes(traits))
    }
}

/// Sizes shared by the layout, the fit check and the drawing code.
public enum VisualMetrics {
    public static let macWidth: CGFloat = 680
    public static let phoneWidth: CGFloat = 361
    /// Below this, visuals use their narrow arrangement.
    public static let wideFrom: CGFloat = 560

    public static let boxPadding: CGFloat = 12
    public static let boxMinWidth: CGFloat = 88
    public static let boxMaxWidth: CGFloat = 160
    public static let iconWidth: CGFloat = 22
    public static let groupPadding: CGFloat = 12
    public static let groupTitleHeight: CGFloat = 24
    public static let siblingGap: CGFloat = 16
    public static let bandGap: CGFloat = 48

    public static let cellGap: CGFloat = 4
    public static let cellPadding: CGFloat = 6
    public static let rowLabelWidth: CGFloat = 64
    public static let treeIndent: CGFloat = 18
    public static let wrapInset: CGFloat = 14
    public static let stackMaxWidth: CGFloat = 420
    public static let wrapMaxWidth: CGFloat = 560
    /// Space between a question's border and what is in it.
    public static let quizPadding: CGFloat = 20
}

private func frameLines(_ text: String, _ style: VisualText, scale: CGFloat, maxWidth: CGFloat) -> (framesetter: CTFramesetter, lines: [CTLine]) {
    let attributed = NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): style.font(scale: scale)])
    let framesetter = CTFramesetterCreateWithAttributedString(attributed)
    let path = CGPath(rect: CGRect(x: 0, y: 0, width: min(maxWidth, 100_000), height: 100_000), transform: nil)
    let frame = CTFramesetterCreateFrame(framesetter, CFRange(), path, nil)
    return (framesetter, CTFrameGetLines(frame) as! [CTLine])
}

public func textSize(_ text: String, _ style: VisualText, scale: CGFloat, maxWidth: CGFloat) -> CGSize {
    let (framesetter, lines) = frameLines(text, style, scale: scale, maxWidth: maxWidth)
    let size = CTFramesetterSuggestFrameSizeWithConstraints(
        framesetter, CFRange(), nil, CGSize(width: maxWidth, height: .greatestFiniteMagnitude), nil)
    // SwiftUI rounds every line up to whole points. With less room than that it drops a line and shows "…".
    return CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up) + CGFloat(max(0, lines.count - 1)))
}

/// Whether text fits in a number of lines without breaking in the middle of a word.
func textFits(_ text: String, _ style: VisualText, scale: CGFloat, maxWidth: CGFloat, lines limit: Int) -> Bool {
    let lines = frameLines(text, style, scale: scale, maxWidth: maxWidth).lines
    guard lines.count <= limit else { return false }
    let units = Array(text.utf16)
    return lines.dropLast().allSatisfy { line in
        let range = CTLineGetStringRange(line)
        let last = units[range.location + range.length - 1]
        return [" ", "-", "/", "\n"].contains { $0.utf16.first == last }
    }
}
