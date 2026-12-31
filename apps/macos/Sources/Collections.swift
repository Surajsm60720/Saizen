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

struct CollectionMenu: View {
    let collections: Collections
    let anime: Anime
    @State private var adding = false
    @State private var name = ""

    var body: some View {
        Menu {
            ForEach(collections.lists) { list in
                Button {
                    collections.toggle(list.name, anime: anime)
                } label: {
                    if list.items.contains(where: { $0.id == anime.id }) {
                        Label(list.name, systemImage: "checkmark")
                    } else { Text(list.name) }
                }
            }
            Button("New collection") { name = ""; adding = true }
        } label: {
            Image(systemName: collections.lists.contains { $0.items.contains { $0.id == anime.id } }
                  ? "rectangle.stack.fill" : "rectangle.stack")
        }
        .menuStyle(.button)
        .buttonStyle(RoundIconButtonStyle())
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Collections")
        .accessibilityLabel("Collections")
        .alert("New collection", isPresented: $adding) {
            TextField("Name", text: $name)
            Button("Create") { collections.create(name, anime: anime) }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          collections.lists.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame })
            Button("Cancel", role: .cancel) {}
        }
    }
}
