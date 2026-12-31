//
//  TodoStore.swift
//  boringNotch
//

import Defaults
import Foundation

struct TodoItem: Codable, Defaults.Serializable, Identifiable, Equatable {
    var id = UUID()
    let text: String
    var done = false
}

extension Defaults.Keys {
    static let todoItems = Key<[TodoItem]>("todoItems", default: [])
}

@MainActor
final class TodoStore: ObservableObject {
    static let shared = TodoStore()

    /// In the order they were added, so a task you reopen goes back to its place.
    @Published private(set) var items: [TodoItem] {
        didSet { Defaults[key] = items }
    }
    /// Lives here because the view goes away when the notch closes.
    @Published var draft = ""

    private let key: Defaults.Key<[TodoItem]>

    init(key: Defaults.Key<[TodoItem]> = .todoItems) {
        self.key = key
        items = Defaults[key]
    }

    var sorted: [TodoItem] { items.filter { !$0.done } + items.filter(\.done) }

    func addDraft() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        if !text.isEmpty { items.append(TodoItem(text: text)) }
    }

    func toggle(_ item: TodoItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].done.toggle()
    }

    func delete(_ item: TodoItem) {
        items.removeAll { $0.id == item.id }
    }

    func clearFinished() {
        items.removeAll(where: \.done)
    }
}
