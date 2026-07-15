# OrbitPad

一个高度还原 macOS Monterey 经典 Launchpad 交互与视觉的原生应用启动器。
项目代号 **OrbitPad**。原创图标与名称，不使用 Apple 商标、
Launchpad 名称、火箭图标或系统私有资源。

平台基线：**macOS 15+**。后续会单独验证并适配 macOS 26+ 的系统行为变化。

> 注意：本项目读取本机已安装 `.app` 的系统图标用于展示；
> (`NSWorkspace.shared.icon(forFile:)`) 允许的行为。

---

## A. 架构说明与关键决策

### 分层
```
┌──────────────────────────────────────────────┐
│  App / Window Layer (AppKit)                 │
│  main.swift · AppDelegate · OrbitPadPanel    │
├──────────────────────────────────────────────┤
│  Presentation Layer (SwiftUI)                │
│  OrbitPadRootView · PageGridView · AppIcon   │
│  SearchBarView · PageDotsView · FolderExpand │
├──────────────────────────────────────────────┤
│  ViewModel (MainActor, ObservableObject)     │
│  OrbitPadViewModel                           │
├──────────────────────────────────────────────┤
│  Services / Repositories                     │
│  AppCatalogService · LayoutRepository        │
│  LauncherService · HotkeyService · IconCache │
├──────────────────────────────────────────────┤
│  Models (Codable value types)                │
│  AppItem · FolderItem · GridItem · Page      │
│  LayoutState                                 │
└──────────────────────────────────────────────┘
```

### 关键决策

1. **App Sandbox 已关闭**：启动器必须读取 `/Applications` 并启动其他 App，
   沙盒会拦截。这是 launcher 类应用的常规做法。保留 Hardened Runtime，
   分发时仍可 notarize。
2. **背景用 `NSVisualEffectView` 而非截图模糊**：现代 macOS 弱化了
   `CGWindowListCreateImage` 与 `CGDisplayCreateImage`，改用 ScreenCaptureKit
   需要权限弹窗，破坏「瞬时打开」体验。改用强材质 `.hudWindow` + 深色遮罩，
   视觉接近经典 Launchpad 且零权限、零异步。
3. **拖拽只传 item id**：SwiftUI 的 `.onDrag` payload 只能携带
   `NSItemProvider`，所以拖拽时只传字符串 id，落到目标后再由 ViewModel 的
   `locate(:)` 反查原项。这样视图层无状态、ViewModel 单一数据源。
4. **网格容量由屏幕尺寸解算**：`GridGeometry.resolve(forScreen:)` 根据可见
   区域面积算出列/行数，保证「大图标 + 大间距」的经典比例，不硬编码分辨率。
5. **持久化 debounce 400ms**：拖拽过程中频繁改 layout，写入用
   `Task.sleep` 合并，避免磁盘抖动。
6. **Hosting view 复用**：`presentPanel` 只在首次创建 `NSHostingView`，之后
   复用，确保搜索框焦点和动画状态在隐藏/重显之间不丢。
7. **AppIntent 只做入口**：`OpenOrbitPadIntent` 让系统和 Xcode 元数据提取器
   有一个真实意图；它只发送显示面板通知，不改变布局状态。

---

## B. 目录结构

```
launchpad/
├── README.md                         # 本文件
├── launchpad.xcodeproj/              # Xcode 工程
└── launchpad/
    ├── Info.plist                    # LSUIElement=true（无 Dock 图标后台运行）
    ├── main.swift                    # 手动 NSApplication 入口
    ├── AppDelegate.swift             # 状态栏 + F4 + 生命周期
    ├── Assets.xcassets/              # App 图标占位
    ├── Models/
    │   ├── AppItem.swift             # 单个应用
    │   ├── FolderItem.swift          # 文件夹
    │   ├── GridItem.swift            # enum app/folder
    │   ├── Page.swift                # 一页
    │   └── LayoutState.swift         # 顶层持久化结构
    ├── Services/
    │   ├── AppCatalogService.swift   # 扫描 /Applications 等
    │   ├── LayoutRepository.swift    # Application Support/OrbitPad/layout.json
    │   ├── LauncherService.swift     # 启动/卸载
    │   ├── HotkeyService.swift       # F4 全局监听
    │   ├── IconCache.swift           # 图标懒加载缓存
    │   ├── OrbitPadAppIntent.swift   # 公开 AppIntent：Open OrbitPad
    │   └── ScreenshotBlurService.swift# 占位（实际用 NSVisualEffectView）
    ├── Support/
    │   ├── GridGeometry.swift        # 自适应网格几何
    │   └── FolderIconComposer.swift  # 文件夹九宫格合成图标
    ├── ViewModels/
    │   └── OrbitPadViewModel.swift   # 核心状态机
    ├── Views/
    │   ├── OrbitPadRootView.swift    # 根视图 + 分页手势
    │   ├── PageGridView.swift        # 单页网格 + 拖拽落点
    │   ├── AppIconView.swift         # 单元：图标 + 名字 + 编辑态
    │   ├── SearchBarView.swift       # 胶囊搜索框
    │   ├── PageDotsView.swift        # 底部圆点
    │   ├── SimulatedDockView.swift   # 原创演示 Dock（默认关闭）
    │   ├── FolderExpansionView.swift # 文件夹展开
    │   └── WiggleModifier.swift      # 抖动动画 + Reduce Motion
    └── Window/
        ├── OrbitPadPanel.swift       # NSPanel 子类 + 开合动画
        └── BlurredBackgroundView.swift# NSVisualEffectView 承托层
```

