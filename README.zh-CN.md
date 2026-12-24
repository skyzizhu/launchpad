# LaunchSpace 原生 Mac 启动台

**简体中文** | [English](README.md) | [隐私政策](PRIVACY.zh-CN.md)

LaunchSpace 是为 macOS 26 Tahoe 及后续版本打造的原生启动台替代工具。用触控板捏合打开，自定义图标位置和文件夹，也可以在横向翻页和纵向滚动之间切换，保留熟悉的排列。

[官网与 Mac 版下载](https://microqtum.com/zh-hans/) · [在线体验启动台](https://microqtum.com/zh-hans/#demo) · [触控板手势](https://microqtum.com/zh-hans/#gestures)

LaunchSpace 默认使用毛玻璃，可在「设置 → 通用」切换到液态玻璃。面板在当前显示器的可用区域内居中，保留系统菜单栏和 Dock。面板按屏幕比例分配留白，横屏两侧更宽，竖屏上下更宽。它不复制 Apple 私有资源，也不读取或修改系统应用启动器的私有数据库。

> LaunchSpace 是独立项目，与 Apple Inc. 没有关联，也未获得其认可或发行。Apple、macOS 和 App Store 是 Apple Inc. 的商标。

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-111111?logo=apple)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white)
![SwiftUI + AppKit](https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-0A84FF)

![LaunchSpace 应用启动器预览](assets/app-store/preview-zh-01-home.png)

## 为什么选择 LaunchSpace？

LaunchSpace 面向希望通过视觉网格快速寻找应用，同时又重视原生性能和键盘效率的 macOS 用户。它会扫描本机安装的 `.app`，显示真实图标和本地化名称，并在后续启动时严格恢复用户调整后的页面与文件夹布局。

### 主要特性

- **专注空间布局的应用启动器**：支持分页、文件夹、搜索、拖拽操作与流畅呈现。
- **原生 macOS 体验**：使用 SwiftUI、AppKit、Core Animation 与 `NSWorkspace`。
- **完整发现应用**：扫描系统、用户、CoreServices、已挂载磁盘和标准 Applications 目录。
- **常用与新安装**。搜索框两侧提供快捷入口，常用排序按最近使用时间和启动频率计算，每 14 天权重减半。新应用首次成功启动或发现满 7 天后移除标记。首次扫描将已有应用作为基准。
- **应用排列**。初始和重置布局把系统应用放在前面，用户应用按加入目录时间从早到晚排列，缺失时参考创建日期。新应用追加到布局末尾或相应文件夹末尾，已有应用保留原页和格位。目录变动自动刷新，打开面板时再次检查。
- 在「设置 → 通用」选择**图标大小**。小、中（默认）、大三档同步调整主页和文件夹内的图标。主面板大小、每页 35 个位置和手动排序保持不变。
- **横向分页（默认）**每页 35 个位置，横向面板排成 7 列 5 行，纵向面板排成 5 列 7 行。更换屏幕时保留原有分页和顺序。
- **搜索与键盘导航**。可用中英文名称、简繁体、全拼或首字母搜索应用和文件夹。例如输入 `Notes`、`beiwanglu` 或 `bwl` 查找备忘录。支持 Tab、方向键和 Return。
- 在 **设置 → 布局 → 滚动方向** 切换横向分页和纵向滚动。主网格和文件夹共用此偏好。纵向模式连续显示所有应用，隐藏分页指示器。切换模式保留原有排列。
- **完整拖拽整理**：调换顺序、创建文件夹、拖入文件夹以及从文件夹拖出。
- **布局持久化**：调整完成后按顺序将布局写入本机 JSON 文件，正常退出前等待写入完成。
- **多显示器支持**：在哪块屏幕触发，就在哪块屏幕显示。
- **无障碍支持**：提供 VoiceOver 描述并尊重“减弱动态效果”。
- **多语言界面**：支持英语、简体中文、繁体中文、日语、韩语、法语、德语、西班牙语和阿拉伯语。

## 1.0.2 更新

- 将 LaunchSpace 主应用的最低部署版本提升至 **macOS 26.0**。
- 扩展应用扫描范围，覆盖标准系统目录、用户目录、CoreServices 和已挂载磁盘中的 Applications 目录，减少可启动应用遗漏。
- 将全局快捷键从辅助功能事件拦截改为公开的 Carbon `RegisterEventHotKey` API。
- 全局键盘快捷键不再申请“辅助功能”或“输入监控”权限。
- 全新安装后，首次打开启动台时询问是否在登录时启动。选择「开启」后才注册登录项，之后可在「设置 → 通用」中更改。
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
| `Escape` | 在主界面或搜索结果中隐藏启动台。组词、拖拽、编辑、弹框或文件夹打开时先退出当前操作 |
| 方向键 | 移动当前选中项 |
| `Return` | 打开选中项。搜索时未手动选择则打开第一项 |
| `Tab` / `Shift-Tab` | 在搜索结果之间切换 |
| `Command-F` | 聚焦搜索框 |
| `Command-W` | 隐藏启动器或关闭当前设置窗口 |
| `Command-Left` / `Command-Right` | 横向模式下翻页 |
| `Command-Up` / `Command-Down` | 纵向模式下滚动到顶部或底部 |
| `Option` | 进入编辑模式 |
| 触控板或妙控鼠标 | 左右滑动翻页，纵向模式下上下连续滚动 |
| 鼠标滚轮 | 横向模式下翻页，纵向模式下连续滚动 |
| 拖动网格空白处 | 左右拖动翻页，纵向模式下上下拖动滚动 |

