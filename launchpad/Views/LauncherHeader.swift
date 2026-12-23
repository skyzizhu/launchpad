import SwiftUI

extension EnvironmentValues {
    @Entry var newAppIDs: Set<String> = []
    @Entry var lightLauncherHeader = false
    @Entry var desktopFrostHeader = false
}

struct AppShortcutActions: View {
    let app: AppItem
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var viewModel: OrbitPadViewModel

    var body: some View {
        let pinned = viewModel.highlights.pinned.contains { $0.id == app.id }
        Button(settings.text(pinned ? .unpinApp : .pinApp), systemImage: pinned ? "pin.slash" : "pin") {
            viewModel.togglePin(app)
        }
        if !app.isLauncher && settings.showFrequentApps {
            let excluded = viewModel.excludedFromFrequent.contains(app.id)
            Button(settings.text(excluded ? .allowFrequent : .excludeFrequent),
                   systemImage: excluded ? "eye" : "eye.slash") {
                viewModel.setFrequentExclusion(!excluded, for: app, showFrequentApps: settings.showFrequentApps)
            }
        }
    }
}

/// Reserve room for both groups before spending any space on labels.
/// Each 36-point button has a 2-point gap, with 4 points at each end.
struct SuggestionLayout {
    let latest: Int
    let frequent: Int
    let titles: Bool
    let names: Bool

    init(width: CGFloat, recentCount: Int, frequentCount: Int, titleWidth: CGFloat) {
        let both = recentCount > 0 && frequentCount > 0 && width >= 98
        let space = width - (both ? 22 : 6)
        let slots = max(0, Int(space / 38))
        let reserve = recentCount > 0 ? 1 : 0
        frequent = both || recentCount == 0
            ? min(AppHighlights.frequentLimit, frequentCount, max(0, slots - reserve)) : 0
        let minimum = frequent + reserve
        titles = space >= CGFloat(minimum) * 38 + titleWidth
        let capacity = max(0, Int((space - (titles ? titleWidth : 0)) / 38))
        latest = min(recentCount, max(0, capacity - frequent))
        names = titles && latest > 0 && latest <= 2 && latest == recentCount
            && space >= titleWidth + CGFloat(frequent) * 38 + CGFloat(latest) * 134
    }
}

struct PinnedStripLayout {
    let showsPin: Bool
    let viewport: CGFloat
    let limit: CGFloat

    init(width: CGFloat, count: Int) {
        showsPin = width >= 70
        let content = max(0, CGFloat(count) * 38 - 2)
        viewport = min(content, max(0, width - (showsPin ? 34 : 8)))
        limit = content - viewport
    }
}

struct NewAppBadge: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Text(settings.text(.newBadge))
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .frame(height: 17)
            .background(Color(red: 0.04, green: 0.37, blue: 0.86), in: Capsule())
            .fixedSize()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Keep search centered and preserve all 35 grid slots, even when the
/// frequent list changes or the last new app is launched.
struct LauncherHeader: View {
    // One 36-point shortcut and the capsule's two 4-point insets.
    private static let minimumShortcutWidth: CGFloat = 44

    let width: CGFloat
    let highlights: AppHighlights
    @Binding var text: String
    @FocusState.Binding var isFocused: Bool
    let onOpenSettings: () -> Void
    let onLaunch: (AppItem) -> Void
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var icons: IconCache
    @Environment(\.displayScale) private var displayScale
    @Environment(\.launcherMaterial) private var material
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var clearGlass: Bool { material == .liquid && !reduceTransparency && contrast != .increased }

