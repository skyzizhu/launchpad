import SwiftUI

struct SearchEmptyState: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 32, weight: .medium))
                .accessibilityHidden(true)
                .padding(.bottom, 4)
            Text(settings.text(.noSearchResults))
                .font(.title3.weight(.semibold))
            Text(settings.text(.searchSuggestion))
                .font(.body)
        }
        .multilineTextAlignment(.center)
        .modifier(LauncherGlassCaption())
        .padding(.horizontal, 32)
        .accessibilityElement(children: .combine)
    }
}

struct SearchBarView: View {
    @Binding var text: String
    @FocusState.Binding var isFocused: Bool
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.presentedFolderID) private var presentedFolderID
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.lightLauncherHeader) private var lightHeader
    private var hintColor: Color {
        lightHeader ? .white : .primary.opacity(contrast == .increased ? 1 : 0.78)
    }

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(hintColor)
                .accessibilityHidden(true)

            TextField(settings.text(.search), text: $text, prompt: Text(settings.text(.search)).foregroundColor(hintColor))
                .textFieldStyle(.plain)
                .focused($isFocused)
                // The home grid stays mounted during a folder transition.
                // Hit testing alone doesn't remove this field from AppKit's key loop.
                .disabled(presentedFolderID != nil)
                .autocorrectionDisabled()
                .accessibilityIdentifier("launcher.search")
                .accessibilityHint(settings.text(.searchHint))

            if !text.isEmpty {
                Button {
                    text = ""
                    isFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(hintColor)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(settings.text(.clearSearch))
            }
        }
        .font(.system(size: 16))
        .modifier(HeaderLabelContrast())
        .padding(.leading, 15)
        .padding(.trailing, 8)
        .frame(maxWidth: 390)
        .frame(height: LauncherLayout.searchHeight)
        .background { LauncherFieldBackground(focused: isFocused) }
        .contentShape(Capsule())
        .onTapGesture { isFocused = true }
    }
}
