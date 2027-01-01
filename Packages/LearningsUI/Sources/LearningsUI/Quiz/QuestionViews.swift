import LearningsCore
import SwiftUI

struct QuestionView: View {
    var question: Question
    var model: QuizModel

    var body: some View {
        switch question.body {
        case .single(let options):
            ChoicesView(options: options, allowsMany: false, model: model)
        case .multiple(let options):
            VStack(alignment: .leading, spacing: 10) {
                Text("Choose all that apply.").reading(.small).foregroundStyle(.secondary)
                ChoicesView(options: options, allowsMany: true, model: model)
            }
        case .predict(let command, let options):
            TerminalView(entries: [TerminalEntry(command: command)])
            ChoicesView(options: options, allowsMany: false, model: model)
        case .diagnose(let evidence, let options):
            TerminalView(entries: evidence)
            ChoicesView(options: options, allowsMany: false, model: model)
        case .order(let items):
            OrderView(items: items, model: model)
        case .match(let pairs):
            MatchView(pairs: pairs, model: model)
        case .complete(let template, let accepted):
            CompleteView(template: template, accepted: accepted, model: model)
        case .tapDiagram(let visual, let correct, _):
            TapDiagramView(visual: visual, correct: correct, model: model)
        }
    }
}

/// Right or wrong, as a shape as well as a colour.
private struct Verdict: View {
    var isRight: Bool

    var body: some View {
        Image(systemName: isRight ? "checkmark.circle.fill" : "xmark.circle.fill")
            .foregroundStyle((isRight ? Tone.success : .danger).color)
            .accessibilityLabel(isRight ? "Right" : "Wrong")
    }
}

// MARK: Choices

private struct ChoicesView: View {
    var options: [Option]
    var allowsMany: Bool
    var model: QuizModel

    private var chosen: Set<String> {
        switch model.answer {
        case .choice(let id): [id]
        case .choices(let ids): ids
        default: []
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            ForEach(model.order.compactMap { id in options.first { $0.id == id } }) { option in
                row(option)
            }
        }
    }

