import AVFoundation

/// Something that can read a caption aloud.
@MainActor public protocol Narrating: AnyObject {
    /// Returns when the text has been spoken, or when `stop` is called.
    func speak(_ text: String) async
    func stop()
}

/// The voice built into the system. Works with no internet.
@MainActor public final class SystemNarrator: NSObject, Narrating {
    private let synthesizer = AVSpeechSynthesizer()
    private var current: (utterance: AVSpeechUtterance, finish: CheckedContinuation<Void, Never>)?

    public override init() {
        super.init()
        synthesizer.delegate = self
    }

    public func speak(_ text: String) async {
        stop()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.voice
        await withCheckedContinuation { continuation in
            current = (utterance, continuation)
            synthesizer.speak(utterance)
        }
    }

    public func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        finish()
    }

    private func finish() {
        let finished = current
        current = nil
        finished?.finish.resume()
    }

    /// A downloaded high-quality voice if there is one, otherwise the system's normal English voice.
    private static let voice: AVSpeechSynthesisVoice? = {
        let language = AVSpeechSynthesisVoice.currentLanguageCode()
        let english = language.hasPrefix("en") ? language : "en-US"
        let better = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && $0.quality != .default }
            .max { ($0.quality.rawValue, $0.language == english ? 1 : 0) < ($1.quality.rawValue, $1.language == english ? 1 : 0) }
        return better ?? AVSpeechSynthesisVoice(language: english)
    }()
}

extension SystemNarrator: AVSpeechSynthesizerDelegate {
    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            // A late message about an earlier caption must not end the current one.
            if let current, ObjectIdentifier(current.utterance) == id { finish() }
        }
    }
}
