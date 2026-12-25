# Trim

自用的 macOS 菜单栏工具，把系统状态、音频与听力保护、外接屏控制合进一个图标。范围、模块定义、阶段计划和待定决策在 `docs/mlp.md`，改范围、加模块或动架构前先读它。

## 平台基线

只支持 Apple Silicon 与 macOS 26 及以上。最低版本由 `Package.swift` 的 `platforms` 和 `Info.plist` 的 `LSMinimumSystemVersion` 声明。

- 每个能力只写一条路径，用当前系统最新的 API。
- 旧系统、Intel Mac 和老旧外设的兼容属于范围外。遇到这类需求或报错，回答“范围外”并指向本节，代码里保持单一路径，没有 `#available` 分支、回退实现和设备特判。
- 系统升级替换了某个 API 时，迁到新 API 并抬高最低版本，旧路径在同一次改动里删除。
- 行为以本机实测为准，验证基线见 `docs/mlp.md` 第 1 节。

## 架构

- **单进程，一个状态项。** AppKit 外壳负责状态项、浮窗和 HUD，SwiftUI 只写面板内容。菜单栏图标由系统状态模块绘制。
- **一个目录一个模块。** `Sources/Trim/<模块>/` 自成一体，`Shell/` 负责组合。模块之间互不引用，共享的东西经 `Shell/` 传入。
- **模块形状。** 纯值类型描述状态，一个 Store 读系统并发布变化，视图和图标只读 Store。`Status/` 是样板，新模块照这个形状写。
- **模块自带权限。** 权限在模块首次开启时申请。模块关闭时释放它的引擎、监听和事件钩子。
- **声音优先。** 实时音频回调用 C 写成独立 target，回调内只做算术，参数经原子值交换。其他模块的阻塞调用各自走带超时的串行队列，任何路径都不让音频线程等待。
- **私有 API 可用。** 本项目不上架。每个私有 API 的声明和调用收在一个文件里。

## 规范

- **构建。** 只用 SwiftPM 和命令行工具。`scripts/build.sh --install` 装到 `/Applications` 并启动。
- **提交。** 提交说明用英文，遵循 Conventional Commits，形如 `fix(ddc): pair services by framebuffer name`。标题不超过 72 个字符，小写开头，结尾不加句号，与正文之间空一行。`.githooks/pre-push` 在推送时检查，`scripts/build.sh` 会启用它。
- **发布。** 升高 `Info.plist` 的 `CFBundleShortVersionString`，在同一个提交里加 `docs/releases/<版本>.md` 作发布说明，推送到 main。agent 推送 main 后，`.claude/settings.json` 的钩子会跑 `scripts/release.sh`，结果回报给 agent；人工推送后手动跑同一个脚本。版本已有 tag 时它什么都不做。它拒绝未推送的提交、非发布身份的签名证书和含本机路径的可执行文件，用本地签名打包成 zip 发到 GitHub Release。
- **依赖。** 只用系统框架。
- **验证。** 以装到本机后实际看到、听到的结果为准。图标改动用 `Trim --snapshot out.png` 出全状态图并查看。会改动系统音量或屏幕亮度的验证，结束时恢复原值并读回确认。
- **App 图标。** 由 `scripts/app-icon.swift` 用矢量逐尺寸画出并生成 `Resources/AppIcon.icns`，改图标后重跑它再提交。
- **界面文案。** 中文。
- **字体。** 界面只用 `Shell/Controls.swift` 里的 `Font.trim*` 字级，`scripts/build.sh` 发现其他写法会中止构建。
- **菜单栏表达。** 菜单栏里的项用图标表达，状态变化用同一图标的变体。唯一的文字例外是图标右侧两行上下行网速，它画在同一个状态项里，列宽固定。
- **注释。** 用命名和结构表达意图，注释只留给代码说不出的原因。
- **验证程序。** 放在 `spikes/`，结论写回 `docs/mlp.md`，对应模块落地后删除。
- **诊断。** `Trim --state` 向正在运行的 Trim 索要各模块的真实状态并打印。`Trim --snapshot-panel out.png` 把面板各状态离屏渲染成图。`Trim --do <mixer on|mixer quit-rival|gain 包名 0.5|band 5 6|preset 平直|limiter on|panel show|mute output on|mute input on|mute 包名 on|brightness 显示器名 0.8|awake system 30|awake display 0|awake off>` 不经界面驱动正在运行的混音器和面板，面板尺寸可配合 `CGWindowListCopyWindowInfo` 读回。
- **音频回归。** 改 `Sources/AudioDSP` 后跑 `scripts/dsp-check.sh`。改混音引擎或 `MixerStore` 后跑 `scripts/mixer-check.sh`，它会放约 20 秒小音量测试音，结束时恢复混音开关。

