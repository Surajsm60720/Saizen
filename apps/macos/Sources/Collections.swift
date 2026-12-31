import SwiftUI

@MainActor
@Observable
final class Collections {
    struct List: Identifiable, Codable {
        let name: String
        var items: [Anime]
        var id: String { name }
    }

    private(set) var lists: [List] = []
    private let key = "collections"

    init() {
        if let data = UserDefaults.standard.data(forKey: key) {
            lists = (try? JSONDecoder().decode([List].self, from: data)) ?? []
        }
    }

    func create(_ name: String, anime: Anime) {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !lists.contains(where: { $0.name.caseInsensitiveCompare(value) == .orderedSame }) else { return }
        lists.append(List(name: value, items: [anime]))
        save()
    }

    func toggle(_ name: String, anime: Anime) {
        guard let index = lists.firstIndex(where: { $0.name == name }) else { return }
        if lists[index].items.contains(where: { $0.id == anime.id }) {
            lists[index].items.removeAll { $0.id == anime.id }
        } else {
            lists[index].items.append(anime)
        }
        save()
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(lists), forKey: key)
    }
}

/// The round Collections button on a title, opening the collections sheet.
struct CollectionMenu: View {
    let collections: Collections
    let anime: Anime
    @State private var open = false

    var body: some View {
        let member = collections.lists.contains { $0.items.contains { $0.id == anime.id } }
        Button { open = true } label: {
            Image(systemName: member ? "rectangle.stack.fill" : "rectangle.stack")
        }
        .buttonStyle(RoundIconButtonStyle())
        .help("Collections")
        .accessibilityLabel("Collections")
        .accessibilityValue(member ? "In a collection" : "Not in a collection")
        .sheet(isPresented: $open) { CollectionSheet(collections: collections, anime: anime) }
    }
}

struct CollectionSheet: View {
    let collections: Collections
    let anime: Anime
    @Environment(\.dismiss) private var dismiss
    @Environment(Appearance.self) private var appearance
    @State private var name = ""
    @FocusState private var naming: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var duplicate: Bool { collections.lists.contains { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame } }

    var body: some View {
        SheetScaffold(title: "Collections", subtitle: anime.name) {
            GroupedSection(footer: duplicate ? "You already have a collection with this name." : nil) {
                HStack(spacing: 12) {
                    TextField("New collection", text: $name).textFieldStyle(.plain).focused($naming)
                        .onSubmit(create).accessibilityLabel("Collection name")
                    Button("Create", action: create).buttonStyle(PressFeedback())
                        .font(.ui(14, .semibold)).foregroundStyle(appearance.accent)
                        .disabled(trimmed.isEmpty || duplicate)
                }
                .padding(.horizontal, 16).frame(minHeight: 46)
            }
            if collections.lists.isEmpty {
                Text("Name a collection to add this title to it.").font(.ui(13)).foregroundStyle(Color.text2)
                    .padding(.horizontal, 16)
            } else {
                GroupedSection(footer: "Collections are saved on this Mac.") {
                    ForEach(collections.lists) { list in
                        let member = list.items.contains { $0.id == anime.id }
                        Button { collections.toggle(list.name, anime: anime) } label: {
                            GroupedRow(title: list.name, detail: list.items.count == 1 ? "1 title" : "\(list.items.count) titles") {
                                Image(systemName: "checkmark").font(.ui(14, .bold)).foregroundStyle(appearance.accent)
                                    .opacity(member ? 1 : 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressFeedback())
                        .accessibilityLabel(list.name)
                        .accessibilityValue(member ? "Contains this title" : "Doesn’t contain this title")
                        .accessibilityAddTraits(member ? .isSelected : [])
                    }
                }
            }
        } actions: {
            Button("Done") { create(); dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(PrimaryButtonStyle())
        }
        .frame(width: 440, height: 460)
        .onAppear { naming = collections.lists.isEmpty }
    }

    private func create() {
        guard !trimmed.isEmpty, !duplicate else { return }
        collections.create(trimmed, anime: anime)
        name = ""
    }
}
