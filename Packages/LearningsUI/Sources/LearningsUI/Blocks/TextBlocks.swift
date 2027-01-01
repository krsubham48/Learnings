import LearningsCore
import SwiftUI

struct CalloutView: View {
    var kind: CalloutKind
    var text: String

    private var look: (title: String, symbol: String, shade: Shade) {
        switch kind {
        case .keyIdea: ("Key idea", "lightbulb", .accent)
        case .pitfall: ("Watch out", "exclamationmark.triangle", Tone.danger.shade)
        case .inPractice: ("In practice", "wrench.and.screwdriver", Tone.success.shade)
        case .analogy: ("Think of it like", "bubble.left", Tone.neutral.shade)
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: look.symbol)
                .foregroundStyle(look.shade.color)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(look.title).reading(.small).fontWeight(.semibold).foregroundStyle(look.shade.color)
                InlineText(text)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .card(look.shade.color.opacity(0.07), border: look.shade.color.opacity(0.25))
        .accessibilityElement(children: .combine)
    }
}

struct TermView: View {
    var term: String
    var definition: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(term).reading(.body).fontWeight(.semibold)
            InlineText(definition)
        }
        .padding(.leading, 14)
        .overlay(alignment: .leading) { Capsule().fill(Color.appAccent).frame(width: 3) }
        .accessibilityElement(children: .combine)
    }
}

struct StepsView: View {
    @Environment(\.readingScale) private var scale
    var items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(index + 1)")
                        .reading(.small).fontWeight(.semibold).monospacedDigit()
                        .frame(width: 22 * scale, height: 22 * scale)
                        .background(Color.appAccent.opacity(0.14), in: .circle)
                    InlineText(item)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct TableView: View {
    var table: TableBlock

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(Array(table.header.enumerated()), id: \.offset) { _, text in
                    cell(text, isHeader: true)
                }
            }
            .background(Color.surface)
            ForEach(Array(table.rows.enumerated()), id: \.offset) { _, row in
                Divider().gridCellUnsizedAxes(.horizontal)
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { column, text in
                        cell(text, isHeader: false).fontWeight(column == 0 ? .medium : nil)
                    }
                }
            }
        }
        .clipShape(.rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.hairline) }
    }

    private func cell(_ text: String, isHeader: Bool) -> some View {
        InlineText(text.isEmpty ? " " : text, size: 13)
            .fontWeight(isHeader ? .semibold : nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
    }
}
