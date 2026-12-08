# WindowBadge 窗口角标

[English](README.md) · **简体中文** · [下载 Apple 芯片版](https://github.com/GundamLeee/WindowBadge/releases/latest)

三指上滑打开调度中心，窗口缩小后常常很难分辨。WindowBadge 会在每个窗口缩略图左上角加上所属应用的图标。找到熟悉的图标，直接点进窗口就行。

![访达、备忘录、Safari 和终端示例窗口出现角标的过程](docs/demo.gif)

*演示使用虚构窗口内容和应用自身的角标绘制代码。[查看静态预览](docs/preview.png)。*

## 安装和使用

适用于搭载 **Apple 芯片**、运行 **macOS 27 或更高版本**的 Mac。菜单跟随系统语言，支持简体中文和英文。

1. 退出旧版「窗口角标」或其他 WindowBadge 副本。从[发布页](https://github.com/GundamLeee/WindowBadge/releases/latest)下载应用压缩包，解压后把 **WindowBadge.app** 拖到「应用程序」。
2. 打开应用，在菜单栏找到左上角带圆点的窗口图标。
3. 前往「系统设置 → 隐私与安全性 → 辅助功能」，开启 **WindowBadge**。部分系统中这个页面叫「设备控制和数据访问」。如果之前用过「窗口角标」，英文版需要单独授权。
4. 三指上滑打开调度中心。菜单里可以选择 **32、40、48 或 56 pt**，默认 40 pt。

**升级后**，如果角标出现得晚或入场动画消失，即使辅助功能开关已打开，授权也可能仍对应旧版。请在辅助功能列表中选中 WindowBadge，点 **−** 移除这条授权，再点 **+** 添加 `/Applications/WindowBadge.app` 并开启开关。

下载包使用本机临时签名，未经 Apple 公证，首次打开时可能被 macOS 拦截。也可以选择[从源码构建](#从源码构建)。

<img src="docs/menu-zh.png" width="350" alt="WindowBadge 中文菜单，可暂停显示、选择四种图标大小或退出">

## 角标什么时候出现？

上滑时预先准备图标，系统确认进入调度中心后才显示。滑到一半又退回，桌面上不会提前出现角标。图标沿窗口移动方向滑入并放大，目标是在确认后约 220 毫秒到位。实际时间随手势变化。开启「减弱动态效果」会跳过动画。

角标不会挡住点击。按 Esc 时会立即撤下角标。未开启辅助功能时，应用会等窗口排列稳定后再显示。WindowBadge 在本机处理窗口和辅助功能信息，不录屏、不保存按键记录，也不联网传输数据。

### 已知限制

- 应用依赖 macOS 提供的调度中心窗口信息，系统升级后可能需要适配。
- 同一应用的多个窗口共用同一图标。跨桌面时，飞入动画的起点可能有偏差。
- 如果角标出现较晚，请检查 **WindowBadge** 的授权，并确认只有一个版本在运行。需要临时关闭时，可以在菜单中选择「暂停显示」。

## 从源码构建

请在已登录图形桌面的 Mac 上安装带有 macOS 27 SDK 和 Swift 6 的 Xcode 命令行工具。

```sh
git clone https://github.com/GundamLeee/WindowBadge.git
cd WindowBadge
./build.sh
./Tests/run.sh
open build/WindowBadge.app
```

测试通过临时应用副本检查中英文菜单、预读时的隐藏状态、取消、快速重进和备用布局判断。触控板的真实手感仍需手动确认。

## 许可与致谢

采用 [MIT 许可](LICENSE)。辅助功能代码改编自 Minung Han 的 [Mission Control Labels](https://github.com/hmu332233/mission-control-labels)，原作者声明见[第三方许可](THIRD-PARTY-NOTICES)。演示中的应用图标归各自权利人所有。
