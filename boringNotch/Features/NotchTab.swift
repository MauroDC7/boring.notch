//
//  NotchTab.swift
//  boringNotch
//
//  The buttons at the top of the open notch that switch between its functions.
//

import Defaults
import SwiftUI

extension Defaults.Keys {
    static let focusEnabled = Key<Bool>("focusEnabled", default: true)
    static let todoEnabled = Key<Bool>("todoEnabled", default: true)
}

enum NotchTab: CaseIterable, Identifiable {
    case home, focus, todo

    var id: Self { self }

    var symbol: String {
        switch self {
        case .home: return "music.note"
        case .focus: return "timer"
        case .todo: return "checklist"
        }
    }

    var title: String {
        switch self {
        case .home: return "Muziek en Claude"
        case .focus: return "Focustimer"
        case .todo: return "Taken"
        }
    }
}

struct NotchTabBar: View {
    @Binding var tab: NotchTab
    @Default(.focusEnabled) private var focusEnabled
    @Default(.todoEnabled) private var todoEnabled
    @Namespace private var selection

    private var tabs: [NotchTab] {
        NotchTab.allCases.filter {
            switch $0 {
            case .home: return true
            case .focus: return focusEnabled
            case .todo: return todoEnabled
            }
        }
    }

    var body: some View {
        // With everything turned off there is nothing to switch between.
        HStack(spacing: 2) {
            if tabs.count > 1 { ForEach(tabs, content: button) }
        }
        .onChange(of: tabs, initial: true) {
            if !tabs.contains(tab) { tab = .home }
        }
    }

    private func button(_ item: NotchTab) -> some View {
        Button {
            withAnimation(.smooth(duration: 0.25)) { tab = item }
        } label: {
            Image(systemName: item.symbol)
                .imageScale(.medium)
                .foregroundStyle(tab == item ? .white : .gray)
                .frame(width: 34, height: 24)
                .background {
                    if tab == item {
                        Capsule().fill(.white.opacity(0.15)).matchedGeometryEffect(id: "tab", in: selection)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .font(.system(.headline, design: .rounded))
        .help(item.title)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(tab == item ? .isSelected : [])
    }
}
