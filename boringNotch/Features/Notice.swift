//
//  Notice.swift
//  boringNotch
//
//  The line that drops out of the closed notch for a message or a finished timer.
//

import SwiftUI

struct Notice: Identifiable {
    let id = UUID()
    /// Whose notice it is, so a newer one can replace or withdraw it.
    let source: String
    /// Where the notch opens while this notice is showing.
    let tab: NotchTab
    let title: String
    let text: String
    let symbol: String
    var color: Color = .white
    /// Shown in a circle with the symbol as a badge, e.g. someone's profile picture.
    var picture: NSImage?
    var action: (() -> Void)?
}

@MainActor
final class NoticeCenter: ObservableObject {
    static let shared = NoticeCenter()

    @Published private(set) var current: Notice?
    private var hideTask: Task<Void, Never>?

    func show(_ notice: Notice, for seconds: Double = 6) {
        hideTask?.cancel()
        withAnimation(.smooth) { current = notice }
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func select(_ notice: Notice) {
        dismiss()
        notice.action?()
    }

    func dismiss(source: String? = nil) {
        guard let current, source == nil || current.source == source else { return }
        hideTask?.cancel()
        withAnimation(.smooth) { self.current = nil }
    }
}

struct NoticeView: View {
    let notice: Notice
    let onSelect: () -> Void

    var body: some View {
        ClickableRow(onSelect: notice.action == nil ? nil : onSelect, help: notice.source, inset: 0) {
            HStack(spacing: 8) {
                icon
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(notice.title).fontWeight(.semibold).foregroundStyle(.white)
                            .lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(notice.source).foregroundStyle(.gray).fixedSize()
                    }
                    Text(notice.text).foregroundStyle(.gray).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.caption)
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var icon: some View {
        if let picture = notice.picture {
            Image(nsImage: picture)
                .resizable()
                .scaledToFill()
                .frame(width: 26, height: 26)
                .clipShape(Circle())
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: notice.symbol)
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 13, height: 13)
                        .background(Circle().fill(notice.color))
                        .overlay(Circle().strokeBorder(.black, lineWidth: 1))
                        .offset(x: 3, y: 2)
                }
        } else {
            Image(systemName: notice.symbol)
                .foregroundStyle(notice.color)
                .frame(width: 26, height: 26)
                .background(Circle().fill(notice.color.opacity(0.2)))
        }
    }
}