    var body: some View {
        let available = max(1, width - 48)
        let spacing: CGFloat = 10
        let button = LauncherLayout.searchHeight
        let minimumSide = button + 2 * spacing + Self.minimumShortcutWidth
        let search = max(0, min(390, available * 0.43, max(100, available - 2 * minimumSide)))
        let side = max(0, (available - search) / 2 - spacing)
        let pinWidth = max(0, side - button - spacing)
        HStack(spacing: spacing) {
            suggestions(width: side)
                .frame(width: side, alignment: .trailing)
            SearchBarView(text: $text, isFocused: $isFocused)
                .frame(width: search)
            HStack(spacing: spacing) {
                settingsButton
                if !highlights.pinned.isEmpty && pinWidth >= Self.minimumShortcutWidth {
                    let title = settings.text(.pinnedApps)
                    PinnedStrip(width: pinWidth, count: highlights.pinned.count, title: title) {
                        ForEach(highlights.pinned) { app in
                            shortcut(app, title: title, new: highlights.newIDs.contains(app.id), showNames: false)
                        }
                    }
                }
            }
            .frame(width: side, alignment: .leading)
        }
        .frame(height: LauncherLayout.searchHeight)
        .foregroundStyle(scheme == .light ? Color.white : Color.primary)
        .modifier(LauncherControlAppearance())
        .environment(\.lightLauncherHeader, scheme == .light)
        .environment(\.desktopFrostHeader, material == .frosted && settings.launcherAppearance.background == .none
                     && !reduceTransparency && contrast == .standard)
    }

    private var settingsButton: some View {
        Button(action: onOpenSettings) {
            Image(systemName: "gearshape")
                .font(.system(size: 17, weight: .medium))
                .modifier(HeaderLabelContrast())
                .frame(width: LauncherLayout.searchHeight, height: LauncherLayout.searchHeight)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .background {
            if clearGlass {
                Circle().fill(.black.opacity(0.30))
            } else {
                HeaderControlBackground(shape: Circle())
            }
        }
        .glassEffect(clearGlass ? Glass.clear.interactive() : .identity, in: .circle)
        .overlay {
            if clearGlass && scheme == .light {
                Circle().strokeBorder(.white.opacity(0.45)).allowsHitTesting(false)
            }
        }
        .help(settings.text(.settings) + " (⌘,)")
        .accessibilityLabel(settings.text(.settings))
        .accessibilityIdentifier("launcher.settings")
    }

    @ViewBuilder private func suggestions(width: CGFloat) -> some View {
        if text.isEmpty && (!highlights.recent.isEmpty || !highlights.frequent.isEmpty) {
            let latest = settings.text(.latestApps)
            let frequent = settings.text(.frequentApps)
            let labels = (highlights.recent.isEmpty ? 0 : titleWidth(latest))
                + (highlights.frequent.isEmpty ? 0 : titleWidth(frequent))
            let layout = SuggestionLayout(width: width, recentCount: highlights.recent.count,
                                          frequentCount: highlights.frequent.count, titleWidth: labels)
            HStack(spacing: 10) {
                shortcuts(highlights.recent.prefix(layout.latest), title: latest,
                          showTitle: layout.titles, new: true, showNames: layout.names)
                shortcuts(highlights.frequent.prefix(layout.frequent), title: frequent,
                          showTitle: layout.titles, new: false, showNames: false)
            }
        } else {
            Color.clear.allowsHitTesting(false)
        }
    }

    private func titleWidth(_ title: String) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        return (title as NSString).size(withAttributes: [.font: font]).width.rounded(.up) + 16
    }

