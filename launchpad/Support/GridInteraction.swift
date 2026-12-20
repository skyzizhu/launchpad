import SwiftUI

struct GridDragAppearance: Equatable {
    var itemID: String?
    var candidateID: String?
    var armed = false
}

extension GridGeometry {
    func iconCenter(_ index: Int) -> CGPoint {
        CGPoint(x: horizontalInset + cellWidth / 2 + CGFloat(index % columns) * (cellWidth + interitemSpacing),
                y: topInset + verticalPadding + iconSize / 2 + CGFloat(index / columns) * (itemHeight + lineSpacing))
    }

    /// Slot hit tests never follow the moving SwiftUI cells. A small dead band
    /// keeps a pointer on a boundary from repeatedly swapping two neighbors.
    func slot(at point: CGPoint, keeping old: Int? = nil) -> Int? {
        let dx = cellWidth + interitemSpacing, dy = itemHeight + lineSpacing
        guard dx > 0, dy > 0, point.x.isFinite, point.y.isFinite else { return nil }
        let x = (point.x - horizontalInset + interitemSpacing / 2) / dx
        let y = (point.y - topInset + lineSpacing / 2) / dy
        guard x >= 0, x < CGFloat(columns), y >= 0, y < CGFloat(rows) else { return nil }
        if let old, abs(x - CGFloat(old % columns) - 0.5) < 0.56,
           abs(y - CGFloat(old / columns) - 0.5) < 0.56 { return old }
        return Int(y) * columns + Int(x)
    }

    func dragSource(at point: CGPoint, count: Int, label: (Int) -> String? = { _ in nil }) -> Int? {
        guard let index = slot(at: point), index < count else { return nil }
        let center = iconCenter(index)
        let rect = CGRect(x: center.x - iconSize / 2, y: center.y - iconSize / 2,
                          width: iconSize, height: iconSize)
        if LaunchIconShape().path(in: rect).contains(point) { return index }
        // Measure only the one label under the mouse, once at gesture start.
        let top = rect.maxY + labelSpacing
        guard (top...top + labelHeight).contains(point.y) else { return nil }
        var width = labelWidth
        if let title = label(index) {
            let font = NSFont.systemFont(ofSize: iconSize < 60 ? 12 : 14, weight: .medium)
            width = min(width, (title as NSString).size(withAttributes: [.font: font]).width.rounded(.up))
        }
        return abs(point.x - center.x) <= width / 2 ? index : nil
    }

    func mergeZone(at index: Int) -> CGRect {
        let center = iconCenter(index)
        let radius = iconSize * 0.38
        return CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
    }
}

enum GridDragDestination: Equatable {
    case inactive
    case origin
    case blank(Int)
    case reorder(String)
    /// A precise mouse-up on a visible icon needs no dwell.
    case merge(String)
    case hover(String, insertion: String? = nil, folder: Bool = false)
    case edge(Int)
    case folderSlot(Int)
    case folderEdge(Int)
    case eject
}

/// Edge scrolling is driven by the window's display refresh, including on
/// ProMotion screens. Scrolling speed is independent of the pointer sample rate.
@MainActor
final class DragScrollDriver: NSObject {
    private var link: CADisplayLink?
    private var previous: TimeInterval?
    private var advance: ((CGFloat) -> Void)?
    private var speed: CGFloat = 0
    var isScrolling: Bool { link != nil }

    static func velocity(y: CGFloat, height: CGFloat) -> CGFloat {
        guard height > 0 else { return 0 }
        // Leave the centers of the first and last visible rows available for drops.
        let band = min(32, height * 0.10)
        let distance = max(-1, min(1, (max(0, y - height + band) - max(0, band - y)) / band))
        return distance * abs(distance) * min(900, height * 1.8)
    }

