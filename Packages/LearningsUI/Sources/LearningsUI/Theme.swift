import LearningsCore
import SwiftUI

/// A colour with a light-mode and a dark-mode value, as RGB hex.
public struct Shade: Hashable, Sendable {
    public var light: UInt32
    public var dark: UInt32

    /// For app controls only. Never used inside a visual.
    public static let accent = Shade(light: 0x4F46E5, dark: 0x818CF8)

    static let page = Shade(light: 0xFFFFFF, dark: 0x1E1E1E)
    static let surface = Shade(light: 0xF6F7F9, dark: 0x29292C)
    static let hairline = Shade(light: 0xE1E4E8, dark: 0x3E3E42)

    public var color: Color {
        #if os(macOS)
        Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
        #else
        Color(uiColor: UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) })
        #endif
    }
}

#if os(macOS)
private typealias PlatformColor = NSColor
#else
private typealias PlatformColor = UIColor
#endif

extension PlatformColor {
    fileprivate convenience init(hex: UInt32) {
        func part(_ shift: UInt32) -> CGFloat { CGFloat((hex >> shift) & 0xFF) / 255 }
        self.init(red: part(16), green: part(8), blue: part(0), alpha: 1)
    }
}

extension Color {
    public static var page: Color { Shade.page.color }
    public static var appAccent: Color { Shade.accent.color }
    public static var surface: Color { Shade.surface.color }
    static var hairline: Color { Shade.hairline.color }
}

extension Tone {
    var shade: Shade {
        switch self {
        case .neutral: Shade(light: 0x6B7280, dark: 0x9CA3AF)
        case .compute: Shade(light: 0x2563EB, dark: 0x60A5FA)
        case .network: Shade(light: 0x0E7490, dark: 0x22D3EE)
        case .storage: Shade(light: 0xB45309, dark: 0xFBBF24)
        case .control: Shade(light: 0xA21CAF, dark: 0xE879F9)
        case .success: Shade(light: 0x15803D, dark: 0x4ADE80)
        case .danger: Shade(light: 0xDC2626, dark: 0xF87171)
        }
    }

    public var color: Color { shade.color }

    public var meaning: String {
        switch self {
        case .neutral: "People and anything else"
        case .compute: "Things that run"
        case .network: "Traffic, ports and services"
        case .storage: "Images, files and volumes"
        case .control: "Things that decide"
        case .success: "Allowed or healthy"
        case .danger: "Blocked, failed or an attack"
        }
    }
}

extension NodeIcon {
    public var symbol: String {
        switch self {
        case .person: "person"
        case .laptop: "laptopcomputer"
        case .server: "server.rack"
        case .container: "shippingbox"
        case .image: "square.stack.3d.up"
        case .database: "cylinder"
        case .file: "doc"
        case .folder: "folder"
        case .lock: "lock"
        case .key: "key"
        case .shield: "shield"
        case .globe: "globe"
        case .gear: "gearshape"
        case .clock: "clock"
        case .bug: "ladybug"
        case .cloud: "cloud"
        case .process: "cpu"
        case .network: "network"
        }
    }
}

// MARK: Text

extension EnvironmentValues {
    /// How much bigger or smaller than normal the person wants lesson text.
    @Entry public var readingScale: CGFloat = 1
}

enum ReadingStyle {
    case title, point, section, heading, body, small, code

    func font(scale: CGFloat) -> Font {
        switch self {
        case .title: .system(size: 30 * scale, weight: .bold)
        case .point: .system(size: 18 * scale)
        case .section: .system(size: 22 * scale, weight: .bold)
        case .heading: .system(size: 20 * scale, weight: .semibold)
        case .body: .system(size: 15 * scale)
        case .small: .system(size: 12 * scale)
        case .code: .system(size: 13 * scale, design: .monospaced)
        }
    }

    var lineSpacing: CGFloat {
        switch self {
        case .body, .point: 6
        case .code: 4
        default: 2
        }
    }
}

private struct ReadingText: ViewModifier {
    @Environment(\.readingScale) private var scale
    var style: ReadingStyle

    func body(content: Content) -> some View {
        content.font(style.font(scale: scale)).lineSpacing(style.lineSpacing * scale)
    }
}

extension View {
    func reading(_ style: ReadingStyle) -> some View { modifier(ReadingText(style: style)) }

    /// A rounded box with a thin border.
    func card(_ fill: Color = .surface, border: Color = .hairline) -> some View {
        background(fill, in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(border) }
    }
}
