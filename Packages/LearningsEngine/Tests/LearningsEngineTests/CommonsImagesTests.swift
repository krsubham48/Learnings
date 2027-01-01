import Foundation
import Synchronization
import Testing
@testable import LearningsEngine

@Suite struct CommonsImagesTests {
    /// A picture of 2 × 2 points.
    static let picture = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!

    func images(_ change: (String) -> String = { $0 }, picture: Data = picture, status: Int = 200, asked: @escaping @Sendable (URLRequest) -> Void = { _ in }) throws -> CommonsImages {
        let details = Data(change(try String(contentsOf: fixture("commons.json"), encoding: .utf8)).utf8)
        return CommonsImages { request in
            asked(request)
            let isAPI = request.url!.host() == "commons.wikimedia.org"
            return (isAPI ? details : picture, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    @Test func savesAPictureWithCreditAndLicence() async throws {
        let media = temporaryFolder().appending(path: "media"), requests = Mutex<[URLRequest]>([])
        let image = try await images(asked: { request in requests.withLock { $0.append(request) } }).save("File:Kubernetes.png", to: media)
        #expect(image == CommonsImages.Saved(file: "kubernetes.png", credit: "Someone & others", licence: "CC BY-SA 4.0"))
        #expect(try Data(contentsOf: media.appending(path: "kubernetes.png")) == Self.picture)
        let sent = requests.withLock(\.self)
        #expect(sent.count == 2 && sent.allSatisfy { $0.value(forHTTPHeaderField: "User-Agent") == "Learnings/0.1 (personal study app)" })
        #expect(sent[0].url?.query()?.contains("iiurlwidth=1600") == true)
    }

    @Test(arguments: [("cc0", true), ("pd", true), ("cc-by-2.0", true), ("cc-by-sa-3.0", true), ("cc-by-nc-4.0", false), ("cc-by-nd-4.0", false), ("fal", false), ("gfdl", false), ("", false)])
    func onlyFreeLicencesAreSaved(licence: String, isAllowed: Bool) async throws {
        let media = temporaryFolder()
        let image = try await images { $0.replacing("cc-by-sa-4.0", with: licence) }.save("Kubernetes.png", to: media)
        #expect((image != nil) == isAllowed)
        #expect(try FileManager.default.contentsOfDirectory(atPath: media.path).isEmpty != isAllowed)
    }

    @Test func refusesWhatIsNotAPicture() async throws {
        let media = temporaryFolder()
        #expect(try await images(picture: Data("<html>".utf8)).save("Kubernetes.png", to: media) == nil)
        #expect(try await images { $0.replacing("image/png", with: "video/webm") }.save("Kubernetes.png", to: media) == nil)
        #expect(try await images { $0.replacing("https://upload.wikimedia.org", with: "https://elsewhere.example") }.save("Kubernetes.png", to: media) == nil)
        #expect(try await images { _ in #"{"query":{"pages":[{"title":"File:X","missing":true}]}}"# }.save("X", to: media) == nil)
        #expect(try await images(status: 503).save("Kubernetes.png", to: media) == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: media.path) == [])
    }
}
