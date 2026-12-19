# LaunchSpace 图片与构建资源清单

核查日期为 2026 年 12 月 19 日。以当前 macOS 应用目标、Xcode 资源编译结果和本地 Debug 构建产物为准。排除构建缓存及 Git 历史。体积按 1 KiB 等于 1,024 字节计算。

项目中共有 55 张图片，其中 12 张作为应用构建输入，43 张未随应用发布。删除后者不会缩小安装包。下表中的源文件大小不等于编译后的占用。

## 应用内的资源

| 构建产物 | 字节 | 用途 |
|---|---:|---|
| `Assets.car` | 2,447,768 | Xcode 编译的 AppIcon 图标目录，已启用体积优化 |
| `AppIcon.icns` | 125,530 | macOS 根据 AppIcon 生成的应用图标 |
| `Rice-Paddy-light.jpg` | 1,563,333 | 毛玻璃内置图片的浅色壁纸，3840 × 2160 |
| `Yosemite-3-dark.jpg` | 1,396,229 | 毛玻璃内置图片的深色壁纸，3840 × 2160 |

资源目录原为 2,568,408 字节，本次减少了 120,640 字节。图标的同像素尺寸文件可能对应不同的逻辑尺寸和屏幕倍率，应保留各自槽位。

其他构建资源包括 9 种语言的 Localizable.strings 和系统生成的 App Intents 元数据。AccentColor 颜色集采用系统默认颜色。Dock 插件没有独立图片。应用列表图标从 macOS 获取，界面符号使用 SF Symbols，用户桌面壁纸及自选图片在运行时读取。

## 应用图标（10 张，随应用发布）

| 文件 | 像素 | KiB | 用途或重复关系 |
|---|---:|---:|---|
| [launchpad/Assets.xcassets/AppIcon.appiconset/1024x1024.png](launchpad/Assets.xcassets/AppIcon.appiconset/1024x1024.png) | 1024 × 1024 | 847.2 | 512x512 2x |
| [launchpad/Assets.xcassets/AppIcon.appiconset/icon_128x128.png](launchpad/Assets.xcassets/AppIcon.appiconset/icon_128x128.png) | 128 × 128 | 23.0 | 128x128 1x |
| [launchpad/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png](launchpad/Assets.xcassets/AppIcon.appiconset/icon_128x128%402x.png) | 256 × 256 | 80.1 | 128x128 2x |
| [launchpad/Assets.xcassets/AppIcon.appiconset/icon_16x16.png](launchpad/Assets.xcassets/AppIcon.appiconset/icon_16x16.png) | 16 × 16 | 1.3 | 16x16 1x |
| [launchpad/Assets.xcassets/AppIcon.appiconset/icon_16x16@2x.png](launchpad/Assets.xcassets/AppIcon.appiconset/icon_16x16%402x.png) | 32 × 32 | 2.5 | 16x16 2x |
| [launchpad/Assets.xcassets/AppIcon.appiconset/icon_256x256.png](launchpad/Assets.xcassets/AppIcon.appiconset/icon_256x256.png) | 256 × 256 | 80.1 | 256x256 1x，与 `launchpad/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png` 字节相同 |
| [launchpad/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png](launchpad/Assets.xcassets/AppIcon.appiconset/icon_256x256%402x.png) | 512 × 512 | 291.1 | 256x256 2x |
| [launchpad/Assets.xcassets/AppIcon.appiconset/icon_32x32.png](launchpad/Assets.xcassets/AppIcon.appiconset/icon_32x32.png) | 32 × 32 | 2.5 | 32x32 1x，与 `launchpad/Assets.xcassets/AppIcon.appiconset/icon_16x16@2x.png` 字节相同 |
| [launchpad/Assets.xcassets/AppIcon.appiconset/icon_32x32@2x.png](launchpad/Assets.xcassets/AppIcon.appiconset/icon_32x32%402x.png) | 64 × 64 | 6.8 | 32x32 2x |
| [launchpad/Assets.xcassets/AppIcon.appiconset/icon_512x512.png](launchpad/Assets.xcassets/AppIcon.appiconset/icon_512x512.png) | 512 × 512 | 291.1 | 512x512 1x，与 `launchpad/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png` 字节相同 |

## 内置壁纸（2 张，随应用发布）

| 文件 | 像素 | KiB | 用途或重复关系 |
|---|---:|---:|---|
| [launchpad/Resources/Wallpapers/Rice-Paddy-light.jpg](launchpad/Resources/Wallpapers/Rice-Paddy-light.jpg) | 3840 × 2160 | 1,526.7 | 浅色 |
| [launchpad/Resources/Wallpapers/Yosemite-3-dark.jpg](launchpad/Resources/Wallpapers/Yosemite-3-dark.jpg) | 3840 × 2160 | 1,363.5 | 深色 |

## 已排除的图标方案（1 张，未进入应用包）

