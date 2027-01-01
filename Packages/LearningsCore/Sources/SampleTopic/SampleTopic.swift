import Foundation

/// The hand-written topic that ships with the app.
public enum SampleTopic {
    /// The folder that contains the topic folder, for `TopicLibrary(roots:)`.
    public static var root: URL { Bundle.module.url(forResource: "sample", withExtension: nil)!.deletingLastPathComponent() }
}