---

## C–F. 构建 / 运行 / 测试

### 构建
```bash
cd /Users/skyzizhu/Desktop/AppProject/launchpad
xcodebuild -project launchpad.xcodeproj -scheme launchpad -configuration Debug build
```
或用 Xcode 打开 `launchpad.xcodeproj` 按 ⌘R。

要求：Xcode 16+，macOS 15 SDK 或更高。

### 首次运行
- 启动后 0.4s 自动弹出面板（首次演示）。
- 后台异步扫描 `/Applications`、`/System/Applications`、
  `/System/Applications/Utilities`、`~/Applications`，扫完图标渐次出现。
- 首次按 F4 会触发系统的「辅助功能 / 输入监控」授权弹窗（全局键监听需要），
  在系统设置里允许 OrbitPad 即可。

### 快捷键
| 键 | 行为 |
|---|---|
| F4 | 显示/隐藏面板（默认，可在 HotkeyService 改） |
| Esc | 关文件夹 → 清搜索 → 关面板（逐级） |
| ← → | 翻页 |
| ↑ ↓ ← →（搜索态） | 切换高亮 |
| Return | 启动当前选中项；搜索态默认启动第一项 |
| Cmd+F | 聚焦搜索框 |
| Option | 进入编辑态（抖动） |

### 状态栏菜单
- **Open OrbitPad**：显示或隐藏面板。
- **Demo Dock**：开启原创模拟 Dock，仅用于截图或 Demo；默认关闭，不替代系统 Dock。
- **Quit OrbitPad**：退出应用。

### 数据存储
`~/Library/Application Support/OrbitPad/layout.json`（Codable JSON）。
删掉该文件即重置布局。

### 测试清单（人工验证）
- [ ] **扫描**：面板出现真实 /Applications 图标，按名排序。
- [ ] **启动**：单击图标，对应 App 启动，面板隐藏。
- [ ] **分页**：图标多于一页容量时出现底部圆点；左右滑/方向键/点圆点都能翻页；
      松手吸附整页（paging，不是按像素滑）。
- [ ] **搜索**：键入即时过滤；方向键切换高亮；Return 启动当前项；
      Esc 清搜索、再 Esc 关面板。
- [ ] **拖拽**：长按图标拖到另一图标上停留 → 合并成文件夹；
      文件夹内拖出只剩一个 → 自动解散。
- [ ] **文件夹**：点文件夹展开，点标题可改名，点外部/Esc 关闭。
- [ ] **右键菜单**：Open、Show in Finder、Remove from OrbitPad 可用。
- [ ] **删除确认**：编辑态非系统 app 左上角 X 会先确认 Move to Trash。
- [ ] **持久化**：重排后退出再开，布局保留。
- [ ] **多显示器**：按鼠标所在屏幕显示面板。
- [ ] **Reduce Motion**：系统设置开启后，抖动与弹簧改为淡入淡出。
- [ ] **缺失应用**：手动删一个 app，重启 OrbitPad，该位置 30 天内保留，
      一轮刷新后自动清理。

### 已知限制
- 全局快捷键默认 F4；自定义快捷键 UI 暂未做面板，需改 `HotkeyService`。
- 拖拽到屏幕左右边缘自动翻页（500ms）尚未实现；同页拖拽与跨页移动可用。
- 截图模糊因系统 API 弃用改用 `NSVisualEffectView`，纯色桌面背景下
  可能不如真版 Launchpad 那样能看到桌面内容透出。

---

## G. 后续可选增强
- iCloud 同步 `layout.json`（用 `NSMetadataQuery`）。
- 导入旧 Launchpad 排列（解析 `com.apple.dock.launchpad` 的 sqlite，仅本地）。
- 快捷分组：多选拖入文件夹。
- 可配置网格密度（设置面板）。
- ScreenCaptureKit 截图模糊作为可选画质开关。