| 文件 | 像素 | KiB | 用途或重复关系 |
|---|---:|---:|---|
| [launchpad/LaunchAppIcon.icon/Assets/06-app-grid-no-search.png](launchpad/LaunchAppIcon.icon/Assets/06-app-grid-no-search.png) | 1254 × 1254 | 1,107.4 | Icon Composer 方案 |

## 图标源文件和壁纸原图（5 张，未进入应用包）

| 文件 | 像素 | KiB | 用途或重复关系 |
|---|---:|---:|---|
| [assets/Logo/06-app-grid-no-search.png](assets/Logo/06-app-grid-no-search.png) | 1254 × 1254 | 1,107.4 | 图标源文件和壁纸原图，与 `launchpad/LaunchAppIcon.icon/Assets/06-app-grid-no-search.png` 字节相同 |
| [assets/Logo/1024x1024.png](assets/Logo/1024x1024.png) | 1024 × 1024 | 847.2 | 图标源文件和壁纸原图，与 `launchpad/Assets.xcassets/AppIcon.appiconset/1024x1024.png` 字节相同 |
| [assets/Logo/LaunchAppIcon.icon/Assets/06-app-grid-no-search.png](assets/Logo/LaunchAppIcon.icon/Assets/06-app-grid-no-search.png) | 1254 × 1254 | 1,107.4 | Icon Composer 方案，与 `launchpad/LaunchAppIcon.icon/Assets/06-app-grid-no-search.png` 字节相同 |
| [assets/Logo/Rice Paddy.jpg](assets/Logo/Rice%20Paddy.jpg) | 5120 × 2880 | 21,929.4 | 图标源文件和壁纸原图 |
| [assets/Logo/Yosemite 3.jpg](assets/Logo/Yosemite%203.jpg) | 5932 × 3337 | 12,071.9 | 图标源文件和壁纸原图 |

## 设计目录（8 张，未进入应用包）

| 文件 | 像素 | KiB | 用途或重复关系 |
|---|---:|---:|---|
| [Design/DefaultLaunchBackground.imageset/Rice-Paddy-light.jpg](Design/DefaultLaunchBackground.imageset/Rice-Paddy-light.jpg) | 3840 × 2160 | 1,526.7 | 设计目录，与 `launchpad/Resources/Wallpapers/Rice-Paddy-light.jpg` 字节相同 |
| [Design/DefaultLaunchBackground.imageset/Yosemite-3-dark.jpg](Design/DefaultLaunchBackground.imageset/Yosemite-3-dark.jpg) | 3840 × 2160 | 1,363.5 | 设计目录，与 `launchpad/Resources/Wallpapers/Yosemite-3-dark.jpg` 字节相同 |
| [Design/IconConcepts/01-prismatic-grid.png](Design/IconConcepts/01-prismatic-grid.png) | 1254 × 1254 | 1,431.6 | 设计目录 |
| [Design/IconConcepts/02-spatial-portal.png](Design/IconConcepts/02-spatial-portal.png) | 1254 × 1254 | 1,614.5 | 设计目录 |
| [Design/IconConcepts/03-launch-bloom.png](Design/IconConcepts/03-launch-bloom.png) | 1254 × 1254 | 1,567.8 | 设计目录 |
| [Design/IconConcepts/04-unfolding-grid.png](Design/IconConcepts/04-unfolding-grid.png) | 1254 × 1254 | 906.3 | 设计目录 |
| [Design/IconConcepts/05-launchspace-prism.png](Design/IconConcepts/05-launchspace-prism.png) | 1254 × 1254 | 1,594.9 | 设计目录 |
| [Design/IconConcepts/06-app-grid-no-search.png](Design/IconConcepts/06-app-grid-no-search.png) | 1254 × 1254 | 1,107.4 | 设计目录，与 `launchpad/LaunchAppIcon.icon/Assets/06-app-grid-no-search.png` 字节相同 |

## 商店素材（29 张，未进入应用包）

