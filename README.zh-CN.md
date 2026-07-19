# LaunchSpace：原生 macOS 应用启动器

**简体中文** | [English](README.md) | [隐私政策](PRIVACY.zh-CN.md)

LaunchSpace 是一款使用 SwiftUI 与 AppKit 构建的原生 macOS 应用启动器和应用整理工具。它为 macOS 15 及以上系统提供宽松的应用网格、文件夹、搜索、拖拽整理、触控板手势、键盘操作和持久化布局。

> LaunchSpace 是独立项目，与 Apple Inc. 没有关联，也未获得其认可或发行。Apple、macOS 和 App Store 是 Apple Inc. 的商标。

![macOS 15+](https://img.shields.io/badge/macOS-15%2B-111111?logo=apple)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white)
![SwiftUI + AppKit](https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-0A84FF)

![LaunchSpace 应用启动器预览](assets/app-store/preview-zh-01-home.png)

## 为什么选择 LaunchSpace？

LaunchSpace 面向希望通过视觉网格快速寻找应用，同时又重视原生性能和键盘效率的 macOS 用户。它会扫描本机安装的 `.app`，显示真实图标和本地化名称，并在后续启动时严格恢复用户调整后的页面与文件夹布局。

### 主要特性

- **原生 macOS 体验**：使用 SwiftUI、AppKit、Core Animation 与 `NSWorkspace`。
- **快速发现应用**：扫描系统和用户的 Applications 目录。
- **固定七列五行**：根据屏幕尺寸自适应图标、项目与间距。
- **搜索与键盘导航**：支持 Tab、方向键、Return 和 Command 翻页。
- **触控板与妙控鼠标翻页**：页面跟随横向手势移动并在松手后吸附。
- **完整拖拽整理**：调换顺序、创建文件夹、拖入文件夹以及从文件夹拖出。
- **布局持久化**：使用带防抖写入的 Codable JSON。
- **多显示器支持**：在哪块屏幕触发，就在哪块屏幕显示。
- **无障碍支持**：提供 VoiceOver 描述并尊重“减弱动态效果”。
- **多语言界面**：支持英语、简体中文、繁体中文、日语、韩语、法语、德语和阿拉伯语。

## 系统要求

- macOS 15 Sequoia 或更高版本
- Xcode 16 或更高版本
- Swift 5.9 或更高版本

项目最低部署版本为 macOS 15，并持续验证包括 macOS 26 在内的新系统兼容性。

## 构建与运行

克隆仓库并打开 Xcode 工程：

```bash
git clone https://github.com/skyzizhu/launchpad.git
cd launchpad
open launchpad.xcodeproj
```

选择 `launchpad` Scheme 后按 `Command-R`，或者使用终端构建：

```bash
xcodebuild \
  -project launchpad.xcodeproj \
  -scheme launchpad \
  -configuration Debug \
  build
```

LaunchSpace 会异步扫描：

```text
/Applications
/System/Applications
/System/Applications/Utilities
~/Applications
```

## 键盘与手势

| 输入 | 操作 |
|---|---|
| 用户设置的全局快捷键 | 显示或隐藏 LaunchSpace |
| `Escape` | 依次关闭弹框、文件夹、清空搜索并隐藏 LaunchSpace |
| 方向键 | 移动当前选中项 |
| `Return` | 打开选中的应用或文件夹 |
| `Tab` / `Shift-Tab` | 在搜索结果之间切换 |
| `Command-F` | 聚焦搜索框 |
| `Command-Left` / `Command-Right` | 左右翻页 |
| `Option` | 进入编辑模式 |
| 触控板或妙控鼠标横向手势 | 跟手移动并吸附到目标页面 |

可在 **设置 → 快捷键与手势** 中配置全局快捷键和手势。部分全局输入能力需要“辅助功能”权限。

## 应用整理

- 将应用拖到另一个应用中央并短暂停留，可以创建文件夹。
- 将应用拖到已有文件夹，可以加入该文件夹。
- 将文件夹内应用拖出展开容器并短暂停留，可以放回主网格。
- 将应用拖到页面边缘，可以跨页移动。
- 文件夹打开后点击标题，可以修改名称。
- 用户自定义顺序会持久保存，不会在后台刷新应用目录后自行回滚。

## 数据与隐私

LaunchSpace 在本机工作。它读取已安装应用的 Bundle 信息和图标，并将布局保存在：

```text
~/Library/Application Support/LaunchSpace/layout.json
```

项目不要求账户，也不会上传应用目录。删除 `layout.json` 后，下次启动会重新初始化排列。

## 架构

```text
AppKit 应用与面板生命周期
          │
SwiftUI UI 与交互层
          │
OrbitPadViewModel（@MainActor）
          │
扫描、布局、启动、图标、快捷键和手势服务
          │
Codable 模型与 JSON Repository
```

核心模块：

- `AppDelegate`：生命周期、菜单栏、Dock 入口、全局输入和面板展示。
- `OrbitPadPanel`：无边框覆盖面板及显示、隐藏动画。
- `OrbitPadRootView`：分页、搜索、文件夹模式、键盘导航和拖拽会话。
- `OrbitPadViewModel`：页面、文件夹、选中状态和持久化的单一数据源。
- `AppCatalogService`：在主线程之外扫描应用。
- `LayoutRepository`：对 Codable JSON 布局做防抖写入。
- `IconCache`：按需加载并预热应用和文件夹图标。

## 测试

运行 macOS 单元测试：

```bash
xcodebuild \
  -project launchpad.xcodeproj \
  -scheme launchpad \
  -destination 'platform=macOS' \
  -only-testing:launchpadTests \
  test
```

发布前应验证应用扫描与启动、分页、搜索、拖拽调序、文件夹创建与拖出、布局持久化、多显示器、本地化名称、键盘操作以及“减弱动态效果”。

## 分发说明

当前开发版本包含不适用于 Mac App Store 审核的可选集成，例如非公开 Dock、触控板接口，并且需要读取 App Sandbox 容器之外的应用目录。Mac App Store 版本必须删除私有 API，并依据当期沙盒和 Entitlement 规则重新审查。通过 Developer ID 独立分发并完成公证的版本，可以在符合 Apple 分发规则的前提下保留更多能力。

## 后续方向

- 可选的 iCloud 布局同步
- 导入与导出用户布局
- 可配置网格密度
- 智能分组与文件夹建议
- 更多键盘自定义能力

## 参与贡献

欢迎提交 Issue 和范围清晰的 Pull Request。报告交互问题时，请附上 macOS 版本、显示器配置、输入设备、复现步骤与预期行为。

## 名称与素材

LaunchSpace 名称、图标和视觉素材为项目原创。已安装应用的图标属于各自权利人，仅作为本机启动器内容展示。
