//
//  MessageStore.swift
//  boringNotch
//

import Foundation

@MainActor
final class MessageStore: ObservableObject {
    static let shared = MessageStore()

    @Published private(set) var hasUnread = false
}
