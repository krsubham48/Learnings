import Foundation
import Testing
@testable import LearningsEngine

func fixture(_ name: String) -> URL {
    Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures")!
}

func temporaryFolder() -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "engine-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

/// A program that stands in for `claude`, so the real process code is what gets tested.
func script(_ body: String) -> URL {
    let url = temporaryFolder().appending(path: "claude")
    try! Data("#!/bin/sh\n\(body)\n".utf8).write(to: url)
    try! FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    return url
}

func replay(_ name: String, code: Int = 0) -> ClaudeCLI {
    ClaudeCLI(executable: script("cat > /dev/null; cat '\(fixture(name + ".jsonl").path)'; exit \(code)"), workFolder: temporaryFolder(), privateWords: [])
}

func request(model: String = "haiku", prompt: String = "Hello", web: Bool = false) -> ClaudeRequest {
    ClaudeRequest(step: "test", subject: "tea", model: model, system: "S", prompt: prompt, schema: #"{"type":"object"}"#, usesWeb: web, costLimit: 1)
}
