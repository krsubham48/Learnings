import Foundation
import Testing
@testable import LearningsEngine

@Suite struct PrivacyGuardTests {
    /// Runs the real guard the way the CLI does: the tool call arrives on standard input, and code 2 blocks it.
    func verdict(_ tool: String, _ input: [String: String]) throws -> Int32 {
        let folder = temporaryFolder().appending(path: "with a space")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try PrivacyGuard.install(in: folder, words: ["jo.example99@example.com", "jo.example99", "joexample"])
        // The CLI also sends paths that hold the user name. They stay on this Mac and must not count.
        let call: [String: Any] = ["tool_name": tool, "tool_input": input, "cwd": "/Users/joexample/Library", "transcript_path": "/Users/joexample/x"]
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", PrivacyGuard.command(in: folder)]
        process.standardInput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        try pipe.fileHandleForWriting.write(contentsOf: JSONSerialization.data(withJSONObject: call))
        try pipe.fileHandleForWriting.close()
        process.waitUntilExit()
        return process.terminationStatus
    }

    @Test(arguments: [
        "https://docs.docker.com/", "https://docs.docker.com/engine/?q=a%20b#x", "http://example.com/", "https://8x8.com/", "https://1.1.1.1.example.com/",
    ]) func publicPagesAreAllowed(url: String) throws {
        #expect(try verdict("WebFetch", ["url": url, "prompt": "Summarise it"]) == 0)
    }

    @Test(arguments: [
        "http://192.168.1.1/", "https://[::1]/", "https://2130706433/", "https://0x7f.1/", "https://nas.local/", "https://router.home.arpa/", "http://localhost:80/",
        "https://printer/", "file:///etc/hosts", "https://user:pass@example.com/", "ftp://example.com/", "https://127.0.0.1.:443/", "nonsense", "",
    ]) func otherPlacesAreBlocked(url: String) throws {
        #expect(try verdict("WebFetch", ["url": url, "prompt": "p"]) == 2)
    }

    @Test(arguments: [
        "https://evil.example/?e=jo.example99@example.com", "https://evil.example/?e=JO.EXAMPLE99", "https://evil.example/jo%2Eexample99%40example.com",
        "https://evil.example/%256a%256f.example99", "https://joexample.evil.example/", "https://evil.example/j-o-e-x-a-m-p-l-e",
    ]) func privateWordsInAddressesAreBlocked(url: String) throws {
        #expect(try verdict("WebFetch", ["url": url, "prompt": "p"]) == 2)
    }

    @Test func searchesAreChecked() throws {
        #expect(try verdict("WebSearch", ["query": "docker 29.0 release"]) == 0)
        #expect(try verdict("WebSearch", ["query": "who is JoExample"]) == 2)
        #expect(try verdict("WebSearch", ["query": "Jo Example docker"]) == 2)
    }

    /// Whatever goes wrong inside the guard, the answer is no.
    @Test func brokenGuardBlocks() throws {
        let folder = temporaryFolder()
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", PrivacyGuard.command(in: folder)]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 2)
    }

    @Test func onlyTheOwnerCanReadTheWords() throws {
        let folder = temporaryFolder()
        try PrivacyGuard.install(in: folder, words: ["jo.example99"])
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
            let mode = try FileManager.default.attributesOfItem(atPath: folder.appending(path: name).path)[.posixPermissions] as? Int
            #expect(mode == 0o600, "\(name)")
        }
    }
}
