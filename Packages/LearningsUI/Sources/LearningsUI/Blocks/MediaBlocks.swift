import LearningsCore
import SwiftUI

struct ImageBlockView: View {
    var image: ImageBlock
    var mediaFolder: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let picture = mediaFolder.flatMap(image.location).flatMap({ PlatformImage(contentsOfFile: $0.path) }), picture.size.height > 0 {
                let shape = picture.size.width / picture.size.height
                Image(platform: picture)
                    .resizable()
                    .aspectRatio(shape, contentMode: .fit)
                    .frame(maxWidth: 320 * shape)
                    .clipShape(.rect(cornerRadius: 10))
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(image.alt)
            } else {
                Label(image.alt, systemImage: "photo")
                    .reading(.body)
                    .foregroundStyle(.secondary)
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .card()
            }
            if let caption = image.caption { InlineText(caption, size: 13) }
            Text("\(image.credit), \(image.licence)").reading(.small).foregroundStyle(.secondary)
        }
    }
}

#if os(macOS)
private typealias PlatformImage = NSImage
#else
private typealias PlatformImage = UIImage
#endif

extension Image {
    fileprivate init(platform image: PlatformImage) {
        #if os(macOS)
        self.init(nsImage: image)
        #else
        self.init(uiImage: image)
        #endif
    }
}

struct VideoLinkView: View {
    var video: VideoLink

    var body: some View {
        if video.url.isWeb {
            Link(destination: video.url) { card }.buttonStyle(.plain)
        } else {
            card
        }
    }

    private var card: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "play.rectangle.fill")
                .font(.title)
                .foregroundStyle(Color.appAccent)
            VStack(alignment: .leading, spacing: 4) {
                Text(video.title).reading(.body).fontWeight(.semibold)
                InlineText(video.why, size: 13).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    if let minute = video.startMinute { Label("Start at minute \(minute)", systemImage: "clock") }
                    Label("Needs internet", systemImage: "wifi")
                }
                .reading(.small)
                .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(14)
        .contentShape(.rect)
        .card()
    }
}

/// A link that only ever opens a web page. Anything else is shown as plain text.
struct WebLink: View {
    var title: String
    var url: URL

    var body: some View {
        if url.isWeb {
            Link(title, destination: url).foregroundStyle(Color.appAccent)
        } else {
            Text(title)
        }
    }
}