    private func shortcut(_ app: AppItem, title: String, new: Bool, showNames: Bool) -> some View {
        Button { onLaunch(app) } label: {
            HStack(spacing: 2) {
                Image(nsImage: icons.shortcutIcon(for: app, displayScale: displayScale))
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .scaledToFit()
                    .frame(width: IconCache.shortcutPoints, height: IconCache.shortcutPoints)
                    .overlay(alignment: .topTrailing) {
                        if !new { DockBadgeView(app: app, compact: true) }
                    }
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
                    .overlay(alignment: .topTrailing) {
                        if new {
                            Circle().fill(.blue).strokeBorder(.white, lineWidth: 1.2)
                                .frame(width: 9, height: 9).padding(2)
                        }
                    }
                if showNames {
                    Text(app.displayName)
                        .font(.system(size: 12, weight: .medium))
                        .modifier(HeaderLabelContrast())
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 88, alignment: .leading)
                        .padding(.trailing, 6)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(ShortcutStyle())
        .applicationFileDrag(app)
        .fixedSize(horizontal: true, vertical: false)
        .help(app.displayName)
        .accessibilityLabel("\(title), \(app.displayName)")
        .contextMenu {
            Button(settings.text(app.isLauncher ? .dismissLauncher : .open)) { onLaunch(app) }
            AppShortcutActions(app: app)
            Button(settings.text(.showInFinder)) { LauncherService.showInFinder(app.bundleURL) }
        }
        .accessibilityActions { AppShortcutActions(app: app) }
    }

    @ViewBuilder private func shortcuts(_ apps: ArraySlice<AppItem>, title: String, showTitle: Bool,
                                        new: Bool, showNames: Bool) -> some View {
        if !apps.isEmpty {
            HStack(spacing: 2) {
                if showTitle {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .modifier(HeaderLabelContrast())
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 7)
                }
                ForEach(apps) { app in
                    shortcut(app, title: title, new: new, showNames: showNames)
                }
            }
            .padding(.horizontal, 4)
            .frame(height: LauncherLayout.searchHeight)
            .background { HeaderControlBackground(shape: Capsule()) }
        }
    }

    private struct ShortcutStyle: ButtonStyle {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(!reduceMotion && configuration.isPressed ? 0.95 : 1)
                .opacity(configuration.isPressed ? 0.75 : 1)
                .animation(reduceMotion ? nil : .snappy(duration: 0.14), value: configuration.isPressed)
        }
    }
}

/// The scroll view owns trackpad momentum. Mouse drags use its current offset
/// so switching input devices or reversing direction never resets the strip.
private struct PinnedStrip<Content: View>: View {
    let width: CGFloat
    let count: Int
    let title: String
    @ViewBuilder let content: () -> Content
    @State private var position = ScrollPosition(edge: .leading)
    @State private var offset: CGFloat = 0
    @GestureState private var dragOrigin: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let layout = PinnedStripLayout(width: width, count: count)
        HStack(spacing: 2) {
            if layout.showsPin {
                Image(systemName: "pin.fill")
                    .font(.system(size: 12, weight: .medium))
                    .modifier(HeaderLabelContrast())
                    .frame(width: 24)
                    .help(title)
                    .accessibilityHidden(true)
            }
            ScrollView(.horizontal) {
                LazyHStack(spacing: 2, content: content)
                    .frame(height: LauncherLayout.searchHeight)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in
                offset = x
            }
            .frame(width: layout.viewport, height: LauncherLayout.searchHeight)
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [offset > 1 ? .clear : .black, .black],
                                   startPoint: .leading, endPoint: .trailing).frame(width: 10)
                    Color.black
                    LinearGradient(colors: [.black, offset < layout.limit - 1 ? .clear : .black],
                                   startPoint: .leading, endPoint: .trailing).frame(width: 10)
                }
            }
            .onChange(of: count) { old, new in
                guard new > old, old > 0, layout.limit > 0 else { return }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.22)) {
                    position.scrollTo(edge: .trailing)
                }
            }
            .accessibilityLabel(title)
        }
        .padding(.horizontal, 4)
        .frame(height: LauncherLayout.searchHeight)
        .background { HeaderControlBackground(shape: Capsule()) }
        .contentShape(Capsule())
        .highPriorityGesture(
            DragGesture(minimumDistance: 4)
                .updating($dragOrigin) { _, start, _ in
                    if start == nil { start = offset }
                }
                .onChanged { value in
                    let x = (dragOrigin ?? offset) - value.translation.width
                    position.scrollTo(x: min(layout.limit, max(0, x)))
                },
            isEnabled: layout.limit > 0
        )
    }
}