    private func row(_ option: Option) -> some View {
        let isChosen = chosen.contains(option.id)
        let note = model.grade?.optionNotes[option.id]
        let border: Color = if model.grade != nil {
            option.correct ? Tone.success.color : isChosen ? Tone.danger.color : .hairline
        } else {
            isChosen ? .appAccent : .hairline
        }
        return Button { pick(option.id) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if model.grade != nil, option.correct || isChosen {
                    Verdict(isRight: option.correct)
                } else {
                    Image(systemName: isChosen ? (allowsMany ? "checkmark.square.fill" : "largecircle.fill.circle") : allowsMany ? "square" : "circle")
                        .foregroundStyle(isChosen ? Color.appAccent : .secondary)
                }
                VStack(alignment: .leading, spacing: 4) {
                    InlineText(option.text)
                    if let note { InlineText(note, size: 13).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .contentShape(.rect)
            .card(isChosen ? border.opacity(0.07) : .page, border: border)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("option-\(option.id)")
    }

    private func pick(_ id: String) {
        model.choose(allowsMany ? .choices(chosen.symmetricDifference([id])) : .choice(id))
    }
}

// MARK: Order

private struct OrderView: View {
    @Environment(\.readingScale) private var scale
    var items: [OrderItem]
    var model: QuizModel

    private var ids: [String] {
        if case .order(let ids) = model.answer { ids } else { model.order }
    }

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(ids.enumerated()), id: \.element) { index, id in
                HStack(spacing: 12) {
                    if model.grade != nil {
                        Verdict(isRight: items[index].id == id)
                    } else {
                        Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                    InlineText(text(id))
                    Spacer(minLength: 0)
                    if model.grade == nil {
                        move("Move up", "chevron.up", from: index, to: index - 1)
                        move("Move down", "chevron.down", from: index, to: index + 1)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .contentShape(.rect)
                .card(.page)
                .draggable(id)
                .dropDestination(for: String.self) { dropped, _ in
                    guard let from = dropped.first.flatMap(ids.firstIndex) else { return false }
                    shift(from: from, to: index)
                    return true
                }
            }
            if model.grade?.correct == false {
                VStack(alignment: .leading, spacing: 8) {
                    Text("The right order").reading(.small).fontWeight(.semibold).foregroundStyle(.secondary)
                    StepsView(items: items.map(\.text))
                }
                .padding(.top, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func text(_ id: String) -> String { items.first { $0.id == id }?.text ?? "" }

    private func move(_ name: String, _ symbol: String, from: Int, to: Int) -> some View {
        Button { shift(from: from, to: to) } label: {
            Image(systemName: symbol).frame(width: 26 * scale, height: 26 * scale).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.appAccent)
        .disabled(!ids.indices.contains(to))
        .opacity(ids.indices.contains(to) ? 1 : 0.25)
        .accessibilityLabel("\(name): \(text(ids[from]))")
    }

    private func shift(from: Int, to: Int) {
        guard ids.indices.contains(from), ids.indices.contains(to) else { return }
        var moved = ids
        moved.insert(moved.remove(at: from), at: to)
        withAnimation(.snappy) { model.choose(.order(moved)) }
    }
}

// MARK: Match

private struct MatchView: View {
    var pairs: [MatchPair]
    var model: QuizModel

    private var chosen: [String: String] {
        if case .match(let chosen) = model.answer { chosen } else { [:] }
    }

    var body: some View {
        VStack(spacing: 8) {
            ForEach(pairs) { pair in
                let right = pairs.first { $0.id == chosen[pair.id] }?.right
                // Side by side when there is room, otherwise one above the other.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        InlineText(pair.left).fontWeight(.medium).frame(width: 150, alignment: .leading)
                        choice(pair, right).frame(minWidth: 320, maxWidth: .infinity, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        InlineText(pair.left).fontWeight(.medium)
                        choice(pair, right)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12)
                .card(.page)
            }
        }
    }

    @ViewBuilder private func choice(_ pair: MatchPair, _ right: String?) -> some View {
        if model.grade != nil {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Verdict(isRight: right == pair.right)
                VStack(alignment: .leading, spacing: 4) {
                    InlineText(right ?? "")
                    if right != pair.right { InlineText("Right answer: \(pair.right)", size: 13).foregroundStyle(.secondary) }
                }
            }
        } else {
            Menu {
                ForEach(model.order.compactMap { id in pairs.first { $0.id == id } }) { option in
                    Button(option.right) {
                        model.choose(.match(chosen.merging([pair.id: option.id]) { _, new in new }))
                    }
                }
            } label: {
                Text(right ?? "Choose…")
            }
            .accessibilityLabel("Match for \(pair.left)")
        }
    }
}

// MARK: Complete the command

private struct CompleteView: View {
    @Environment(\.readingScale) private var scale
    var template: String
    var accepted: [String]
    var model: QuizModel

    private var typed: Binding<String> {
        Binding {
            if case .text(let text) = model.answer { text } else { "" }
        } set: {
            model.choose(.text($0))
        }
    }

    var body: some View {
        let parts = template.components(separatedBy: "___")
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let before = parts.first, !before.isEmpty { Text(before.trimmingCharacters(in: .whitespaces)) }
                TextField("type here", text: typed)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .disabled(model.grade != nil)
                    .frame(width: 170 * scale)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.page, in: .rect(cornerRadius: 6))
                    .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(border) }
                    .accessibilityLabel("Missing part")
                    .accessibilityIdentifier("complete-field")
                if parts.count > 1, !parts[1].isEmpty { Text(parts[1].trimmingCharacters(in: .whitespaces)) }
                if let grade = model.grade { Verdict(isRight: grade.correct) }
                Spacer(minLength: 0)
            }
            .reading(.code)
            .padding(14)
            .card()
            if model.grade?.correct == false, let answer = accepted.first {
                InlineText("One right answer: `\(answer)`", size: 13)
            }
        }
    }

    private var border: Color {
        guard let grade = model.grade else { return .appAccent }
        return (grade.correct ? Tone.success : .danger).color
    }
}

// MARK: Tap a part

private struct TapDiagramView: View {
    var visual: Visual
    var correct: [String]
    var model: QuizModel

    private var tapped: String? {
        if case .tapped(let id) = model.answer { id } else { nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VisualCanvas(visual: visual, state: state) { model.choose(.tapped($0)) }
            if let tapped {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let grade = model.grade { Verdict(isRight: grade.correct) }
                    InlineText("You chose **\(label(tapped))**." + note(tapped), size: 13)
                }
            } else {
                Text("Choose a part of the picture.").reading(.small).foregroundStyle(.secondary)
            }
        }
    }

    /// Before checking, the chosen part is lit. Afterwards, the right one is.
    private var state: VisualState {
        var state = visual.state(at: 0)
        state.highlighted = model.grade == nil ? Set([tapped].compactMap(\.self)) : Set(correct)
        return state
    }

    private func note(_ id: String) -> String {
        model.grade?.optionNotes[id].map { " " + $0 } ?? ""
    }

    private func label(_ id: String) -> String { visual.label(of: id) }
}
