//
//  SearchBarView.swift
//  OrbitPad
//
//  The centered pill-shaped search field. The editable field is SwiftUI-native
//  so search text stays directly bound to OrbitPadViewModel.searchQuery.
//

import SwiftUI

struct SearchBarView: View {
    @Binding var text: String
    @Binding var isFocused: Bool
    let onTextChanged: (String) -> Void
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white.opacity(isFocused || !text.isEmpty ? 0.92 : 0.68))

            SearchTextField(
                text: $text,
                isFocused: $isFocused,
                placeholder: settings.text(.search),
                onTextChanged: onTextChanged
            )
            .frame(height: 22)

            if !text.isEmpty {
                Button {
                    text = ""
                    onTextChanged("")
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.48))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .frame(width: 390, height: 38)
        .background(
            ZStack {
                Capsule().fill(.white.opacity(text.isEmpty ? 0.10 : 0.16))
                Capsule()
                    .strokeBorder(.white.opacity(isFocused || !text.isEmpty ? 0.58 : 0.34), lineWidth: 1)
                Capsule()
                    .strokeBorder(.black.opacity(0.16), lineWidth: 0.7)
                    .blur(radius: 0.6)
            }
        )
        .shadow(color: .black.opacity(0.28), radius: 10, y: 5)
        .accessibilityLabel(settings.text(.search))
        .accessibilityHint(settings.text(.searchHint))
    }
}

private struct SearchTextField: View {
    @Binding var text: String
    @Binding var isFocused: Bool
    let placeholder: String
    let onTextChanged: (String) -> Void
    @FocusState private var fieldFocused: Bool

    private var searchBinding: Binding<String> {
        Binding(
            get: { text },
            set: { newValue in
                if text != newValue {
                    text = newValue
                }
                onTextChanged(newValue)
            }
        )
    }

    var body: some View {
        ZStack(alignment: .leading) {
            if text.isEmpty && !fieldFocused {
                Text(placeholder)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color(red: 0.70, green: 0.70, blue: 0.70))
                    .allowsHitTesting(false)
            }

            TextField("", text: searchBinding)
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .tint(.white)
                .focused($fieldFocused)
                .disableAutocorrection(true)
                .accessibilityLabel(placeholder)
        }
        .onChange(of: fieldFocused) { _, focused in
            if isFocused != focused {
                isFocused = focused
            }
        }
        .onChange(of: isFocused) { _, focused in
            guard fieldFocused != focused else { return }
            fieldFocused = focused
        }
        .onAppear {
            fieldFocused = isFocused
        }
    }
}