    func update(window: NSWindow?, velocity: CGFloat, advance: @escaping (CGFloat) -> Void) {
        guard velocity != 0, let window else { stop(); return }
        speed = velocity
        self.advance = advance
        guard link == nil else { return }
        let display = window.displayLink(target: self, selector: #selector(tick))
        display.add(to: .main, forMode: .common)
        link = display
    }

    @objc private func tick(_ display: CADisplayLink) {
        let dt = min(1.0 / 30, max(0, display.targetTimestamp - (previous ?? display.timestamp)))
        previous = display.targetTimestamp
        advance?(speed * dt)
    }

    func stop() {
        link?.invalidate()
        link = nil
        previous = nil
        advance = nil
    }
}

/// Absolute deadlines relative to entering one target. A new target replaces
/// the entire sequence; pointer samples within it do not restart the dwell.
struct DragTimeline {
    enum Action: Equatable { case preview, highlight, arm, open, turn(Int), turnFolder(Int), exit }
    struct Cue: Equatable {
        let delay: Int
        let action: Action
        init(_ delay: Int, _ action: Action) { self.delay = delay; self.action = action }
    }

    static func cues(for target: GridDragDestination) -> [Cue] {
        switch target {
        case .hover(_, _, true): return [Cue(55, .highlight), Cue(145, .arm), Cue(600, .open)]
        case .hover: return [Cue(55, .highlight), Cue(165, .arm)]
        case .reorder: return [Cue(145, .preview)]
        case .merge: return []
        case .folderSlot: return [Cue(72, .preview)]
        case .blank: return [Cue(48, .preview)]
        case .edge(let page): return [Cue(360, .turn(page))]
        case .folderEdge(let page): return [Cue(360, .turnFolder(page))]
        case .eject: return [Cue(260, .exit)]
        case .origin, .inactive: return [Cue(0, .preview)]
        }
    }
}

/// The session owns pointer capture, the dwell clock and the lifted icon.
/// Projection and final placement belong to GridDragOperation.
@MainActor @Observable
final class GridDragSession {
    private(set) var operation: GridDragOperation?
    private(set) var item: GridItem?
    private(set) var appearance = GridDragAppearance()
    private(set) var position = CGPoint.zero
    private(set) var landing = false
    private(set) var landingScale: CGFloat = 1
    var folderPreview: [AppItem]? { operation?.children }
    var folderPage = 0
    var isDragging: Bool { operation != nil }
    var isExporting = false
    var usingSystemImage = false
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private(set) var pointer = CGPoint.zero
    @ObservationIgnored private var grabOffset = CGSize.zero
    @ObservationIgnored private var reorderAnchor: CGPoint?
    @ObservationIgnored private(set) var destination: GridDragDestination = .inactive
    @ObservationIgnored let autoScroll = DragScrollDriver()
    @ObservationIgnored private(set) var sourceFolderPage = 0
    @ObservationIgnored private(set) var sourceFolderOffset: CGFloat = 0
    @ObservationIgnored private(set) var sourceHomeOffset: CGFloat = 0
    @ObservationIgnored var cancelled = false

    func begin(_ drag: GridDragOperation, offset: CGSize, homeOffset: CGFloat, folderOffset: CGFloat) {
        finish()
        operation = drag
        item = drag.item
        sourceFolderPage = folderPage
        sourceHomeOffset = homeOffset
        sourceFolderOffset = folderOffset
        grabOffset = offset
        appearance = GridDragAppearance(itemID: drag.item.id)
    }

    func move(to point: CGPoint) {
        pointer = point
        position = CGPoint(x: point.x + grabOffset.width, y: point.y + grabOffset.height)
    }

    func clearTarget() {
        generation += 1
        pending?.cancel()
        pending = nil
        reorderAnchor = nil
        destination = .inactive
        if appearance.candidateID != nil { appearance = GridDragAppearance(itemID: item?.id) }
    }

