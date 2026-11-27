# AlbumWall — macOS 动态专辑封面桌面背景

类似 macOS 原生「专辑插图 (Album Artwork)」屏保的动态桌面背景应用。运行在桌面图层（位于系统壁纸之上、桌面图标之下），不拦截鼠标点击，支持多显示器，并在顶部菜单栏提供便捷控制。

## 功能特点

- **经典 3D 翻转轮换**：基于 Core Animation (`CATransformLayer`) 的硬件加速 3D 水平/垂直翻转动画，也支持「平滑淡入淡出」与「缩放切换」。
- **三种图片来源**：
  - **Apple Music 曲库**（通过 `iTunesLibrary` 自动读取本地曲库专辑封面）
  - **本地文件夹**（递归扫描 `jpg/png/webp/heic` 等图片，并支持直接从 `mp3/m4a/flac` 等音频文件中提取内嵌专辑封面）
  - **内置艺术封面**：自动生成 36 张极简唱片/包豪斯风格封面
- **菜单栏常驻控制**：不占 Dock 栏，支持随时切换图片来源、网格密度（3~8 行）、轮换频率、网格间距、背景压暗（凸显桌面图标）、暂停/继续与立即换一批。
- **低功耗设计**：休眠或息屏时自动暂停动画，多显示器热插拔自动适配。

## 构建与运行

```bash
cd /Users/gche/repos/AlbumWall
./build_app.sh
open build/AlbumWall.app
```

构建产物均输出至 `build/` 目录（已被 `.gitignore` 忽略）。如需开机自启，可将 `build/AlbumWall.app` 拖入 `/Applications`，并在「系统设置 → 通用 → 登录项」中添加。
