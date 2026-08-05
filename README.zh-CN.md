# LaunchSpace：原生 macOS 应用启动器

**简体中文** | [English](README.md) | [隐私政策](PRIVACY.zh-CN.md)

LaunchSpace 是一款独立开发、以 1:1 复刻经典 macOS 原生启动台体验为目标的应用启动器。它使用 SwiftUI 与 AppKit 构建，在保持原创名称、图标、设置体验和代码实现的同时，完整还原用户熟悉的全屏空间布局、横向分页、文件夹交互、搜索、键盘导航和拖拽整理。

这里的 1:1 复刻，指经典 macOS 启动台的交互节奏与空间体验：以桌面壁纸为背景的毛玻璃画布、稳定的图标位置、逐页切换、文件夹展开和直接启动应用。LaunchSpace 不复制 Apple 私有资源，也不读取系统启动台的私有数据库。

> LaunchSpace 是独立项目，与 Apple Inc. 没有关联，也未获得其认可或发行。Apple、macOS 和 App Store 是 Apple Inc. 的商标。

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-111111?logo=apple)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white)
![SwiftUI + AppKit](https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-0A84FF)

![LaunchSpace 应用启动器预览](assets/app-store/preview-zh-01-home.png)

## 为什么选择 LaunchSpace？

LaunchSpace 面向希望通过视觉网格快速寻找应用，同时又重视原生性能和键盘效率的 macOS 用户。它会扫描本机安装的 `.app`，显示真实图标和本地化名称，并在后续启动时严格恢复用户调整后的页面与文件夹布局。

### 主要特性

- **1:1 经典启动台体验**：覆盖布局、分页、文件夹、搜索、拖拽操作与整体呈现节奏。
- **原生 macOS 体验**：使用 SwiftUI、AppKit、Core Animation 与 `NSWorkspace`。
- **完整发现应用**：扫描系统、用户、CoreServices、已挂载磁盘和标准 Applications 目录。
- **固定七列五行**：根据屏幕尺寸自适应图标、项目与间距。
- **搜索与键盘导航**：支持 Tab、方向键、Return 和 Command 翻页。
- **触控板与妙控鼠标翻页**：页面跟随横向手势移动并在松手后吸附。
- **完整拖拽整理**：调换顺序、创建文件夹、拖入文件夹以及从文件夹拖出。
- **布局持久化**：使用带防抖写入的 Codable JSON。
- **多显示器支持**：在哪块屏幕触发，就在哪块屏幕显示。
- **无障碍支持**：提供 VoiceOver 描述并尊重“减弱动态效果”。
- **多语言界面**：支持英语、简体中文、繁体中文、日语、韩语、法语、德语和阿拉伯语。

## 1.0.2 更新

- 将 LaunchSpace 主应用的最低部署版本提升至 **macOS 26.0**。
- 扩展应用扫描范围，覆盖标准系统目录、用户目录、CoreServices 和已挂载磁盘中的 Applications 目录，减少可启动应用遗漏。
- 将全局快捷键从辅助功能事件拦截改为公开的 Carbon `RegisterEventHotKey` API。
- 全局键盘快捷键不再申请“辅助功能”或“输入监控”权限。
- 全新安装时默认关闭“开机启动”，仅在用户明确打开设置后启用。
- LaunchSpace 面板完成隐藏后，将焦点恢复给此前正在使用的应用。
- 除非用户主动选择且 macOS 成功完成注册，否则不会占用系统保留快捷键。

## 系统要求

- macOS 26 或更高版本
- Xcode 26 或更高版本
- Swift 5.9 或更高版本

LaunchSpace 主应用 Target 当前的最低部署版本为 macOS 26.0。部分测试或辅助 Target 仍保留较低的部署设置，但不会降低正式应用的系统要求。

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

可在 **设置 → 快捷键与手势** 中配置全局快捷键和手势。键盘快捷键使用公开的 Carbon 全局热键注册 API，不需要“辅助功能”或“输入监控”权限。如果组合键已被 macOS 或其他应用占用，请选择其他组合。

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

主应用 Target 已启用 App Sandbox。全局键盘快捷键使用公开 API，且不再请求辅助功能权限。源码中仍包含基于未公开 `MultitouchSupport` Framework 的可选触控板集成；除非获得 Apple 明确许可，否则在提交 Mac App Store 前必须关闭或移除。每次分发前仍应重新检查归档、Entitlement、隐私行为、商店元数据与当期审核要求。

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