    func track(_ target: GridDragDestination, perform: @escaping @MainActor (DragTimeline.Action) -> Void) {
        guard let operation else { return }
        if target == destination {
            // Crossing a slot on the way to its center must not push the
            // intended icon aside. Ignore small hand tremors while resting.
            guard let anchor = reorderAnchor else { return }
            let distance = hypot(position.x - anchor.x, position.y - anchor.y)
            if case .folderSlot = target {
                guard distance > 16 else { return }
            } else if distance <= 6 { return }
        }
        clearTarget()
        destination = target
        if case .reorder = target, item?.app != nil { reorderAnchor = position }
        if case .folderSlot = target { reorderAnchor = position }
        let token = generation
        let entered = ContinuousClock.now
        let cues = DragTimeline.cues(for: target)
        guard !cues.isEmpty else { return }
        if cues.first?.delay == 0 { operation.preview(target); return }
        pending = Task { [weak self] in
            for cue in cues {
                do { try await Task.sleep(until: entered.advanced(by: .milliseconds(cue.delay)), clock: .continuous) }
                catch { return }
                guard let self, self.generation == token, self.operation === operation, !Task.isCancelled else { return }
                switch cue.action {
                case .preview:
                    self.reorderAnchor = nil
                    operation.preview(target)
                case .highlight:
                    guard case .hover(let id, _, _) = target else { return }
                    operation.preview(target)
                    self.appearance.candidateID = id
                case .arm:
                    self.appearance.armed = true
                    perform(.arm)
                default: perform(cue.action)
                }
            }
        }
    }

    func endProjection() {
        clearTarget()
        autoScroll.stop()
        isExporting = false
        usingSystemImage = false
        operation = nil
    }

    /// Keep the lifted image and its hidden slot together until landing.
    /// After a page change or auto-scroll the source may be offscreen.
    func cancelProjection(allowReturn: Bool, homeOffset: CGFloat, folderOffset: CGFloat) -> Bool {
        guard allowReturn, !isExporting, let operation, operation.isInSourceGrid,
              folderPage == sourceFolderPage,
              !operation.vertical || (abs(homeOffset - sourceHomeOffset) < 1 &&
                                      abs(folderOffset - sourceFolderOffset) < 1) else {
            finish()
            return false
        }
        endProjection()
        return true
    }

    func land(at center: CGPoint, scale: CGFloat = 1, reduceMotion: Bool) {
        guard !reduceMotion, item != nil else { finish(); return }
        landing = true
        let token = generation
        withAnimation(.snappy(duration: scale < 1 ? 0.22 : 0.18, extraBounce: 0), completionCriteria: .logicallyComplete) {
            position = center
            landingScale = scale
        } completion: {
            guard self.generation == token else { return }
            self.finish()
        }
    }

    func finish() {
        endProjection()
        landing = false
        landingScale = 1
        item = nil
        appearance = GridDragAppearance()
    }
}

struct LiftedGridIcon: View {
    let session: GridDragSession
    let size: CGFloat
    @EnvironmentObject private var icons: IconCache
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !session.usingSystemImage, let item = session.item {
            Group {
                switch item {
                case .app(let app):
                    Image(nsImage: icons.appIcon(for: app)).resizable().scaledToFit()
                case .folder(let folder):
                    FolderHeroIconView(folder: folder, size: size, reportsFrame: false)
                }
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(session.landing ? 0 : 0.3), radius: 8, y: 5)
            .scaleEffect(reduceMotion ? 1 : (session.landing ? session.landingScale :
                                              (session.appearance.armed ? 0.68 : 1.05)))
            .animation(reduceMotion ? nil : .smooth(duration: session.landing ? 0.20 : 0.13),
                       value: session.appearance.armed)
            .modifier(LiftedIconPosition(session: session))
            .transaction { if !session.landing { $0.animation = nil } }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Only placement observes the high-frequency pointer position. The image,
/// shadow and folder artwork stay unchanged between drop-target transitions.
private struct LiftedIconPosition: ViewModifier {
    let session: GridDragSession

    func body(content: Content) -> some View {
        content.position(session.position)
    }
}
