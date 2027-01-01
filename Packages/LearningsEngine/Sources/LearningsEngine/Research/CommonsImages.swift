import Foundation
import ImageIO

/// Saves pictures from Wikimedia Commons, because there a program can read the licence.
struct CommonsImages: Sendable {
    typealias Load = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    struct Saved: Equatable, Sendable {
        var file: String
        var credit: String
        var licence: String
    }

    private let load: Load

    init(load: @escaping Load = CommonsImages.fromTheWeb) {
        self.load = load
    }

    private static let fromTheWeb: Load = { request in try await URLSession(configuration: .ephemeral).data(for: request) }
    private static let types = ["image/png": "png", "image/jpeg": "jpg", "image/svg+xml": "png"]

    /// Nil when the picture is missing, isn't free to use or isn't really a picture. Throws only when it can't be written.
    func save(_ name: String, to media: URL) async throws -> Saved? {
        let title = name.hasPrefix("File:") ? name : "File:" + name
        var address = URLComponents(string: "https://commons.wikimedia.org/w/api.php")!
        address.queryItems = [
            "action": "query", "titles": title, "prop": "imageinfo", "iiprop": "url|mime|extmetadata", "iiurlwidth": "1600", "format": "json", "formatversion": "2",
        ].sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let details = await get(address.url!), let info = try? JSONDecoder().decode(Details.self, from: details).query.pages.first?.imageinfo?.first,
              let ending = Self.types[info.mime], info.thumburl.scheme == "https", info.thumburl.host() == "upload.wikimedia.org",
              let licence = info.extmetadata["License"]?.text, Self.isFree(licence),
              let picture = await get(info.thumburl), picture.count < 8_000_000, Self.opens(picture) else { return nil }

        let base = String(title.dropFirst(5)).split(separator: ".").dropLast().joined(separator: " ").safeID()
        try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
        try picture.write(to: media.appending(path: "\(base).\(ending)"), options: .atomic)
        let author = Self.plain(info.extmetadata["Artist"]?.text ?? "")
        return Saved(file: "\(base).\(ending)", credit: author.isBlank ? "Wikimedia Commons" : author, licence: info.extmetadata["LicenseShortName"]?.text ?? licence)
    }

    private func get(_ url: URL) async -> Data? {
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue("Learnings/0.1 (personal study app)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await load(request), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    /// Public domain, CC0, CC BY and CC BY-SA. Not "no derivatives" or "not commercial".
    private static func isFree(_ licence: String) -> Bool {
        licence.lowercased().wholeMatch(of: /pd.*|cc0.*|cc-by(-sa)?(-[0-9.]+.*)?/) != nil
    }

    private static func opens(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        return CGImageSourceCreateImageAtIndex(source, 0, nil) != nil
    }

    /// The author arrives as a piece of HTML.
    private static func plain(_ html: String) -> String {
        let signs = ["&amp;": "&", "&quot;": "\"", "&#039;": "'", "&lt;": "‹", "&gt;": "›", "&nbsp;": " "]
        return signs.reduce(html.replacing(/<[^>]*>/, with: "")) { $0.replacing($1.key, with: $1.value) }.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private struct Details: Decodable {
        struct Query: Decodable { var pages: [Page] }
        struct Page: Decodable { var imageinfo: [Info]? }
        struct Info: Decodable { var mime: String; var thumburl: URL; var extmetadata: [String: Field] }
        /// Some fields hold numbers; only text matters here.
        struct Field: Decodable {
            var text: String?
            private enum Key: CodingKey { case value }
            init(from decoder: any Decoder) throws { text = try? decoder.container(keyedBy: Key.self).decode(String.self, forKey: .value) }
        }
        var query: Query
    }
}
