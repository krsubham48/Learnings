import LearningsCore
import LearningsUI
import SwiftUI

struct AddTopicView: View {
    /// Returns what is wrong, or nil when the topic was added.
    var add: (_ title: String, _ focus: String) async -> String?
    var cancel: () -> Void
    @State private var title = ""
    @State private var focus = ""
    @State private var problem: String?
    @State private var isAdding = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("New topic").font(.title2.bold())
            VStack(alignment: .leading, spacing: 6) {
                Text("What do you want to learn?").fontWeight(.medium)
                TextField("Topic", text: $title, prompt: Text("Kubernetes")).accessibilityIdentifier("topic-name")
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Something to go deeper into?").fontWeight(.medium)
                TextField("Focus", text: $focus, prompt: Text("Optional, such as networking or an exam"))
            }
            if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Tone.danger.color) }
            Text("Claude reads the official documentation and other good sources and makes a syllabus. You check it before any lesson is written.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel).keyboardShortcut(.cancelAction)
                Button("Make the syllabus") {
                    isAdding = true
                    Task {
                        problem = await add(title, focus)
                        isAdding = false
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(isAdding || title.isEmpty)
                .accessibilityIdentifier("add-topic")
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(24)
        .frame(width: 440)
    }
}

struct ReportView: View {
    var send: (String) -> Void
    @State private var problem = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What is wrong with this lesson?").font(.headline)
            TextField("Problem", text: $problem, prompt: Text("The second command doesn't work on a Mac."), axis: .vertical)
                .lineLimit(3...6)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("problem")
            Text("Claude looks the facts up again and corrects the lesson. Until then, this version stays.").font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Send") { send(String(problem.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(problem.allSatisfy(\.isWhitespace))
                    .accessibilityIdentifier("send-report")
            }
        }
        .padding(18)
        .frame(width: 380)
    }
}