| 文件 | 像素 | KiB | 用途或重复关系 |
|---|---:|---:|---|
| [assets/app-store/LaunchSpace-AppIcon-1024.png](assets/app-store/LaunchSpace-AppIcon-1024.png) | 1024 × 1024 | 1,401.0 | 商店图标 |
| [assets/app-store/background-01.png](assets/app-store/background-01.png) | 1586 × 992 | 1,530.7 | 商店预览生成脚本的输入 |
| [assets/app-store/background-02.png](assets/app-store/background-02.png) | 1586 × 992 | 1,535.2 | 商店预览生成脚本的输入 |
| [assets/app-store/background-03.png](assets/app-store/background-03.png) | 1586 × 992 | 1,521.7 | 商店预览生成脚本的输入 |
| [assets/app-store/background-04.png](assets/app-store/background-04.png) | 1586 × 992 | 1,270.4 | 商店预览生成脚本的输入 |
| [assets/app-store/preview-en-01-home.png](assets/app-store/preview-en-01-home.png) | 2880 × 1800 | 2,560.8 | 商店预览图 |
| [assets/app-store/preview-en-02-search.png](assets/app-store/preview-en-02-search.png) | 2880 × 1800 | 1,905.8 | 商店预览图 |
| [assets/app-store/preview-en-03-folders.png](assets/app-store/preview-en-03-folders.png) | 2880 × 1800 | 2,204.6 | 商店预览图 |
| [assets/app-store/preview-en-04-keyboard.png](assets/app-store/preview-en-04-keyboard.png) | 2880 × 1800 | 2,184.6 | 商店预览图 |
| [assets/app-store/preview-zh-01-home.png](assets/app-store/preview-zh-01-home.png) | 2880 × 1800 | 2,700.4 | 商店预览图 |
| [assets/app-store/preview-zh-02-search.png](assets/app-store/preview-zh-02-search.png) | 2880 × 1800 | 1,892.6 | 商店预览图 |
| [assets/app-store/preview-zh-03-folders.png](assets/app-store/preview-zh-03-folders.png) | 2880 × 1800 | 2,024.8 | 商店预览图 |
| [assets/app-store/preview-zh-04-keyboard.png](assets/app-store/preview-zh-04-keyboard.png) | 2880 × 1800 | 2,314.6 | 商店预览图 |
| [assets/app-store/previews/LaunchSpace-Mac-Preview-01-Main-Framed-en-US.png](assets/app-store/previews/LaunchSpace-Mac-Preview-01-Main-Framed-en-US.png) | 2880 × 1800 | 4,044.1 | 商店预览图 |
| [assets/app-store/previews/LaunchSpace-Mac-Preview-01-Main-Framed-zh-CN.png](assets/app-store/previews/LaunchSpace-Mac-Preview-01-Main-Framed-zh-CN.png) | 2880 × 1800 | 3,716.0 | 商店预览图 |
| [assets/app-store/previews/LaunchSpace-Mac-Preview-01-Main-zh-CN.png](assets/app-store/previews/LaunchSpace-Mac-Preview-01-Main-zh-CN.png) | 2880 × 1800 | 3,446.6 | 商店预览图 |
| [assets/app-store/previews/LaunchSpace-Mac-Preview-02-Folders-Framed-en-US.png](assets/app-store/previews/LaunchSpace-Mac-Preview-02-Folders-Framed-en-US.png) | 2880 × 1800 | 4,023.2 | 商店预览图 |
| [assets/app-store/previews/LaunchSpace-Mac-Preview-02-Folders-Framed-zh-CN.png](assets/app-store/previews/LaunchSpace-Mac-Preview-02-Folders-Framed-zh-CN.png) | 2880 × 1800 | 3,510.5 | 商店预览图 |
| [assets/app-store/previews/LaunchSpace-Mac-Preview-02-Folders-zh-CN.png](assets/app-store/previews/LaunchSpace-Mac-Preview-02-Folders-zh-CN.png) | 2880 × 1800 | 3,254.6 | 商店预览图 |
| [assets/app-store/previews/LaunchSpace-Mac-Preview-03-Settings-General-Framed-en-US.png](assets/app-store/previews/LaunchSpace-Mac-Preview-03-Settings-General-Framed-en-US.png) | 2880 × 1800 | 3,053.6 | 商店预览图 |
| [assets/app-store/previews/LaunchSpace-Mac-Preview-03-Settings-General-Framed-zh-CN.png](assets/app-store/previews/LaunchSpace-Mac-Preview-03-Settings-General-Framed-zh-CN.png) | 2880 × 1800 | 2,912.1 | 商店预览图 |
| [assets/app-store/previews/LaunchSpace-Mac-Preview-04-Settings-Shortcuts-Framed-en-US.png](assets/app-store/previews/LaunchSpace-Mac-Preview-04-Settings-Shortcuts-Framed-en-US.png) | 2880 × 1800 | 3,413.5 | 商店预览图 |
| [assets/app-store/previews/LaunchSpace-Mac-Preview-04-Settings-Shortcuts-Framed-zh-CN.png](assets/app-store/previews/LaunchSpace-Mac-Preview-04-Settings-Shortcuts-Framed-zh-CN.png) | 2880 × 1800 | 3,467.6 | 商店预览图 |
| [assets/app-store/source-en-folder.jpg](assets/app-store/source-en-folder.jpg) | 1366 × 768 | 91.9 | 商店预览生成脚本的输入 |
| [assets/app-store/source-en-home.jpg](assets/app-store/source-en-home.jpg) | 1366 × 768 | 120.8 | 商店预览生成脚本的输入 |
| [assets/app-store/source-en-search.jpg](assets/app-store/source-en-search.jpg) | 1366 × 768 | 70.7 | 商店预览生成脚本的输入 |
| [assets/app-store/source-zh-folder.jpg](assets/app-store/source-zh-folder.jpg) | 1366 × 768 | 70.6 | 商店预览生成脚本的输入 |
| [assets/app-store/source-zh-home.jpg](assets/app-store/source-zh-home.jpg) | 1366 × 768 | 137.0 | 商店预览生成脚本的输入 |
| [assets/app-store/source-zh-search.jpg](assets/app-store/source-zh-search.jpg) | 1366 × 768 | 69.0 | 商店预览生成脚本的输入 |
