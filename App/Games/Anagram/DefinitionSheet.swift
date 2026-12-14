import SwiftUI

/// A word's definition from the SharpBlue dictionary: its meanings with
/// examples, then each word it's a form of ("Plural of ROUND") and theirs.
struct DefinitionSheet: View {
    let word: String
    let service: AnagramService
    @Environment(\.dismiss) private var dismiss
    @State private var definition: WordDefinition?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let definition {
                        if definition.isEmpty {
                            Text("The dictionary has no definition for this word.")
                                .foregroundStyle(.secondary)
                        } else {
                            DefinitionBody(definition: definition, depth: 0)
                        }
                    } else if let error {
                        Text(error).foregroundStyle(.secondary)
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle(word.uppercased())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .task(id: word) {
            do {
                definition = try await service.define(word)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct DefinitionBody: View {
    let definition: WordDefinition
    let depth: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !definition.senses.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(definition.senses.enumerated()), id: \.offset) { i, sense in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(i + 1).")
                                .font(.body.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(minWidth: 22, alignment: .trailing)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(sense.text)
                                ForEach(sense.examples, id: \.self) { example in
                                    Text("“\(example)”")
                                        .font(.callout.italic())
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            ForEach(Array(definition.links.enumerated()), id: \.offset) { _, link in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 4) {
                        Text(link.relation)
                        Text(link.definition.word.uppercased()).bold()
                        if let note = link.note {
                            Text("(\(note))").foregroundStyle(.secondary)
                        }
                    }
                    .font(depth == 0 ? .headline : .subheadline)
                    if !link.definition.isEmpty {
                        DefinitionBody(definition: link.definition, depth: depth + 1)
                            .padding(.leading, 12)
                            .overlay(alignment: .leading) {
                                Rectangle().fill(Color.secondary.opacity(0.25)).frame(width: 2)
                            }
                    }
                }
            }
        }
    }
}
