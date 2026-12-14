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
                        Text(word.uppercased())
                            .font(Library.serif(30, bold: true))
                            .tracking(1)
                            .foregroundStyle(Library.ink)
                        Rectangle().fill(Library.gilt.opacity(0.5)).frame(height: 0.75)
                        if definition.isEmpty {
                            Text("The dictionary has no definition for this word.")
                                .font(Library.serif(17, italic: true))
                                .foregroundStyle(Library.faded)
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
            .navigationTitle("From the dictionary")
            .navigationBarTitleDisplayMode(.inline)
            .libraryScreen()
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
                                .font(Library.serif(17, bold: true))
                                .foregroundStyle(Library.gilt)
                                .frame(minWidth: 22, alignment: .trailing)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(sense.text)
                                    .font(Library.serif(18))
                                    .foregroundStyle(Library.ink)
                                ForEach(sense.examples, id: \.self) { example in
                                    Text("“\(example)”")
                                        .font(Library.serif(16, italic: true))
                                        .foregroundStyle(Library.faded)
                                }
                            }
                        }
                    }
                }
            }
            ForEach(Array(definition.links.enumerated()), id: \.offset) { _, link in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 4) {
                        Text(link.relation).font(Library.serif(depth == 0 ? 18 : 16, italic: true))
                        Text(link.definition.word.uppercased()).font(Library.serif(depth == 0 ? 18 : 16, bold: true))
                        if let note = link.note {
                            Text("(\(note))").font(Library.serif(15)).foregroundStyle(Library.faded)
                        }
                    }
                    .foregroundStyle(Library.ink)
                    if !link.definition.isEmpty {
                        DefinitionBody(definition: link.definition, depth: depth + 1)
                            .padding(.leading, 12)
                            .overlay(alignment: .leading) {
                                Rectangle().fill(Library.gilt.opacity(0.45)).frame(width: 2)
                            }
                    }
                }
            }
        }
    }
}
