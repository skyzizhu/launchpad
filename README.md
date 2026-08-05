# LaunchSpace: A Native macOS App Launcher

[简体中文](README.zh-CN.md) | **English** | [Privacy Policy](PRIVACY.md)

LaunchSpace is an independently engineered, 1:1 recreation of the classic native macOS Launchpad experience. Built with SwiftUI and AppKit, it reproduces the familiar full-screen spatial layout, horizontal paging, folder interactions, search, keyboard navigation, and drag-and-drop organization while retaining an original name, icon, settings experience, and implementation.

The 1:1 goal concerns the interaction rhythm and spatial experience users know from the classic macOS launcher: a wallpaper-backed blurred canvas, stable icon positions, page-by-page navigation, folder expansion, and direct app launching. LaunchSpace does not copy Apple private resources or read the private Launchpad database.

> LaunchSpace is an independent project. It is not affiliated with, endorsed by, or distributed by Apple Inc. Apple, macOS, and App Store are trademarks of Apple Inc.

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-111111?logo=apple)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white)
![SwiftUI + AppKit](https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-0A84FF)

![LaunchSpace app launcher preview](assets/app-store/preview-en-01-home.png)

## Why LaunchSpace?

LaunchSpace is designed for people who want a visual macOS application launcher without giving up native performance or precise keyboard control. It scans installed `.app` bundles, displays their real icons and localized names, and keeps your custom page and folder layout between launches.

### Highlights

- **1:1 classic Launchpad experience** across layout, paging, folders, search, drag interactions, and presentation rhythm.
- **Native macOS experience** using SwiftUI, AppKit, Core Animation, and `NSWorkspace`.
- **Comprehensive app discovery** across system, user, CoreServices, mounted-volume, and standard application locations.
- **Seven-column, five-row pages** with screen-aware icon and spacing adjustments.
- **Search and keyboard navigation** with Tab, arrow keys, Return, and Command-based paging.
- **Trackpad and Magic Mouse paging** with gesture-following horizontal movement.
- **Drag-and-drop organization** for reordering apps, creating folders, and moving apps in or out of folders.
- **Persistent layout** stored as debounced Codable JSON.
- **Multi-display support** that opens LaunchSpace on the display where it was invoked.
- **Accessibility support** including VoiceOver labels and Reduce Motion behavior.
- **Localized interface** for English, Simplified Chinese, Traditional Chinese, Japanese, Korean, French, German, and Arabic.

## Version 1.0.2

- Raises the LaunchSpace app deployment target to **macOS 26.0**.
- Expands application discovery so launchable apps in standard system, user, CoreServices, and mounted-volume locations are less likely to be omitted.
- Replaces Accessibility-based shortcut interception with the public Carbon `RegisterEventHotKey` API.
- No longer requests Accessibility or Input Monitoring permission for global keyboard shortcuts.
- Leaves Launch at Login disabled on a clean installation; it is enabled only after an explicit user choice.
- Restores focus to the previously active application after the LaunchSpace panel finishes closing.
- Keeps system-reserved shortcuts available unless the user explicitly selects a combination that macOS successfully registers for LaunchSpace.

## Requirements

- macOS 26 or later
- Xcode 26 or later
- Swift 5.9 or later

The LaunchSpace application target currently has a minimum deployment target of macOS 26.0. Some test and helper targets retain a lower deployment setting, but they do not lower the operating-system requirement of the shipping app.

## Build and Run

Clone the repository and open the Xcode project:

```bash
git clone https://github.com/skyzizhu/launchpad.git
cd launchpad
open launchpad.xcodeproj
```

Select the `launchpad` scheme and press `Command-R`, or build from Terminal:

```bash
xcodebuild \
  -project launchpad.xcodeproj \
  -scheme launchpad \
  -configuration Debug \
  build
```

LaunchSpace scans these locations asynchronously:

```text
/Applications
/System/Applications
/System/Applications/Utilities
~/Applications
```

## Keyboard and Gestures

| Input | Action |
|---|---|
| Configured global shortcut | Show or hide LaunchSpace |
| `Escape` | Close a dialog or folder, clear search, then hide LaunchSpace |
| Arrow keys | Move the current selection |
| `Return` | Open the selected app or folder |
| `Tab` / `Shift-Tab` | Move through search results |
| `Command-F` | Focus search |
| `Command-Left` / `Command-Right` | Move between pages |
| `Option` | Enter edit mode |
| Horizontal trackpad or Magic Mouse gesture | Follow and settle between pages |

Global shortcuts and gestures can be configured in **Settings → Shortcuts & Gestures**. Keyboard shortcuts use the public Carbon hot-key registration API and do not require Accessibility or Input Monitoring permission. macOS or another app may already own a selected shortcut; in that case, choose another combination.

## App Organization

- Drag an app over another app and hold briefly to create a folder.
- Drag an app onto an existing folder to add it.
- Drag a folder app outside the expanded panel and hold briefly to return it to the main grid.
- Move apps across pages by dragging toward a page edge.
- Rename a folder by clicking its title while the folder is open.
- Custom ordering is persisted and does not revert after a background catalog refresh.

## Data and Privacy

LaunchSpace works locally. It reads installed application bundle metadata and icons, then stores layout data at:

```text
~/Library/Application Support/LaunchSpace/layout.json
```

The project does not require an account or upload the application catalog. Deleting `layout.json` resets the arrangement on the next launch.

## Architecture

```text
AppKit application and panel lifecycle
              │
SwiftUI presentation and interaction layer
              │
OrbitPadViewModel (@MainActor, ObservableObject)
              │
Catalog, layout, launch, icon, hotkey, and gesture services
              │
Codable models and JSON repository
```

Key components:

- `AppDelegate` coordinates lifecycle, menu bar, Dock entry, global input, and panel presentation.
- `OrbitPadPanel` owns the borderless overlay window and show/hide transitions.
- `OrbitPadRootView` manages paging, search, folder mode, keyboard navigation, and drag sessions.
- `OrbitPadViewModel` is the source of truth for pages, folders, selection, and persistence.
- `AppCatalogService` scans applications away from the main thread.
- `LayoutRepository` debounces writes to the Codable JSON layout.
- `IconCache` lazily loads and prewarms app and folder icons.

## Testing

Run the macOS unit tests with:

```bash
xcodebuild \
  -project launchpad.xcodeproj \
  -scheme launchpad \
  -destination 'platform=macOS' \
  -only-testing:launchpadTests \
  test
```

Before a release, verify application scanning, launching, paging, search, drag reordering, folder creation, folder ejection, persistence, multiple displays, localized names, keyboard control, and Reduce Motion.

## Distribution Note

The main app target is configured with App Sandbox. Global keyboard shortcuts use public APIs and no longer request Accessibility permission. The source tree still contains an optional trackpad integration based on the undocumented `MultitouchSupport` framework; it must be disabled or removed from a Mac App Store submission unless Apple explicitly permits it. Always validate the current archive, entitlements, privacy behavior, metadata, and review requirements before distribution.

## Roadmap

- Optional iCloud layout synchronization
- Import and export of user-created LaunchSpace layouts
- Configurable grid density
- Smart grouping and suggested folders
- Additional keyboard customization

## Contributing

Issues and focused pull requests are welcome. Please describe the macOS version, display configuration, input device, reproduction steps, and expected behavior when reporting interaction bugs.

## Name and Assets

The LaunchSpace name, icon, and visual assets are original project assets. Installed application icons remain the property of their respective owners and are shown only as local launcher content.