在 **设置 → 快捷键与手势** 中点击录入框，按下新的组合键即可保存。录制时按 Esc 取消，按 Delete 清除。点击方向键示意可预览翻页或纵向滚动。键盘快捷键使用公开的 Carbon 全局热键注册 API，不需要“辅助功能”或“输入监控”权限。如果组合键已被 macOS 或其他应用占用，请选择其他组合。

### DMG 版的手势和程序坞设置

- 在“快捷键与手势”中选择三、四或五指捏合。默认是拇指与三指。捏合时启动台随手指显示，张开时收起，松手前反向可取消。预览时原应用保留键盘焦点。
- 触发角默认关闭。选择一个角落后，将指针移至任一显示器的对应角落，停留约 0.18 秒即可打开启动台。建议避开 macOS 已分配的触发角。
- 后台运行默认开启。从系统或个人的“应用程序”文件夹首次以后台模式运行时，LaunchSpace 会尝试将图标添加到程序坞末尾。手动移除后不会自动加回。可在“设置 → 通用 → 后台运行”中重新添加，或将已固定的其他副本切换为当前版本。若程序坞未立即刷新，请在下次登录后查看。
- “通用”中的程序坞角标默认关闭，仅同步 Dock 提供的标记。开启后按提示授予辅助功能权限。其他功能无需此权限。
- 分发时保留随应用嵌入的 DockBadgeReader.xpc。使用与主程序相同的团队先签名该组件，再签名主程序。辅助组件独立于主程序沙盒，双方校验对方的团队及标识。

## 应用整理

- 新安装时默认横向分页。每次启动进程从第一页开始，同一次运行中再次唤起会保留当前页。
- 拖动图标可调整顺序。在另一个应用中央短暂停留，看到文件夹预览后松开即可合并。
- 拖到已有文件夹中央松开即可加入。继续停留可展开文件夹，选择插入位置。
- 文件夹内也可以拖动换位。将应用拖出容器后松开，或稍停后继续在主网格中拖动。
- 横向模式下靠近左右边缘可连续翻页。在主网格最后一页的右边缘停留可创建新页。纵向模式下靠近上下边缘会自动滚动。
- 将应用图标拖出启动台，在程序坞的应用区松开即可固定，启动台内的排列保持不变。按 Esc 可取消拖动。空的临时页面不会保留。
- 长按可移除的应用，点击红色按钮并确认，即可将应用移到废纸篓。常规移除失败时，LaunchSpace 可能请求控制访达，只对已确认的应用执行移到废纸篓操作。若已拒绝授权，请前往「系统设置 → 隐私与安全性 → 自动化」，展开 LaunchSpace 并打开「访达」。如果列表中没有 LaunchSpace，也可以点击「在 Finder 中显示」，确认选中目标应用后按 ⌘⌫。
- 点击文件夹标题旁的铅笔可以修改名称。
- 初始布局会将同一应用目录下的多个应用归组。系统“实用工具”也收纳来自 CoreServices 的系统工具。
- 刷新只对新发现的应用归组。已有文件夹保留名称和成员顺序，放在外面的应用也会留在原位。
- 右键选择「从 LaunchSpace 移除」只会隐藏应用，应用文件仍在 Mac 上。恢复默认布局也会重新显示已隐藏的应用。
- 隐藏或移走应用后，同页或同一文件夹内的后续图标按原顺序补位。外接盘断开或目录无法读取时保留原位置。

在 **设置 → 布局 → 滚动方向** 中，将鼠标移到预览图上即可查看效果。点击预览图后，启动台和文件夹会一起切换。开启系统的“减少动态效果”后，预览图保持静止。

LaunchSpace 会在本机自动保存应用顺序、文件夹和隐藏项目。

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
- `OrbitPadRootView` 组合界面并管理交互状态的生命周期。网格与搜索、分页、拖拽、文件夹、应用操作分别放在 `+Grid`、`+Paging`、`+Dragging`、`+Folders` 和 `+Actions` 扩展中。
- `PagerInteractionState` 管理翻页和中途改向，`FolderPresentation` 管理文件夹开合并丢弃过期的动画回调。两者都可以脱离窗口测试。
- `LauncherKeyboard` 分发面板键盘事件，`OrbitPadViewModel+Selection` 处理选中项的移动。
- `OrbitPadViewModel` 持有页面、文件夹和选中状态，提交布局变更。
- `AppCatalogService` 在主线程之外扫描应用。`CatalogLayout` 负责初次排列和容量修复，日常刷新由 `CatalogGrouping` 保留用户的手动排列。
- `AppSettings` 接受独立的 `UserDefaults` 以隔离测试数据。语言选择和文本格式化位于 `AppSettings+Localization`，译文位于 `AppTranslations`。
- `LayoutRepository`：按提交顺序原子写入 JSON 布局。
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

全局捏合手势使用仅针对 `AppleMultitouchDeviceUserClient` 的 IOKit 临时例外。修改签名权限后需要重新构建并运行。关闭手势会停止设备监听。

主应用 Target 已启用 App Sandbox。全局键盘快捷键使用公开 API，且不再请求辅助功能权限。源码中仍包含基于未公开 `MultitouchSupport` Framework 的可选触控板集成；除非获得 Apple 明确许可，否则在提交 Mac App Store 前必须关闭或移除。每次分发前仍应重新检查归档、Entitlement、隐私行为、商店元数据与当期审核要求。

## 后续方向

- 可选的 iCloud 布局同步
- 可配置网格密度
- 智能分组与文件夹建议
- 更多键盘自定义能力

## 参与贡献

欢迎提交 Issue 和范围清晰的 Pull Request。报告交互问题时，请附上 macOS 版本、显示器配置、输入设备、复现步骤与预期行为。

## 名称与素材

LaunchSpace 名称、图标和视觉素材为项目原创。已安装应用的图标属于各自权利人，仅作为本机启动器内容展示。
