@testable import LearningsCore
import SwiftUI
import Testing
@testable import LearningsUI

@MainActor @Suite struct BlockTests {
    nonisolated static let reading = Gallery.blocks.filter { $0.content.typeName != "visual" }

    @Test(arguments: reading.map(\.id), [361, 680] as [CGFloat]) func everyBlockRenders(id: String, width: CGFloat) throws {
        let block = Self.reading.first { $0.id == id }!
        for shot in try snapshot(BlockView(block, mediaFolder: Gallery.topic.mediaFolder), "block-\(id)", width: width).values {
            #expect(shot.size.width <= width && shot.size.height > 0)
        }
    }

    @Test func allBlocksTogether() throws {
        let page = VStack(alignment: .leading, spacing: 20) {
            ForEach(Self.reading) { BlockView($0, mediaFolder: Gallery.topic.mediaFolder) }
        }
        _ = try snapshot(page.padding(24), "blocks-all", width: 728)
        _ = try snapshot(page.padding(16), "blocks-all", width: 393)
    }

    nonisolated static let long = String(repeating: "x", count: 400)

    @Test(arguments: [
        #"{"id":"b","type":"code","language":"bash","code":"\#(long)"}"#,
        #"{"id":"b","type":"terminal","entries":[{"command":"\#(long)","output":"\#(long)"}]}"#,
        #"{"id":"b","type":"table","header":["A","B"],"rows":[["\#(long)","1"]]}"#,
        #"{"id":"b","type":"paragraph","text":"`\#(long)`"}"#,
    ]) func longLineDoesNotWidenThePage(json: String) throws {
        let block = decode(Block.self, json)
        let shot = try #require(try snapshot(BlockView(block, mediaFolder: nil), "long-\(block.content.typeName)", width: 361)[.light])
        #expect(shot.size.width <= 361)
    }

    @Test func biggerTextMakesTallerBlocks() throws {
        let block = Self.reading.first { $0.id == "w-text" }!
        let normal = try snapshot(BlockView(block, mediaFolder: nil), "scaled", width: 361)[.light]!.size.height
        let bigger = try snapshot(BlockView(block, mediaFolder: nil), "scaled", width: 361, scale: 1.5)[.light]!.size.height
        #expect(bigger > normal * 1.3)
    }

    @Test func pictureTakesNoMoreRoomThanItNeeds() throws {
        let image = ImageBlock(file: "layers.png", alt: "A", credit: "C", licence: "L", caption: nil)
        let view = BlockView(Block(id: "b", content: .image(image)), mediaFolder: Gallery.topic.mediaFolder)
        // The picture is 680 by 420, so at 361 wide it is 223 high, plus one line of credit.
        #expect(try snapshot(view, "picture", width: 361)[.light]!.size.height < 260)
    }

    @Test func copyLeavesOutPromptAndOutput() {
        let entries = [TerminalEntry(command: "docker ps", output: "CONTAINER ID"), TerminalEntry(command: "docker stop web", output: nil)]
        #expect(TerminalView.copyText(entries) == "docker ps\ndocker stop web")
    }

    @Test func missingPictureShowsItsDescription() throws {
        let image = ImageBlock(file: "gone.png", alt: "A whale", credit: "C", licence: "L", caption: nil)
        let shot = try snapshot(BlockView(Block(id: "b", content: .image(image)), mediaFolder: nil), "missing-image", width: 361)[.light]
        #expect(try #require(shot).size.height > 20)
    }

    @Test(arguments: [("https://www.youtube.com/watch?v=1", true), ("file:///System/Applications/Calculator.app", false), ("shortcuts://run-shortcut?name=x", false)])
    func onlyWebAddressesCanBeOpened(address: String, opens: Bool) {
        let url = URL(string: address)!
        let text = InlineText("See [this page](\(address)) for more")
        let video = VideoLinkView(video: VideoLink(url: url, title: "A talk", why: "It helps"))
        for view in [AnyView(text), AnyView(video), AnyView(WebLink(title: "Docs", url: url))] {
            let hits = Hits()
            clickEverywhere(view.environment(\.openURL, OpenURLAction { hits.ids.insert($0.absoluteString); return .handled }))
            #expect(hits.ids == (opens ? [address] : []))
        }
    }
}
