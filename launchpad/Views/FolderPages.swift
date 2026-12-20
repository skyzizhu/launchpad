import SwiftUI

/// A folder that fits in its shell never mounts a pager. For larger folders,
/// use the launcher's input filtering and interruptible spring.
struct FolderPages<Content: View>: View {
    let metrics: FolderPanelMetrics
    @Binding var page: Int
    let enabled: Bool
    let drag: GridDragSession
    let clearSelection: () -> Void
    let activateSelection: () -> Void
    let startsOnItem: (CGPoint) -> Bool
    @ViewBuilder let content: (Int) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var motion = PagingMotion()
    @State private var dragging = false
    @GestureState private var mouseActive = false

    private var width: CGFloat { metrics.panelWidth }
    private var count: Int { metrics.pageCount }
    private var pageIsStable: Bool { !motion.isTracking && motion.target == nil && motion.position == CGFloat(page) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                ForEach(0..<count, id: \.self) { index in
                    content(index)
                        .frame(width: width)
                        .allowsHitTesting(index == page && pageIsStable)
                        .accessibilityHidden(index != page || !pageIsStable)
                        .offset(x: (CGFloat(index) - motion.position) * width)
                }
                HorizontalPagerEventView(enabled: enabled && !drag.isDragging && !dragging,
                                         settling: enabled && motion.target != nil,
                                         onFrame: { _ = motion.advance(by: $0, width: width) },
                                         onAction: handle)
                    .allowsHitTesting(false)
            }
            .frame(width: width, height: max(0, metrics.panelHeight - LauncherLayout.pageControlHeight))
            .clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(mousePan)
            PageDotsView(count: count, current: page) { select($0) }
                .frame(height: LauncherLayout.pageControlHeight)
        }
        .onChange(of: page) { _, next in
            if motion.target != next && motion.position != CGFloat(next) { settle(next) }
        }
        .onChange(of: count, initial: true) { _, count in
            page = min(page, count - 1)
            motion = PagingMotion(page: page)
        }
        .onChange(of: enabled) { _, enabled in
            if !enabled { dragging = false; motion = PagingMotion(page: page) }
        }
        .onChange(of: mouseActive) { _, active in
            // AppKit can cancel a drag without delivering onEnded.
            if !active && dragging {
                dragging = false
                settle(page)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .orbitPadActivateFolderSelection)) { _ in
            if enabled && !drag.isDragging && pageIsStable { activateSelection() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .orbitPadPageLeft)) { _ in
            if enabled && !drag.isDragging { select(page - 1) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .orbitPadPageRight)) { _ in
            if enabled && !drag.isDragging { select(page + 1) }
        }
    }

    private var mousePan: some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .named(FolderHeroCoordinateSpace.name))
            .updating($mouseActive) { _, active, _ in active = true }
            .onChanged { value in
                guard enabled, !drag.isDragging else { return }
                if !dragging {
                    guard abs(value.translation.width) >= abs(value.translation.height),
                          !startsOnItem(value.startLocation) else { return }
                    dragging = true
                }
                handle(.offset(value.translation.width))
            }
            .onEnded { value in
                guard dragging else { return }
                dragging = false
                handle(.release(distance: value.translation.width, velocity: value.velocity.width))
            }
    }

    private func handle(_ action: PagingInput.Action) {
        switch action {
        case .step(let step): select(page + step)
        case .offset(let distance):
            if pageIsStable { OrbitPadPanel.dismissToolTips() }
            motion.track(distance: distance, width: width, count: count)
        case .release(let distance, let speed):
            let next = motion.destination(distance: distance, speed: speed, width: width, count: count)
            select(next, velocity: -speed / max(1, width))
        }
    }

    private func select(_ index: Int, velocity: CGFloat? = nil) {
        let next = min(count - 1, max(0, index))
        if next != page { clearSelection() }
        page = next
        settle(next, velocity: velocity)
    }

    private func settle(_ next: Int, velocity: CGFloat? = nil) {
        if motion.position != CGFloat(next) { OrbitPadPanel.dismissToolTips() }
        if reduceMotion || !enabled {
            motion = PagingMotion(page: next)
        } else {
            motion.settle(to: next, releaseVelocity: velocity)
        }
    }
}
