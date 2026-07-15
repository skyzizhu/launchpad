//
//  PageDotsView.swift
//  OrbitPad
//
//  Bottom-center page indicator. Hidden when only one page is showing.
//

import SwiftUI

struct PageDotsView: View {
    let count: Int
    @Binding var current: Int
    var onSelect: (Int) -> Void
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        if count <= 1 { EmptyView() } else {
            HStack(spacing: 8) {
                ForEach(0..<count, id: \.self) { index in
                    Circle()
                        .fill(index == current
                              ? Color.white.opacity(0.95)
                              : Color.white.opacity(0.32))
                        .frame(width: index == current ? 7.5 : 6.5,
                               height: index == current ? 7.5 : 6.5)
                        .onTapGesture { onSelect(index) }
                        .accessibilityLabel(settings.format(.pageAccessibility, index + 1, count))
                        .accessibilityAddTraits(index == current ? [.isSelected, .isButton] : .isButton)
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 14)
            .contentShape(Rectangle())
            .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
        }
    }
}