## 已踩过的坑

- Core Audio 属性监听用 `AudioObjectAddPropertyListener` 的 C 函数指针接口。Swift 闭包传给 block 接口后移除不掉。
- 菜单栏收纳属于范围外，交给 macOS 27 自带的溢出按钮。macOS 27 会整项丢弃放不下的状态项，其余项补位，所以加宽分隔项的折叠做法无效。
- 本机终端没有屏幕录制权限，`screencapture` 会失败，界面效果要请作者目视。往菜单栏放任何测试项之前，先用一句话说明它长什么样、会停留多久。
- DDC 只允许正在运行的 Trim 这一个进程访问，并且每条命令后要留 50 毫秒。两个进程同时读写会让 `IOAVServiceReadI2C` 永久阻塞在内核里，通道要拔插显示器才能恢复。时序与校验和在 `Sources/DisplayDDC/ddc.c`。
- 混音引擎的聚合设备带 `tapautostart`，`AudioDeviceStart` 返回成功后要等到有应用出声才运转。`--state` 里 `io=waiting` 且帧数为 0 是正常待命。
- 声音重叠先查有没有第二个混音器。coreaudiod 日志里 `HALS_Client::AddMuter` 的 `Current muters` 会列出同时静音一个进程的所有 Tap。
- `Timer` 和 `DispatchTime` 的时钟在休眠时停走。到某个时刻要发生的事用 `DispatchSource` 的 `wallDeadline`，或在心跳里比较 `Date()`。
- 混音引擎空闲时必须回到待命。运转中的引擎会让 coreaudiod 持有 `PreventUserIdleSystemSleep`，用 `pmset -g assertions` 确认。
- 电源断言挡不住合盖休眠，`pmset -g log` 里记作 `Clamshell Sleep`。合盖标志由 `LidSleep.swift` 写入，进程退出时内核不会清它。powerd 用同一个标志维持外接屏合盖模式，并在完整唤醒和插拔时改写它，所以开启期间每秒重写，结束时按电源和外接屏交还。`AppleClamshellCausesSleep` 只在插拔和开合盖时刷新，核对写入看 `/usr/bin/log stream --predicate 'eventMessage CONTAINS "setClamShellSleepDisable"'`。
- 音频进程对象的 `IsRunningOutput` 不发属性变更通知，由 `MixerStore` 的每秒心跳读取。
- 私有聚合设备对创建它的进程自己可见，列输出设备时按 `MixerEngine.deviceUIDPrefix` 排除。私有 Tap 对其他进程不可见，外部读 `kAudioHardwarePropertyTapList` 得到 0。
- 命令行工具链没有 SwiftUI 宏插件，`@State` 编译失败。视图局部状态用 `@StateObject`、`@GestureState` 或 `@AppStorage`。
- zsh 里 `log` 是内建命令，查系统日志写 `/usr/bin/log`。
- SF Symbols 的可变值图标放在 `clipShape` 内部时离屏渲染不出来，要放在裁剪之外的 `overlay` 里。
