import SwiftUI

struct PageDotsView: View {
    let count: Int
    let current: Int
    let onSelect: (Int) -> Void
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        if count > 1 {
            ViewThatFits(in: .horizontal) {
                dots
                ScrollViewReader { reader in
                    ScrollView(.horizontal) { dots }
                        .scrollIndicators(.hidden)
                        .onChange(of: current, initial: true) { _, index in
                            reader.scrollTo(index, anchor: .center)
                        }
                }
            }
            .padding(.horizontal, 24)
        }
    }

    private var dots: some View {
        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                Button {
                    onSelect(index)
                } label: {
                    Capsule()
                        .fill(.foreground)
                        .modifier(LauncherGlassCaption())
                        .opacity(index == current ? 1 : 0.53)
                        .frame(width: index == current ? 15 : 7, height: 7)
                        .frame(width: 26, height: LauncherLayout.pageControlHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(settings.format(.pageAccessibility, index + 1, count))
                .accessibilityAddTraits(index == current ? .isSelected : [])
            }
        }
        .animation(LaunchpadAnimation.pageIndicatorAnimation, value: current)
    }
}
