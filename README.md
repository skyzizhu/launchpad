# LaunchSpace for Mac

[简体中文](README.zh-CN.md) | **English** | [Privacy Policy](PRIVACY.md)

LaunchSpace is a native Launchpad alternative for macOS Tahoe 26 and later. Arrange icons in folders and pages, pinch to open the grid, or switch to continuous scrolling without losing your order.

[Official website and Mac download](https://microqtum.com/) · [Try the interactive launcher](https://microqtum.com/#demo) · [Trackpad gestures](https://microqtum.com/#gestures)

The panel defaults to frosted glass. You can select Liquid Glass in Settings → General. The panel centers in the usable area of the current display, leaving the menu bar and Dock accessible. Landscape displays have wider side margins. Portrait displays have larger top and bottom margins. It does not copy Apple private resources or read or modify private system launcher databases.

> LaunchSpace is an independent project. It is not affiliated with, endorsed by, or distributed by Apple Inc. Apple, macOS, and App Store are trademarks of Apple Inc.

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-111111?logo=apple)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white)
![SwiftUI + AppKit](https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-0A84FF)

![LaunchSpace app launcher preview](assets/app-store/preview-en-01-home.png)

## Why LaunchSpace?

LaunchSpace is designed for people who want a visual macOS application launcher without giving up native performance or precise keyboard control. It scans installed `.app` bundles, displays their real icons and localized names, and keeps your custom page and folder layout between launches.

### Highlights

- **Purpose-built spatial launcher** with paging, folders, search, drag interactions, and responsive presentation.
- **Native macOS experience** using SwiftUI, AppKit, Core Animation, and `NSWorkspace`.
- **Comprehensive app discovery** across system, user, CoreServices, mounted-volume, and standard application locations.
- **New and frequent apps** appear beside search. Frequency scores decay by half every 14 days. New badges clear on first successful launch or after seven days. The initial scan establishes a baseline.
- **App order** starts with system pages. Initial and reset layouts sort user apps by date added, oldest first, falling back to creation date. New apps append at the end of the layout or their matching folder, preserving existing pages and slots. The catalog refreshes on directory changes and when the launcher opens.
- **Icon size** in Settings → General adjusts icons on the grid and inside folders. Small, Medium (default), and Large keep the same panel size, 35 slots per page, and page order.
- **Horizontal pages** (the default) have 35 slots in seven columns on wide panels and five on tall panels. Switching displays preserves page boundaries and icon order.
- **Search and keyboard navigation** support English and Chinese names, simplified and traditional characters, pinyin and initials. Try `Notes`, `beiwanglu` or `bwl` for Notes. Navigate with Tab, arrow keys and Return.
- Choose **Settings → Layout → Scroll direction** to switch between horizontal pages and vertical scrolling in both the launcher and folders. Vertical scrolling hides page indicators and keeps apps in order.
- **Drag-and-drop organization** for reordering apps, creating folders, and moving apps in or out of folders.
- **Persistent layout** saved as local JSON after each committed change. LaunchSpace waits for pending writes before quitting.
- **Multi-display support** that opens LaunchSpace on the display where it was invoked.
- **Accessibility support** including VoiceOver labels and Reduce Motion behavior.
- **Localized interface** for English, Simplified Chinese, Traditional Chinese, Japanese, Korean, French, German, Spanish, and Arabic.

## Version 1.0.2

- Raises the LaunchSpace app deployment target to **macOS 26.0**.
- Expands application discovery so launchable apps in standard system, user, CoreServices, and mounted-volume locations are less likely to be omitted.
- Replaces Accessibility-based shortcut interception with the public Carbon `RegisterEventHotKey` API.
- No longer requests Accessibility or Input Monitoring permission for global keyboard shortcuts.
- Asks once on first launch whether to open LaunchSpace at login. Only choosing Enable registers the login item. Change this later in Settings → General.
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
| `Escape` | Hide the launcher from the home grid or search results. Cancel composition, dragging, editing, a dialog or a folder first if active |
| Arrow keys | Move the current selection |
| `Return` | Open the selection or the first search result if none is selected |
| `Tab` / `Shift-Tab` | Move through search results |
| `Command-F` | Focus search |
| `Command-W` | Hide the launcher or close the active settings window |
| `Command-Left` / `Command-Right` | Move between horizontal pages |
| `Command-Up` / `Command-Down` | Scroll to the top or bottom in vertical mode |
| `Option` | Enter edit mode |
| Trackpad or Magic Mouse | Swipe horizontally between pages or scroll up and down in vertical mode |
| Mouse wheel | Turn pages or scroll continuously in vertical mode |
| Drag from empty grid space | Drag horizontally between pages or vertically to scroll |

In **Settings → Shortcuts & Gestures**, click the shortcut field and press the desired combination. Escape cancels recording and Delete clears the shortcut. Use the arrow keycaps to preview navigation. Keyboard shortcuts use the public Carbon hot-key registration API and do not require Accessibility or Input Monitoring permission. macOS or another app may already own a selected shortcut; in that case, choose another combination.

