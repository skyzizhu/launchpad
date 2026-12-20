import AppKit
import SwiftUI

struct SettingsView: View {
    static let minimumSize = CGSize(width: 740, height: 500)
    static let defaultSize = CGSize(width: 846, height: 624)

    @ObservedObject var settings: AppSettings
    let actions: SettingsActions
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var selectedPane = Pane.general
    @State private var hoveredPane: Pane?
    @State private var isPerformingAction = false
    @State private var completedAction: UUID?
    @State private var actionError: String?
    @State private var showsResetConfirmation = false
    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 208)
                .padding(.leading, 10)
                .padding(.vertical, 10)
            detail
        }
        .background {
            ZStack {
                if scheme == .dark {
                    Color(nsColor: .windowBackgroundColor)
                } else {
                    Color(red: 0.965, green: 0.97, blue: 0.98)
                }
                RadialGradient(colors: [.blue.opacity(0.18), .indigo.opacity(0.07), .clear],
                               center: .topLeading, startRadius: 0, endRadius: 425)
                RadialGradient(colors: [.cyan.opacity(0.09), .clear],
                               center: .bottomLeading, startRadius: 0, endRadius: 345)
            }
        }
        .ignoresSafeArea()
        .environment(\.layoutDirection, settings.layoutDirection)
        .environment(\.locale, settings.locale)
        .preferredColorScheme(settings.colorScheme)
        .onChange(of: selectedPane) { _, _ in
            completedAction = nil
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                applicationIcon.frame(width: 43, height: 43)
                Text(verbatim: "LaunchSpace")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
            }
            .padding(.horizontal, 9)
            .padding(.top, 43)
            .padding(.bottom, 20)

            VStack(spacing: 4) {
                ForEach(Pane.allCases) { pane in
                    let selected = selectedPane == pane
                    Button {
                        selectedPane = pane
                    } label: {
                        HStack(spacing: 11) {
                            SettingsSymbol(name: pane.symbol, tint: pane.tint)
                            Text(settings.text(pane.titleKey))
                                .font(.system(size: 14, weight: selected ? .semibold : .regular))
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(minHeight: 43)
                        .contentShape(Rectangle())
                        .background {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(selected ? Color.accentColor.opacity(scheme == .dark ? 0.28 : 0.14)
                                      : .primary.opacity(hoveredPane == pane ? 0.055 : 0))
                        }
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in hoveredPane = inside ? pane : nil }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("settings.pane." + pane.rawValue)
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: selectedPane)
            Spacer(minLength: 14)
            Button(action: actions.openLauncher) {
                HStack(spacing: 6) {
                    Image(systemName: "square.grid.3x3.fill")
                    Text(settings.text(.openOrbitPad))
                        .font(.system(size: 12, weight: .medium))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 26)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .padding(.horizontal, 4)
            .padding(.bottom, 6)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            let shape = RoundedRectangle(cornerRadius: 22)
            if reduceTransparency {
                shape.fill(Color(nsColor: .controlBackgroundColor))
            } else {
                Color.clear.glassEffect(.regular, in: shape)
            }
        }
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(settings.text(selectedPane.titleKey))
                    .font(.system(size: 25, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                actionStatus
            }
            .padding(.horizontal, 32)
            .padding(.top, 38)
            .padding(.bottom, 20)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    switch selectedPane {
                    case .general: generalPane
                    case .shortcuts: ShortcutSettings(settings: settings)
                    case .layout: layoutPane
                    case .about: aboutPane
                    }
                }
                .frame(maxWidth: 690, alignment: .leading)
                .padding(.horizontal, 32)
                .padding(.bottom, selectedPane == .layout ? 16 : 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .id(selectedPane)
            .transition(.opacity)
        }
        .alert(settings.text(.settings), isPresented: Binding(
            get: { actionError != nil },
            set: { if !$0 { actionError = nil } }
        )) {
            Button(settings.text(.ok), role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: selectedPane)
        .frame(maxWidth: 754)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func section<Content: View>(_ key: AppSettings.TextKey, @ViewBuilder content: @escaping () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(settings.text(key))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)
            SettingsGroup(content: content)
        }
    }

    // MARK: - General

    @ViewBuilder private var generalPane: some View {
        section(.appearance) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(AppSettings.Theme.allCases) { theme in
                    themeChoice(theme)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 17)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(settings.text(.theme))
            Divider().padding(.horizontal, 16).opacity(0.62)
            AppearanceSettings(settings: settings)
            SettingsDivider()
            SettingsRow(text: settings.text(.iconSize), symbol: "square.grid.2x2.fill", tint: .indigo) {
                Picker(settings.text(.iconSize), selection: selection(\.iconSize)) {
                    ForEach(LauncherIconSize.allCases) { size in
                        Text(settings.title(for: size)).tag(size)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
                .accessibilityIdentifier("settings.iconSize")
            }
            SettingsDivider()
            SettingsRow(text: settings.text(.showFrequentApps), symbol: "clock.arrow.circlepath", tint: .blue) {
                Toggle(settings.text(.showFrequentApps), isOn: $settings.showFrequentApps)
                    .toggleStyle(.switch).labelsHidden()
                    .accessibilityIdentifier("settings.showFrequentApps")
            }
            SettingsDivider()
            DockBadgeSettings(settings: settings)
        }

        section(.systemIntegration) {
            SettingsRow(text: settings.text(.language), symbol: "globe", tint: .blue) {
                Picker(settings.text(.language), selection: selection(\.language)) {
                    ForEach(AppSettings.Language.allCases) { language in
                        Text(settings.title(for: language)).tag(language)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsDivider()
            SettingsRow(text: settings.text(.launchAtLogin), symbol: "power", tint: .green) {
                Toggle(settings.text(.launchAtLogin), isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.setLaunchAtLogin($0) }
                )).toggleStyle(.switch).labelsHidden()
            }
            loginStatus
            SettingsDivider()
            SettingsRow(text: settings.text(.showMenuBarIcon), symbol: "menubar.rectangle", tint: .gray) {
                Toggle(settings.text(.showMenuBarIcon), isOn: $settings.showMenuBarIcon)
                    .toggleStyle(.switch).labelsHidden()
            }
            SettingsDivider()
            SettingsRow(text: settings.text(.backgroundMode), symbol: "macwindow", tint: .indigo) {
                Toggle(settings.text(.backgroundMode), isOn: $settings.runInBackground)
                    .toggleStyle(.switch).labelsHidden()
                    .accessibilityIdentifier("settings.runInBackground")
                    .accessibilityHint(settings.text(.backgroundModeHint))
            }
            Text(settings.text(.backgroundModeHint))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 52).padding(.trailing, 16).padding(.bottom, 14)
            if settings.runInBackground {
                DockShortcutSettings(settings: settings)
            }
            if settings.runInBackground && !settings.showMenuBarIcon {
                SettingsDivider()
                SettingsActionRow(text: settings.text(.quit), symbol: "power", tint: .gray, accessory: nil) {
                    NSApp.terminate(nil)
                }
            }
        }
    }

    private func themeChoice(_ theme: AppSettings.Theme) -> some View {
        SettingsPreviewChoice(title: settings.title(for: theme), selected: settings.theme == theme) {
            if settings.theme != theme { settings.theme = theme }
        } preview: { _ in
            ThemeThumbnail(theme: theme, size: settings.iconSize).frame(height: 95)
        }
        .accessibilityIdentifier("settings.theme." + theme.rawValue)
    }

    // Native pickers can call their setter during a SwiftUI view update.
    private func selection<Value: Equatable>(_ keyPath: ReferenceWritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(get: { settings[keyPath: keyPath] }, set: { value in
            DispatchQueue.main.async { [settings] in
                guard settings[keyPath: keyPath] != value else { return }
                settings[keyPath: keyPath] = value
            }
        })
    }

    @ViewBuilder private var loginStatus: some View {
        switch settings.launchAtLoginState {
        case .enabled, .disabled: EmptyView()
        case .requiresApproval:
            notice(settings.text(.launchAtLoginRequiresApproval))
            systemLink(.openLoginItemsSettings, action: settings.openLoginItemsSettings)
        case .unavailable:
            notice([settings.text(.launchAtLoginUnavailable), settings.launchAtLoginError].compactMap { $0 }.joined(separator: "\n"))
        }
    }

    private func systemLink(_ key: AppSettings.TextKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(settings.text(key))
                Image(systemName: "arrow.up.forward").font(.system(size: 10, weight: .semibold))
            }
        }
        .buttonStyle(.link)
        .font(.system(size: 12, weight: .medium))
        .padding(.leading, 52)
        .padding(.trailing, 16)
        .padding(.bottom, 15)
    }

    private func notice(_ message: String, title: String? = nil) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                if let title { Text(title).fontWeight(.semibold) }
                Text(message).textSelection(.enabled)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.system(size: 12))
        .lineSpacing(2)
        .padding(12)
        .background(.orange.opacity(0.10), in: .rect(cornerRadius: 10))
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
    }

    // MARK: - Layout

    private var vertical: Bool { settings.scrollDirection == .vertical }

    private func scrollChoice(_ direction: LauncherScrollDirection) -> some View {
        let title = settings.text(direction == .horizontal ? .horizontalPages : .verticalScroll)
        return SettingsPreviewChoice(title: title, selected: settings.scrollDirection == direction) {
            if settings.scrollDirection != direction { settings.scrollDirection = direction }
        } preview: { hovered in
            ScrollDirectionThumbnail(direction: direction, size: settings.iconSize, hovered: hovered)
                .frame(height: 138)
        }
        .accessibilityIdentifier("settings.scrollDirection." + direction.rawValue)
    }

    private var layoutPane: some View {
        VStack(alignment: .leading, spacing: 16) {
            section(.scrollDirection) {
                HStack(alignment: .top, spacing: 16) {
                    scrollChoice(.horizontal)
                    scrollChoice(.vertical)
                }
                .padding(.horizontal, 18)
                .padding(.top, 17)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(settings.text(.scrollDirection))
                Text(settings.text(vertical ? .continuousDescription : .gridDescription))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
            }
            SettingsGroup {
                SettingsActionRow(text: settings.text(.refreshApplications), symbol: "arrow.clockwise", tint: .blue,
                                  accessory: "arrow.triangle.2.circlepath") { perform(actions.refreshApplications) }
            }
            SettingsGroup {
                SettingsActionRow(text: settings.text(.resetLayout), symbol: "arrow.counterclockwise", tint: .red,
                                  accessory: "ellipsis", destructive: true) {
                    showsResetConfirmation = true
                }
                .confirmationDialog(settings.text(.resetLayoutTitle), isPresented: $showsResetConfirmation,
                                    titleVisibility: .visible) {
                    Button(settings.text(.resetLayout), role: .destructive) { perform(actions.resetLayout) }
                    Button(settings.text(.cancel), role: .cancel) {}
                } message: {
                    Text(settings.text(.resetLayoutMessage))
                }
            }
        }
        .disabled(isPerformingAction)
    }

    // MARK: - About

    @ViewBuilder private var aboutPane: some View {
        VStack(spacing: 8) {
            applicationIcon.frame(width: 112, height: 112)
                .shadow(color: .black.opacity(0.12), radius: 10, y: 6)
            Text(verbatim: "LaunchSpace")
                .font(.system(size: 26, weight: .bold, design: .rounded))
            Text(verbatim: settings.text(.applicationVersion) + " " + appVersion)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background {
            SettingsWallpaper(dark: scheme == .dark)
                .opacity(scheme == .dark ? 0.48 : 0.28)
                .clipShape(.rect(cornerRadius: 20))
        }

        section(.dataAndPrivacy) {
            HStack(spacing: 12) {
                SettingsSymbol(name: "internaldrive.fill", tint: .gray)
                Text(settings.text(.localStorage))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(16)

            if let url = settings.privacyPolicyURL {
                SettingsDivider()
                SettingsActionRow(text: settings.text(.privacyPolicy), symbol: "hand.raised.fill",
                                  tint: .blue, accessory: "arrow.up.right.square") {
                    openURL(url)
                }
                .accessibilityRemoveTraits(.isButton)
                .accessibilityAddTraits(.isLink)
                .accessibilityIdentifier("settings.privacyPolicy")
            }
        }
    }

    private var applicationIcon: some View {
        Image(nsImage: NSApp.applicationIconImage ?? NSImage())
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .accessibilityHidden(true)
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return [version, build.map { "(\($0))" }].compactMap { $0 }.joined(separator: " ")
    }

    @ViewBuilder private var actionStatus: some View {
        if isPerformingAction {
            ProgressView().controlSize(.small)
        } else if let completedAction {
            Label(settings.text(.operationComplete), systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.system(size: 12, weight: .medium))
                .task(id: completedAction) {
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                    if self.completedAction == completedAction { self.completedAction = nil }
                }
        }
    }

    private func perform(_ action: @escaping SettingsActions.Action) {
        guard !isPerformingAction else { return }
        completedAction = nil
        isPerformingAction = true
        let sourcePane = selectedPane
        Task { @MainActor in
            defer { isPerformingAction = false }
            do {
                if try await action(), selectedPane == sourcePane { completedAction = UUID() }
            } catch {
                actionError = error.localizedDescription
            }
        }
    }

    private enum Pane: String, CaseIterable, Identifiable {
        case general, shortcuts, layout, about

        var id: String { rawValue }

        var titleKey: AppSettings.TextKey {
            switch self {
            case .general: return .general
            case .shortcuts: return .shortcuts
            case .layout: return .layout
            case .about: return .about
            }
        }

        var symbol: String {
            switch self {
            case .general: return "gearshape.fill"
            case .shortcuts: return "keyboard.fill"
            case .layout: return "square.grid.3x3.fill"
            case .about: return "info.circle.fill"
            }
        }

        var tint: Color {
            switch self {
            case .general: return .blue
            case .shortcuts: return .purple
            case .layout: return .orange
            case .about: return .teal
            }
        }
    }
}
