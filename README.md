# Trim

Trim 是一个自用的 macOS 菜单栏工具。它把系统状态、网速、音频与听力保护、显示器控制合进一个菜单栏图标，用来替代 FineTune、MonitorControl 和单独的网速监控软件。

![菜单栏图标在各种状态下的样子，含右侧两行网速](docs/images/menu-bar.png)

![面板主页与二级页](docs/images/panels.png)

## 功能

**系统状态与网速**

- 电量画成外环，Wi‑Fi 信号画成环内扇形。接电时右下角加闪电，低电量变红，低电量模式变黄。
- 图标右侧两行小字显示上下行网速，每秒刷新。
- 面板里有 Wi‑Fi 开关、网络名称和剩余或充满时间。
- 保持唤醒。可以只保持运行让屏幕照常熄灭，也可以连屏幕一起常亮。时长选 30 分钟到 4 小时或不限，到点自动结束。合盖也继续运行，放进包里前记得关闭。开启时菜单栏图标右上角多一个圆点。

**音频与听力保护**

- 切换输出和输入设备，一键静音麦克风。
- 按设备设定最大音量，误触音量键或切换设备时不会突然拉满。
- 当前输出是蓝牙耳机时显示左右耳和充电盒电量。
- 按应用调节音量，10 段均衡和 5 个预设。
- 突发响度保护会压低广告、切视频或会议接入时的突然巨响。
- 估算耳机高音量收听时长，超过 60 分钟给出提示。这是估算值，不是分贝计。

**显示器**

- 内建屏亮度。
- 外接屏经 DDC/CI 调节硬件亮度与音量，不支持 DDC 的屏幕自动改用软件调光。
- 亮度键调节鼠标所在的外接屏。声音从外接屏输出时，音量键调节那台屏的音量。两者都会显示轻量提示，其他情况仍交给系统。

面板主页只放高频控件。切换设备与音量上限、应用音量与均衡、保持唤醒、设置各是一个二级页。

## 平台

只支持 Apple Silicon 和 macOS 26 及以上。Intel Mac、旧系统和老旧外设不在范围内。

Trim 调用了几个系统私有 API，分别用于 DDC 通讯、内建屏亮度和耳机电量，所以不会上架 App Store。

## 安装

从 [Releases](https://github.com/SweetRetry/trim/releases) 下载最新的 `Trim-版本号.zip`，解压后把 `Trim.app` 拖进“应用程序”。

Trim 用的是自签名证书，没有经过 Apple 公证，所以第一次打开会被系统拦下。点“完成”关掉提示，然后在“系统设置”的“隐私与安全性”页面底部点“仍要打开”。也可以在终端执行 `xattr -dr com.apple.quarantine /Applications/Trim.app`。

## 从源码构建

需要 Xcode 命令行工具，Swift 6.2 或更新。

```sh
scripts/build.sh --install
```

这条命令会构建、签名，装到 `/Applications/Trim.app` 并启动。首次运行时，它会在 `~/Library/Keychains/trim-signing.keychain-db` 建一个本地签名证书。证书密码保存在 `~/.config/trim/signing-password`。固定签名让系统授权在重新构建后依然有效。

不带 `--install` 时只构建到 `build/Trim.app`。

发布新版本时，升高 `Resources/Info.plist` 里的版本号，在同一个提交里写好 `docs/releases/版本号.md`，推送到 main 后执行 `scripts/release.sh`。版本已发布时它什么都不做。用 Claude Code 推送时，项目钩子会自动执行这一步。

## 权限

每项权限都在第一次用到时才申请。

| 权限 | 用途 | 申请时机 |
| --- | --- | --- |
| 系统音频录制 | 按应用调节音量、均衡与突发响度保护 | 打开“应用音量与均衡”时 |
| 辅助功能 | 接管亮度键和音量键 | 打开“媒体键控制外接显示器”时 |
| 定位 | 读取 Wi‑Fi 网络名称 | 点“显示网络名称”时 |
| 蓝牙 | 读取耳机电量 | 首次读取蓝牙耳机电量时，由系统决定是否询问 |

音频只在本机实时处理，不录制也不上传。

## 诊断

```sh
Trim=/Applications/Trim.app/Contents/MacOS/Trim
$Trim --state                      # 打印正在运行的 Trim 各模块的真实状态
$Trim --snapshot out.png           # 菜单栏图标全状态图
$Trim --snapshot-panel out.png     # 面板各页面离屏渲染图
$Trim --do panel show              # 不经界面驱动正在运行的 Trim
$Trim --do page sound              # main、sound、mixer、awake、settings
$Trim --do awake display 60        # system 或 display，分钟数可省，0 为不限
$Trim --do awake off
$Trim --do brightness "Mi Monitor" 0.8
$Trim --do mute input on
```

`--do` 还支持 `mixer on`、`gain 包名 0.5`、`band 5 6`、`preset 平直`、`limiter on`、`mute output on` 和 `mute 包名 on`。

改了音频处理内核后跑 `scripts/dsp-check.sh`。改了混音引擎后跑 `scripts/mixer-check.sh`，它会以小音量播放约 20 秒测试音。

## 开发

- [`docs/mlp.md`](docs/mlp.md) 记录范围、模块定义、阶段计划、实测数据和待定决策。
- [`AGENTS.md`](AGENTS.md) 记录架构约定、代码规范和踩过的坑。

只用 SwiftPM、命令行工具和系统框架，没有第三方依赖。

提交说明用英文，遵循 [Conventional Commits](https://www.conventionalcommits.org/)。`scripts/build.sh` 会启用 `.githooks/pre-push`，推送时拒绝不符合格式的提交。

## 许可证

[MIT](LICENSE)。
