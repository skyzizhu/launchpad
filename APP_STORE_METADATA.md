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

**Find every app in a gesture**

### Promotional Text

Launch, search, and organize every Mac app from one elegant grid. Build folders, arrange pages, use the keyboard, and keep your layout exactly where you left it.

### Description

LaunchSpace is a visual app launcher and organizer made specifically for Mac.

Open a spacious grid of your installed applications, find what you need with instant search, and launch it without digging through folders. LaunchSpace uses the real icons and localized names from applications on your Mac, then keeps your personal arrangement ready for the next time you open it.

ORGANIZE YOUR WAY

• Drag apps to the exact position you want
• Create folders by bringing two apps together
• Add apps to existing folders or drag them back to the main grid
• Move apps between pages
• Rename folders and preserve the complete layout

FAST WITH A MOUSE, TRACKPAD, OR KEYBOARD

• Search installed apps as you type
• Navigate apps and folders with the arrow keys
• Press Return to open the current selection
• Use Tab to move through search results
• Switch pages with Command-Left and Command-Right
• Configure a global shortcut and supported trackpad gestures

DESIGNED FOR macOS

• Native SwiftUI and AppKit interface
• Adaptive Liquid Glass panel with smooth folder transitions
• Multi-display support
• VoiceOver labels and Reduce Motion behavior
• Interface localization for English, Simplified Chinese, Traditional Chinese, Japanese, Korean, French, German, Spanish, and Arabic

PRIVATE BY DESIGN

LaunchSpace works locally. It reads installed application information and icons to build your launcher and stores your arrangement on your Mac. No account is required.

Requires macOS 26 or later.

LaunchSpace is an independent application and is not affiliated with Apple Inc.

### Keywords

`launcher,apps,organizer,folders,search,keyboard,productivity,shortcut,grid,macOS`

### Suggested Category

- Primary: **Productivity**
- Secondary: **Utilities**

### Screenshot Captions

1. **Every app, exactly where you expect it**
2. **Search instantly and launch from the keyboard**
3. **Organize apps into flexible folders**
4. **Navigate every page from the keyboard**

---

## 简体中文

### 标题 / App 名称

**LaunchSpace**

### 副标题

**一触即达，找到每个应用**

### 推广文本

在优雅的应用网格中启动、搜索和整理 Mac 上的所有应用。创建文件夹、调整页面、使用键盘操作，并让布局始终停留在你熟悉的位置。

### 描述

LaunchSpace 是一款专为 Mac 设计的可视化应用启动器和整理工具。

打开宽松清晰的应用网格，通过即时搜索找到需要的应用，不必再逐层翻找文件夹。LaunchSpace 会读取 Mac 上应用的真实图标和本地化名称，并在下次打开时恢复你的个人排列。

按照你的习惯整理

• 将应用拖到你想要的准确位置
• 将两个应用合并，快速创建文件夹
• 把应用加入已有文件夹，或重新拖回主网格
• 在不同页面之间移动应用
• 修改文件夹名称并持久保存完整布局

鼠标、触控板和键盘都高效

• 输入文字即可搜索已安装应用
• 使用方向键选择应用与文件夹
• 按 Return 打开当前选中项
• 使用 Tab 在搜索结果之间切换
• 使用 Command-左/右方向键快速翻页
• 配置全局快捷键和支持的触控板手势

为 macOS 原生打造

• 使用 SwiftUI 与 AppKit 构建的原生界面
• 自适应液态玻璃面板与流畅的文件夹转场
• 支持多显示器
• 支持 VoiceOver 与“减弱动态效果”
• 界面支持英语、简体中文、繁体中文、日语、韩语、法语、德语、西班牙语和阿拉伯语

本地工作，重视隐私

LaunchSpace 在本机读取已安装应用的信息和图标，并将你的排列保存在 Mac 上，无需注册账户。

需要 macOS 26 或更高版本。

LaunchSpace 是一款独立应用，与 Apple Inc. 没有关联。

### 关键词

`应用启动器,应用整理,文件夹,搜索,键盘,效率,快捷键,网格,启动,macOS`

### 建议分类

- 主要分类：**效率**
- 次要分类：**工具**

### 预览图文案

1. **所有应用，都在熟悉的位置**
2. **即时搜索，用键盘快速启动**
3. **用灵活的文件夹整理应用**
4. **用键盘选中应用并快速翻页**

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
- `assets/app-store/preview-en-01-home.png`
- `assets/app-store/preview-en-02-search.png`
- `assets/app-store/preview-en-03-folders.png`
- `assets/app-store/preview-en-04-keyboard.png`
- `assets/app-store/preview-zh-01-home.png`
- `assets/app-store/preview-zh-02-search.png`
- `assets/app-store/preview-zh-03-folders.png`
- `assets/app-store/preview-zh-04-keyboard.png`

The final screenshots should be exported at a currently accepted Mac App Store screenshot size, use real LaunchSpace UI captures, and avoid showing private user information or third-party content without permission.
