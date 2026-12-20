import SwiftUI
import UniformTypeIdentifiers

struct AppearanceSettings: View {
    @ObservedObject var settings: AppSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var pickingImage = false
    @State private var failureMessage: String?

    private var model: LauncherAppearance { settings.launcherAppearance }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(text: settings.text(.materialStyle), symbol: "square.2.layers.3d.fill", tint: .cyan) {
                Picker(settings.text(.materialStyle), selection: preference(\.material)) {
                    ForEach(LauncherMaterial.allCases, id: \.self) { material in
                        Text(settings.text(material == .frosted ? .frostedGlass : .liquidGlass)).tag(material)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .accessibilityIdentifier("settings.material")
            }

            if model.material == .frosted {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(FrostedBackground.allCases, id: \.self) { choice in
                        SettingsPreviewChoice(title: title(choice), selected: model.background == choice) {
                            guard model.background != choice else { return }
                            model.background = choice
                            refresh()
                        } preview: { _ in
                            thumbnail(choice)
                        }
                        .accessibilityIdentifier("settings.background." + choice.rawValue)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 13)
                if model.background == .image {
                    SettingsDivider()
                    imageOptions
                } else if model.background == .color {
                    SettingsDivider()
                    colorOptions
                }
            }
        }
        .disabled(model.isImporting)
        .onAppear { refresh() }
        .onChange(of: scheme) { _, _ in
            if model.source == .builtIn { refresh() }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: model.material)
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: model.background)
        .fileImporter(isPresented: $pickingImage, allowedContentTypes: [.image]) { result in
            switch result {
            case .success(let url):
                Task {
                    do { try await model.importImage(url) }
                    catch { failureMessage = settings.text(.wallpaperImportFailed) }
                }
            case .failure(let error):
                if (error as? CocoaError)?.code != .userCancelled { failureMessage = settings.text(.wallpaperImportFailed) }
            }
        }
        .alert(failureMessage ?? "", isPresented: Binding(
            get: { failureMessage != nil }, set: { if !$0 { failureMessage = nil } }
        )) {
            Button(settings.text(.ok), role: .cancel) {}
        }
    }

    private func title(_ choice: FrostedBackground) -> String {
        switch choice {
        case .none: settings.text(.noBackdrop)
        case .image: settings.text(.pictureBackdrop)
        case .color: settings.text(.colorBackdrop)
        }
    }

    private func refresh() {
        model.refresh(on: NSApp.keyWindow?.screen ?? NSScreen.main, scheme: scheme)
    }

    private func preference<T: Equatable>(_ key: ReferenceWritableKeyPath<LauncherAppearance, T>) -> Binding<T> {
        Binding(get: { model[keyPath: key] }, set: { value in
            DispatchQueue.main.async {
                guard model[keyPath: key] != value else { return }
                model[keyPath: key] = value
                refresh()
            }
        })
    }

    private func thumbnail(_ choice: FrostedBackground) -> some View {
        let dark = scheme == .dark
        return ZStack {
            switch choice {
            case .none:
                LinearGradient(colors: [.indigo, .cyan, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay {
                        RadialGradient(colors: [.orange.opacity(0.68), .pink.opacity(0.33), .clear],
                                       center: UnitPoint(x: 0.74, y: 0.26), startRadius: 2, endRadius: 78)
                    }
                    .overlay((dark ? Color.black : .white).opacity(0.44))
                    .overlay {
                        Image(systemName: "rectangle.on.rectangle")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
                    }
            case .image:
                if model.picture != nil && model.background == .image {
                    FrostedArtwork(appearance: model)
                } else {
                    SettingsWallpaper(dark: true)
                        .overlay(alignment: .topTrailing) {
                            Circle().fill(.yellow.opacity(0.95)).frame(width: 14).padding(10)
                        }
                }
            case .color:
                FrostedColor(rgb: model.rgb)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 62)
        .overlay {
            if choice == .image && (model.isLoading || model.isImporting) {
                ProgressView().controlSize(.small)
            }
        }
        .clipShape(.rect(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(.primary.opacity(0.08)) }
    }

    @ViewBuilder private var wallpaperControls: some View {
        Picker(settings.text(.pictureSource), selection: preference(\.source)) {
            Text(settings.text(.builtInWallpaper)).tag(WallpaperSource.builtIn)
            Text(settings.text(.desktopWallpaper)).tag(WallpaperSource.desktop)
            if model.hasCustomImage {
                Text(settings.text(.customWallpaper)).tag(WallpaperSource.custom)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .accessibilityIdentifier("settings.wallpaperSource")
        Button(settings.text(.chooseWallpaper)) { pickingImage = true }
            .accessibilityIdentifier("settings.chooseImage")
    }

    @ViewBuilder private var imageOptions: some View {
        SettingsRow(text: settings.text(.pictureSource), symbol: "photo.fill", tint: .teal) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { wallpaperControls }.fixedSize()
                VStack(alignment: .trailing, spacing: 8) { wallpaperControls }
            }
        }
        if model.unavailable && !model.isImporting {
            HStack(spacing: 12) {
                Text(settings.text(model.authorizationURL == nil ? .wallpaperUnavailable : .wallpaperPermission))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let url = model.authorizationURL {
                    Button(settings.text(.allowWallpaper)) {
                        Task { await grantAccess(to: url) }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("settings.allowWallpaper")
                }
            }
            .padding(.leading, 52).padding(.trailing, 16).padding(.bottom, 14)
        }
    }

    private func grantAccess(to url: URL) async {
        guard let window = NSApp.keyWindow else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image, .movie]
        panel.directoryURL = url.deletingLastPathComponent()
        panel.nameFieldStringValue = url.lastPathComponent
        panel.message = settings.format(.wallpaperGrantPrompt, url.lastPathComponent)
        guard await panel.beginSheetModal(for: window) == .OK, let selected = panel.url else { return }
        do { try await model.authorizeWallpaper(selected) }
        catch { failureMessage = settings.format(.wallpaperGrantFailed, url.lastPathComponent) }
    }

    private var colorOptions: some View {
        SettingsRow(text: settings.text(.backdropColor), symbol: "paintpalette.fill", tint: .pink) {
            HStack(spacing: 3) {
                ForEach(LauncherAppearance.swatches, id: \.rgb) { swatch in
                    let rgb = swatch.rgb
                    Button { model.rgb = rgb } label: {
                        Circle().fill(LauncherAppearance.color(rgb))
                            .frame(width: 21, height: 21)
                            .overlay { Circle().strokeBorder(.black.opacity(0.09), lineWidth: 0.75) }
                            .overlay {
                                if model.rgb == rgb {
                                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.black.opacity(0.64))
                                }
                            }
                            .padding(3)
                            .overlay { Circle().strokeBorder(model.rgb == rgb ? Color.accentColor : .clear, lineWidth: 1.5) }
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .frame(minWidth: 27, maxWidth: 33)
                    .help(settings.text(swatch.name))
                    .accessibilityLabel(settings.text(swatch.name))
                    .accessibilityAddTraits(model.rgb == rgb ? .isSelected : [])
                }
                Divider().frame(height: 18).padding(.horizontal, 4)
                ColorPicker(settings.text(.backdropColor), selection: preference(\.color), supportsOpacity: false)
                    .labelsHidden()
                    .accessibilityIdentifier("settings.colorPicker")
            }
            .accessibilityElement(children: .contain)
            .layoutPriority(-1)
        }
    }
}