### Gestures and Dock settings in the DMG edition

- Choose a three-, four- or five-finger pinch under Shortcuts & Gestures. The default is thumb plus three fingers. Pinch to open, spread to close, or reverse before lifting to cancel. The previous app keeps keyboard focus during the opening preview.
- Hot Corner is off by default. Select a corner and pause there for about 0.18 seconds on any display. Choose a corner unused by macOS.
- Run in Background is on by default. On its first background launch from /Applications or ~/Applications, LaunchSpace tries to add a shortcut at the end of the Dock’s app section. Removing it prevents automatic re-adding. Use Settings → General → Run in Background to add it again or switch a pinned copy to this installation. If the Dock hasn't refreshed yet, check after your next login.
- You can enable Dock badges in General settings. Badges are off by default and only mirror labels available in the Dock. Follow the Accessibility prompt to allow this feature. Other features work without it.
- Keep DockBadgeReader.xpc embedded in the app. Sign it with the same team before signing the main app for distribution. This component runs outside the main app’s sandbox. The service and host check each other’s signing team and identifier.

## App Organization

- Horizontal paging is the initial default. Each launch starts on page one. Reopening the panel during the same session keeps the current page.
- Drag icons to reorder them. Hold an app over the center of another app, then release when the folder preview appears.
- Drop an app onto a folder to add it, or hold until the folder opens and choose an insertion point.
- Reorder apps inside a folder or drag an app outside its bounds. Release there or pause and continue dragging on the home grid.
- In horizontal mode, hold near either side to turn pages. The right edge of the last home page can create a new page. In vertical mode, hold near the top or bottom to scroll.
- Drag an app out of LaunchSpace and drop it in the apps section of the Dock to pin it. The launcher layout stays unchanged. Press Escape to cancel. Empty temporary pages are discarded.
- Press and hold a removable app, click the red button and confirm to move it to the Trash. If the standard move fails, LaunchSpace may ask to control Finder to move the confirmed app to the Trash. If you previously denied access, go to System Settings → Privacy & Security → Automation, expand LaunchSpace and turn on Finder. If LaunchSpace is missing, choose Show in Finder, verify the selected app and press ⌘⌫.
- Rename a folder by clicking the pencil beside its title.
- Initial layouts group apps from the same directory and include CoreServices tools in Utilities.
- Refreshes only group new apps. Existing loose apps keep their slots and folders keep their names and child order.
- The **Remove from LaunchSpace** context menu item hides the app without deleting it from your Mac. Resetting the layout also shows hidden apps again.
- After an app is hidden or removed, the following icons on its page or in its folder close the gap in order. An unavailable drive or directory retains its slots.

Hover over either preview in **Settings → Layout → Scroll direction** to see it move. Click the preview to apply it to the launcher and folders. With Reduce Motion enabled, both previews stay still.

LaunchSpace automatically saves your app order, folders and hidden items on this Mac.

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
- `OrbitPadRootView` composes the interface and owns interaction state. Its `+Grid`, `+Paging`, `+Dragging`, `+Folders`, and `+Actions` extensions handle grid and search, paging, dragging, folders, and app actions respectively.
- `PagerInteractionState` handles paging and reversals. `FolderPresentation` tracks folder transitions and rejects stale animation callbacks. Both can be tested without a window.
- `LauncherKeyboard` routes panel key events. `OrbitPadViewModel+Selection` handles selection movement.
- `OrbitPadViewModel` owns pages, folders, and selection and commits layout changes.
- `AppCatalogService` scans applications off the main thread. `CatalogLayout` handles initial ordering and capacity repair. `CatalogGrouping` preserves manual positions during refreshes.
- `AppSettings` accepts a separate `UserDefaults` store for isolated tests. `AppSettings+Localization` handles language selection and formatting. `AppTranslations` contains the translations.
- `LayoutRepository` writes committed JSON layouts atomically in order.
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

Global pinch gestures use an IOKit sandbox exception limited to `AppleMultitouchDeviceUserClient`. Rebuild and relaunch after changing signing entitlements. Disabling gestures stops device monitoring.

The main app target is configured with App Sandbox. Global keyboard shortcuts use public APIs and no longer request Accessibility permission. The source tree still contains an optional trackpad integration based on the undocumented `MultitouchSupport` framework; it must be disabled or removed from a Mac App Store submission unless Apple explicitly permits it. Always validate the current archive, entitlements, privacy behavior, metadata, and review requirements before distribution.

## Roadmap

- Optional iCloud layout synchronization
- Configurable grid density
- Smart grouping and suggested folders
- Additional keyboard customization

## Contributing

Issues and focused pull requests are welcome. Please describe the macOS version, display configuration, input device, reproduction steps, and expected behavior when reporting interaction bugs.

## Name and Assets

The LaunchSpace name, icon, and visual assets are original project assets. Installed application icons remain the property of their respective owners and are shown only as local launcher content.
