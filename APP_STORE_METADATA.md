# LaunchSpace App Store Metadata

This document contains proposed Mac App Store metadata for English and Simplified Chinese localization. Verify name availability, trademark clearance, URLs, pricing, privacy answers, and current App Store Connect limits before submission.

## Final Product Name

- **Brand:** LaunchSpace
- **English App Store name:** LaunchSpace
- **Simplified Chinese App Store name:** LaunchSpace

Name availability and trademark clearance for “LaunchSpace” must be verified before submission.

---

## English

### Title / App Name

**LaunchSpace**

### Subtitle

**Find, Launch & Organize Apps**

### Promotional Text

Give every Mac app a familiar spot. Pin your favorites, group apps into folders, or start typing and press Return to open the one you need.

### Description

LaunchSpace is a visual app launcher for Mac that remembers how you arrange your apps. Keep everyday tools within reach, group related apps into folders, and find them in the same familiar places next time.

Open apps from the keyboard
Bring up LaunchSpace with a shortcut you choose and start typing. Use the arrow keys to select a result, then press Return to open it. Search also supports Simplified and Traditional Chinese, full Pinyin, and Pinyin initials.

Organize by drag and drop
Drag an app to a new spot or drop it onto another app to create a folder. Rename folders, move apps between pages, or drag an app back out to the grid. A badge helps you spot newly installed apps.

Keep favorites close
Pin apps beside the search field without moving their original icons. Scroll sideways to see more pins. You can also show frequently used apps or turn off suggestions for a simpler view.

Browse by page or scroll
Swipe between pages if you remember apps by location, or scroll vertically through one continuous list. Your choice applies to both the main grid and folders. Switching views keeps your apps in order.

Make it feel at home on your Mac
Choose Liquid Glass or Frosted Glass in light or dark mode. With Frosted Glass, use a built-in wallpaper, your desktop background, a personal image, or a solid color. Pick from three icon sizes without resizing the launcher.

No account required. Your layout and app usage history stay on your Mac.

### Keywords

`launcher,organizer,folders,shortcuts,keyboard,search,grid,trackpad,pinned,icons,desktop,hotkey`

### Suggested Category

- Primary: **Productivity**
- Secondary: **Utilities**

### Screenshot Captions

1. **Find any app in seconds**
2. **Drag. Drop. Organize.**
3. **Swipe across. Scroll down.**
4. **Light, dark or automatic**
5. **One shortcut away**

---

## 简体中文

### 标题 / App 名称

**LaunchSpace**

### 副标题

**快速启动，轻松整理你的应用**

### 推广文本

记得图标的位置，就直接点开。只记得名字，输入拼音首字母也能找到。用 LaunchSpace 把常用应用置顶，随时切换横向翻页和纵向滚动，熟悉的排列保持不变。

### 描述

LaunchSpace 是一款为 Mac 设计的应用启动台。把每天用的应用放在顺手的位置，把偶尔才用的工具收进文件夹。下次打开，仍能在熟悉的地方找到它们。

输入几个字母，打开想用的应用
用自定义快捷键唤出启动台，直接输入就能搜索，无需先点搜索框。支持中英文名称、简繁体中文、拼音全拼和首字母。想打开「备忘录」？试试输入 bwl，用方向键选中，按回车打开。

按自己的习惯整理
拖动图标调整顺序，或将一个应用拖到另一个上创建文件夹。你可以给文件夹改名，也可以随时把应用拖出来。新安装的应用会带有标记，方便你第一次找到它。

把常用应用放在手边
将喜欢的应用置顶到搜索框旁，原来的图标仍留在原处。置顶应用多了，左右滑动即可浏览。你也可以让 LaunchSpace 显示经常使用的应用，或在设置中关闭这项推荐。

选择喜欢的浏览方式
喜欢按位置记住应用，就左右翻页。想一口气浏览整个列表，就上下连续滚动。主界面和文件夹使用同一种浏览方式，切换时保留原有排列。

让启动台融入桌面
选择液态玻璃或毛玻璃，搭配浅色或深色外观。毛玻璃模式下，还能选用内置壁纸、桌面背景、自己的图片或纯色。三档图标大小可调，启动台窗口大小保持不变。

无需注册账号。应用布局和使用记录保存在你的 Mac 上。

### 关键词

`启动台,应用启动器,软件管理,拼音搜索,快捷键,文件夹,图标整理,触控板`

### 建议分类

- 主要分类：**效率**
- 次要分类：**工具**

### 预览图文案

1. **想用的应用，一搜即达**
2. **拖到一起，自成一组**
3. **左右翻页，上下滑动**
4. **明暗随心，质感随选**
5. **快捷键唤出，轻扫翻页**

---

## Required URLs and Review Information

Replace these placeholders before submission:

- Support URL: `TODO`
- Marketing URL: `TODO`
- Privacy Policy URL (English): https://github.com/skyzizhu/launchpad/blob/main/PRIVACY.md
- Privacy Policy URL (Simplified Chinese): https://github.com/skyzizhu/launchpad/blob/main/PRIVACY.zh-CN.md
- Copyright: `TODO`
- App Review contact: `TODO`
- Shortcut review note: LaunchSpace uses the macOS hotkey registration API and does not request Accessibility access for global shortcuts.

## Mac App Store Readiness Blockers

The current development target is not ready for Mac App Store review without a separate compliance pass:

1. Remove all private API and dynamic private-symbol usage, including Dock integration and private trackpad hooks.
2. Reassess App Sandbox requirements and application-directory access using current Apple entitlements and review guidance.
3. Verify that global event taps and Accessibility behavior are acceptable for the submitted feature set.
4. Produce an App Store build configuration that excludes non-compliant integrations while preserving public-API fallbacks.
5. Link the policy inside the app, verify it against the shipping build, and complete the support page, App Privacy answers, age rating, export compliance, and review notes.

Do not submit the current development binary until these items are resolved.

## Asset Deliverables

- `assets/app-store/LaunchSpace-AppIcon-1024.png`
- [LaunchSpace 1.0 overview](assets/app-store/LaunchSpace-1.0/Overview.jpg)
- [English screenshots](assets/app-store/LaunchSpace-1.0/en-US/)
- [Simplified Chinese screenshots](assets/app-store/LaunchSpace-1.0/zh-Hans/)

The final screenshots should be exported at a currently accepted Mac App Store screenshot size, use real LaunchSpace UI captures, and avoid showing private user information or third-party content without permission.
