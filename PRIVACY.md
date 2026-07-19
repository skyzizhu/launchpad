# LaunchSpace Privacy Policy

[简体中文](PRIVACY.zh-CN.md) | **English**

**Effective date: July 19, 2026**

LaunchSpace is a macOS application launcher developed as an independent project. This Privacy Policy explains how LaunchSpace handles information when you use the app.

## Summary

LaunchSpace is designed to work locally on your Mac. It does not require an account, include advertising or analytics SDKs, or transmit your personal information, application catalog, layout, searches, keyboard input, or trackpad input to the developer or third parties.

## Information Processed on Your Mac

To provide its features, LaunchSpace processes the following information locally:

- **Installed application information:** application names, bundle identifiers, bundle locations, localized metadata, and application icons from system and user Applications folders.
- **Launcher layout:** page order, item positions, folders, hidden applications, aliases, and the last selected page.
- **Preferences:** theme, language, global shortcut, trackpad gesture, launch-at-login preference, and menu bar icon preference.
- **Desktop wallpaper:** when macOS permits access, LaunchSpace reads the current desktop wallpaper file to create the blurred launcher background. If access is unavailable, the app uses a bundled fallback image.
- **Keyboard and trackpad events:** when the related features are enabled, LaunchSpace examines only the input needed to recognize the configured global shortcut or launcher gesture. This input is processed in memory and is not recorded or transmitted.

This local processing is necessary to display installed apps, launch them, preserve your organization, and respond to the controls you configure.

## Local Storage

LaunchSpace stores its layout as a Codable JSON file at:

```text
~/Library/Application Support/LaunchSpace/layout.json
```

App preferences are stored locally using macOS `UserDefaults`. Cached application icons and background images may also be held locally to improve performance. LaunchSpace does not synchronize this data to a developer-operated server.

## Permissions and System Features

Depending on the features you enable, LaunchSpace may use or request access to:

- **Accessibility:** to recognize and intercept the global shortcut you select while other apps are active.
- **Input Monitoring:** macOS may require this for global keyboard input handling.
- **Login Items:** to launch LaunchSpace when you sign in, if enabled.
- **Installed application folders:** to discover local `.app` bundles and their metadata.
- **Desktop wallpaper:** to render the blurred background when the sandbox and macOS permissions allow it.
- **Trackpad input:** to recognize an optional global pinch gesture. This feature uses a macOS interface that is not publicly documented and may need adjustment after system updates.

You can change permissions at any time in System Settings and disable optional features in LaunchSpace Settings.

## App Launching and File Operations

When you open an application, LaunchSpace asks macOS to launch the selected local app. When you explicitly confirm moving an application to the Trash, the operation is performed locally by macOS. LaunchSpace does not silently uninstall applications or send information about these actions to the developer.

## Data Collection, Sharing, and Tracking

LaunchSpace does not operate a user-data server and does not sell, rent, share, or use your information for advertising or tracking. The app does not contain third-party advertising, analytics, crash-reporting, or tracking SDKs.

Apple and macOS may independently process information when you use system services such as the Mac App Store, Login Items, Accessibility, or application launching. That processing is governed by Apple's own terms and privacy policy.

## Data Retention and Deletion

Local data remains on your Mac until you reset it, remove it, or macOS removes it. To reset the launcher layout, delete `layout.json` from the path above. To remove all LaunchSpace data, uninstall the app and delete its LaunchSpace Application Support folder and preferences. Permission grants can be revoked in System Settings.

## Children's Privacy

LaunchSpace does not knowingly collect personal information from children or any other users because it does not transmit personal information to the developer.

## Security

LaunchSpace minimizes data exposure by processing launcher data locally. No method of software storage is completely risk-free, so you should continue to use macOS security features and keep your system up to date.

## Changes to This Policy

This policy may be updated when LaunchSpace features or legal requirements change. Updates will be published in this repository with a revised effective date.

## Contact

For privacy questions or requests, open an issue in the [LaunchSpace GitHub repository](https://github.com/skyzizhu/launchpad/issues).
