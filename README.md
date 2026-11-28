# Orbital

为 macOS 上的 ChatGPT 桌面端制作一个有分镜的开场。内置主题「星轨观测员」从星图描线开始，逐步上色、点亮星环，再淡到半透明的循环星空。

![Orbital 的分镜和播放设置](docs/preview.jpg)

## 快速开始

需要 macOS 13 或更新版本以及 Xcode 命令行工具。使用桌面端浮层时，请先安装 ChatGPT。

```bash
bash ./build.sh
open build/Orbital.app
```

- 点 **播放预览** 查看完整开场，或用分镜缩略图和进度条查看单个转场。
- 点 **在 ChatGPT 中预览内置主题**，把动画放到当前 ChatGPT 窗口上试一次。
- 启用 **新启动时自动播放** 并保存，然后让 Orbital 保持运行。ChatGPT 下次从未运行状态启动时会播放，切换回已经开的窗口时继续使用当前浮层。
- 从菜单栏的 **✦** 菜单关闭浮层、重新打开设置或退出 Orbital。首次运行默认关闭自动播放。

预览工作室支持临时导入图片或视频。ChatGPT 窗口浮层使用随包分发的内置主题。导入的媒体在本次会话内保留。

## 实现

- `main.m` 提供工作室窗口、菜单栏和本机设置。
- `DesktopOverlay.m` 通过 `NSWorkspace` 发现 ChatGPT 应用，再用 Core Graphics 获取可见窗口的位置和尺寸。AppKit 浮层始终允许点击穿透，切换到其他应用时隐藏。
- `ui/` 放置界面和动效时间轴。工作室和桌面浮层使用同一份 WebKit 渲染代码，可以从 `studio.js` 的 `renderStory` 调整节奏。

Orbital 本地运行，工作室素材和设置保存在本机。应用不读取会话内容、不要求 API Key 或屏幕录制权限，也不会修改 ChatGPT 安装包。窗口匹配以当前前台进程内最大的普通窗口为准。

## 贡献与许可

欢迎提交问题和 Pull Request。修改浮层或动效时，可以用工作室预览检查分镜，再用 ChatGPT 窗口预览检查淡出、点击穿透与切换应用。

项目采用 [MIT 许可证](LICENSE)，随包分发的「星轨观测员」图片为本项目制作的示例素材。开场浮层的设计灵感来自 [AI Boot Animations](https://github.com/wynneceles/ai-boot-animations)。Orbital 是独立项目，与 OpenAI 无隶属关系。
