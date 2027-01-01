import LearningsEngine
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Bindable var research: ResearchModel
    @State private var isChoosing = false
    private static let models = ["opus", "sonnet", "haiku"]

    var body: some View {
        Form {
            Section {
                Picker("Writing and checking", selection: $research.settings.models.writing) { ForEach(Self.models, id: \.self) { Text($0.capitalized) } }
                Picker("Gathering facts", selection: $research.settings.models.sources) { ForEach(Self.models, id: \.self) { Text($0.capitalized) } }
                Stepper("Lessons at the same time: \(research.settings.runsAtOnce)", value: $research.settings.runsAtOnce, in: 1...3)
            } header: {
                Text("How Claude works")
            } footer: {
                Text("A smaller model uses less of your allowance, but lessons get less exact.")
            }
            Section {
                limit("5-hour allowance", $research.settings.limits.fiveHour)
                limit("Weekly allowance", $research.settings.limits.weekly)
            } header: {
                Text("Pause the research at")
            } footer: {
                Text("What is left stays free for your own use of Claude.")
            }
            Section("Claude Code") {
                let found = ClaudeCLI.find(chosen: research.settings.claude)
                LabeledContent("Used", value: found.map { $0.path.replacing(NSHomeDirectory(), with: "~") } ?? "Not found")
                HStack {
                    Button("Choose…") { isChoosing = true }
                    if research.settings.claude != nil { Button("Find it automatically") { research.settings.claude = nil } }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.unixExecutable, .item]) { result in
            if case .success(let url) = result { research.settings.claude = url }
        }
    }

    private func limit(_ name: String, _ value: Binding<Double>) -> some View {
        LabeledContent(name) {
            HStack {
                Slider(value: value, in: 0.1...1, step: 0.05)
                Text(value.wrappedValue, format: .percent.precision(.fractionLength(0))).monospacedDigit().frame(width: 44, alignment: .trailing)
            }
        }
    }
}

extension EngineSettings {
    private static let key = "engineSettings"

    /// Settings that are missing or damaged are the usual ones.
    static func load(from defaults: UserDefaults = .standard) -> EngineSettings {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(EngineSettings.self, from: $0) } ?? EngineSettings()
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}
