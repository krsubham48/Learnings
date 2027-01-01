import LearningsCore
import SwiftUI

/// Draws one reading block. Visuals are drawn by `VisualPlayerView`, because they need a player.
public struct BlockView: View {
    private let block: Block
    private let mediaFolder: URL?

    public init(_ block: Block, mediaFolder: URL?) {
        self.block = block
        self.mediaFolder = mediaFolder
    }

    public var body: some View {
        switch block.content {
        case .heading(let text):
            Text(text).reading(.heading).accessibilityAddTraits(.isHeader)
        case .paragraph(let text):
            InlineText(text)
        case .callout(let kind, let text):
            CalloutView(kind: kind, text: text)
        case .code(let code):
            CodeView(code: code)
        case .terminal(let entries):
            TerminalView(entries: entries)
        case .table(let table):
            TableView(table: table)
        case .steps(let items):
            StepsView(items: items)
        case .term(let term, let definition):
            TermView(term: term, definition: definition)
        case .image(let image):
            ImageBlockView(image: image, mediaFolder: mediaFolder)
        case .video(let video):
            VideoLinkView(video: video)
        case .visual:
            EmptyView()
        }
    }
}
