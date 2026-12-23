# LaunchSpace Privacy Policy

[简体中文](PRIVACY.zh-CN.md) · **English**

Effective December 20, 2026

This policy explains how [skyzizhu](https://github.com/skyzizhu), the developer of LaunchSpace, handles information through this macOS app launcher.

**LaunchSpace processes your app catalog, searches, layout, usage summaries and input events on your Mac.** No account is required. The app does not send this information to the developer or third parties, sell or rent it, or use it for advertising, cross-app tracking or device fingerprinting. It includes no third-party advertising, analytics or crash-reporting SDKs.

## App discovery, search and recommendations

- **Finding apps.** LaunchSpace scans accessible application folders on your Mac and mounted volumes and monitors those folders for changes. It reads names, aliases, bundle identifiers, paths, icons and available dates added, created or modified to display, search and arrange apps. It uses the modification date to refresh cached icons. It keeps icons in memory, matches queries locally and does not save a search history.
- **Restoring your layout.** LaunchSpace saves app entries, page order, icon positions, folders and their names, hidden items and pins to restore your arrangement.
- **Showing new and frequent apps.** While running, even with the panel hidden, LaunchSpace receives app launch notifications from macOS. This means recognized apps opened from Finder, the Dock or other sources may count toward recommendations. LaunchSpace also counts successful opens from the launcher. It stores a usage score, the time and weight of the last counted launch, and the discovery time locally by app identifier. The weight depends on how the app was opened and helps avoid counting a launch twice. It does not keep a list of every launch or read documents or conversations inside other apps.
- LaunchSpace also receives app activation notifications to clear the new-app marker. Switching to a running app does not increase its score. If an app opens before the scan finds it, LaunchSpace can match its identifier in memory for up to one minute to avoid marking it as new.
- Choosing **Hide from Frequent** saves the app identifier locally. The app stays out of recommendations while its usage score continues to update. Choose **Allow in Frequent** to undo this preference.

## Shortcuts, gestures and login

- LaunchSpace registers a global keyboard shortcut with macOS and saves your chosen key combination. It does not log what you type in other apps. While the panel is visible, it detects outside clicks, scrolling and similar events to dismiss the panel. It uses information about the active app to manage focus.
- The current version selects a thumb-and-three-finger pinch by default. When global gestures are active, LaunchSpace uses an undocumented macOS multitouch interface to process contact counts, positions and movement in memory, including when other apps are in front. It uses these signals to recognize pinch and spread gestures. It checks for connected trackpads and conflicting system gestures and does not save raw touch records. To stop gesture monitoring, choose **Settings → Shortcuts & Gestures → Trackpad Gesture → Off**.
- LaunchSpace registers as a login item only with your approval. You can turn this off in the app or in macOS System Settings.

## Dock shortcuts, badges and Hot Corner in the DMG edition

- **Dock shortcut.** Run in Background is on by default. On the first background launch from an Applications folder, LaunchSpace tries to add its own shortcut. The bundled DockBadgeReader checks pinned items locally and returns only the shortcut status to LaunchSpace. It replaces a pinned copy of LaunchSpace only when you choose to do so. A local preference records the automatic attempt so removing the shortcut keeps it off the Dock. This feature requires no Accessibility permission.

- **Hot Corner** is off by default. When enabled, LaunchSpace checks whether the pointer pauses in the chosen corner as it moves. It does not store pointer paths or change macOS hot corners.
- **Dock badges** are off by default. If you enable them and grant Accessibility access, the bundled DockBadgeReader component checks application paths and badge labels on the Dock while the launcher is visible. This lets LaunchSpace match icons and display a number or mark. It does not read notification bodies. The main app remains sandboxed. The badge reader runs outside the sandbox. Badges are processed in memory and cleared when the launcher closes or you disable the feature. You can turn off syncing in Settings → General and revoke permission in macOS System Settings → Privacy & Security → Accessibility. Other features work without this permission.

## Wallpapers and file operations

Built-in backgrounds use images included with the app. If you select your desktop wallpaper, LaunchSpace reads the wallpaper file provided by macOS and processes the image in memory. It does not capture your screen. If you grant access through the system file picker, LaunchSpace stores the wallpaper path and a read-only bookmark locally for future access. Selecting a custom image saves a resized local copy. Choosing another custom image replaces that copy. Switching to another background mode does not automatically delete the saved copy or bookmarks.

LaunchSpace asks macOS to open the app you select. When you drag an app out of the launcher, macOS makes its file URL available to the drop destination, such as the Dock. Hiding an icon leaves the application file in place.

Only after you confirm Move to Trash does LaunchSpace send the selected app’s path, bundle identifier and file identity to the bundled DockBadgeReader component on your Mac. It runs outside the main app’s sandbox with your user permissions, checks the app’s location and identity, and requests a move to the macOS Trash. LaunchSpace never falls back to permanent deletion.

If the standard operation fails for a local app, LaunchSpace may ask for permission to control Finder. It sends Finder a request to move only the confirmed application to the Trash after checking its identity again. It does not read your Finder selection. macOS manages this permission. You can revoke it in System Settings → Privacy & Security → Automation.

## Retention and deletion

LaunchSpace stores the layout and custom image in its sandbox’s Application Support directory as `LaunchSpace/layout.json` and `LaunchSpace/Background.png`. Local preferences store settings, usage scores, most recent launch times, discovery times and wallpaper bookmarks. macOS may retain local diagnostic logs, such as information about failed launches or file operations.

- Opening a new app clears its new-app marker. Unopened markers expire after seven days when recommendations refresh. Usage scores decay over time. Refreshes remove very low scores and entries no longer retained in the layout.
- **Settings → Layout → Restore Default Layout** rebuilds the arrangement. It does not clear all preferences or usage summaries.
- LaunchSpace can continue running when its panel is hidden. Quit the app to stop receiving app launch notifications and gesture events. The current version has no separate switch for frequent-app statistics.
- To clear all local app data, quit LaunchSpace and remove its app container and associated preferences. The sandbox container is normally at `~/Library/Containers/com.iashes.launchpad/`. Finder may display it as LaunchSpace. Verify the directory first. Removing it erases the layout, settings, usage summaries, wallpaper bookmarks and custom image copy. Deleting the app alone may leave these files in place.

## External services and contact

The developer has no server-side user database to search or erase. Apple system services and the apps you open have their own privacy policies. When you visit this policy or submit a GitHub issue, GitHub handles your visit and the information you choose to submit under its [privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).

For privacy questions, deletion requests or help clearing local data, contact the developer through [LaunchSpace GitHub Issues](https://github.com/skyzizhu/launchpad/issues). **Issues are public. Please omit personal details, app lists, complete file paths, wallpapers and unredacted logs.**

If these practices change, the developer will publish an updated policy here with a new effective date.
