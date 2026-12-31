//
//  TodoViews.swift
//  boringNotch
//

import Defaults
import SwiftUI

struct TodoTabView: View {
    @EnvironmentObject private var vm: BoringViewModel
    @ObservedObject var store = TodoStore.shared
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                field
                if store.items.contains(where: \.done) {
                    Button("Wis afgeronde") { withAnimation(.smooth) { store.clearFinished() } }
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundStyle(.gray)
                        .padding(.trailing, 4)
                }
            }
            if store.items.isEmpty {
                Text("Niets te doen. Lekker rustig.")
                    .font(.callout)
                    .foregroundStyle(.gray)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list
            }
        }
    }

    private var field: some View {
        TextField("Nieuwe taak", text: $store.draft, prompt: Text("Nieuwe taak").foregroundStyle(.gray))
            .textFieldStyle(.plain)
            .font(.callout)
            .foregroundStyle(.white)
            .focused($typing)
            .onSubmit { withAnimation(.smooth) { store.addDraft() } }
            .onExitCommand { typing = false }
            // Holds the notch open while you type, also when the mouse leaves it.
            .onChange(of: typing) { vm.isTyping = typing }
            // Closing or switching tabs ends it right away; this view only goes after its animation.
            .onReceive(vm.$isTyping.dropFirst()) { if !$0 { typing = false } }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(typing ? 0.15 : 0.08)))
            .onTapGesture { typing = true }  // The field itself is smaller than its background.
    }

    private var list: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 12, alignment: .top), count: 2), spacing: 0) {
                ForEach(store.sorted) { item in
                    TodoRow(item: item, store: store)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

private struct TodoRow: View {
    let item: TodoItem
    let store: TodoStore
    @State private var hovering = false

    var body: some View {
        ClickableRow(onSelect: { withAnimation(.smooth) { store.toggle(item) } }, help: item.text) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(.gray)
                    .accessibilityHidden(true)
                Text(item.text)
                    .strikethrough(item.done)
                    .foregroundStyle(item.done ? .gray : .white)
                    .lineLimit(2)
            }
            .font(.callout)
            .padding(.trailing, 18)
        }
        .accessibilityValue(item.done ? "Afgerond" : "Open")
        .accessibilityAction(named: "Verwijder", delete)
        .overlay(alignment: .trailing) {
            if hovering {
                Button(action: delete) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.gray)
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Verwijder")
                .accessibilityHidden(true)
            }
        }
        .onHover { hovering = $0 }
    }

    private func delete() {
        withAnimation(.smooth) { store.delete(item) }
    }
}

struct TodoSettings: View {
    var body: some View {
        Section("Taken") {
            Defaults.Toggle(key: .todoEnabled) { Text("Takenlijst in de notch tonen") }
        }
    }
}
