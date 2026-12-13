# HarmonyOS（OHOS fork 3.41.9）上游问题记录

本文件记录 echo 在移植过程中确认属于 **Flutter OHOS fork / 模拟器** 的问题，
不修改仓库代码即可复现，供向上游（gitcode.com/openharmony-tpc/flutter_flutter）提单。

环境：HarmonyOS Command Line Tools 26.0.0.821 / SDK API 26 / 模拟器 `HarmonyPhone`
（x86_64，HarmonyOS 7.0.0(26.0.0)）/ fork 分支 `oh-3.41.9-release`（HEAD 4496580a）。

## 1. 后台约 1 秒后回前台，Flutter 画面全黑

**现象**：任意 Flutter 应用（含 `flutter create` 空工程）按 Home 退到后台约 1 秒以上，
再从桌面/最近任务回到前台，窗口只剩状态栏、内容全黑；语义树（`uitest dumpLayout`）
仍然完整，`adb`/`hdc` 日志无异常，Dart 侧 `AppLifecycleState.resumed` 与 post-frame
回调都会触发。

**日志**：

```
GpuReclaim: Lifecycle Inactive -> Paused
GpuReclaim: Restore -> Aggressive
GpuReclaim: Sending memoryPressure via flutter/system channel
GpuReclaim: ExecuteAggressive proceeding
GpuReclaim: [Raster] GPU resources freed
GpuReclaim: [Raster] Surface torn down
GpuReclaim: Aggressive reclaim completed
... 回到前台 ...
GpuReclaim: Lifecycle Inactive -> Resumed
GpuReclaim: Restore -> Restore
GpuReclaim: ExecuteRestore - restoring foreground state
GpuReclaim: Rebuilding onscreen context
GpuReclaim: [Raster] rebuild skipped - onscreen resources already valid   <-- 关键
```

`platform_view_ohos.cpp:1221-1265` 的 restore 逻辑在 surface 已被 `Surface torn down`
之后仍判定 `onscreen resources already valid`，跳过了重建，于是继续向已销毁的 surface
提交帧。等待时间较短（< 1 秒）时不会触发 aggressive reclaim，所以表现为“偶发黑屏”。

**复现**：
```bash
flutter create --platforms ohos probe && cd probe
flutter build hap --debug --target-platform ohos-x64 --no-codesign
hdc -t 127.0.0.1:5555 install -r build/ohos/hap/entry-default-unsigned.hap
hdc -t 127.0.0.1:5555 shell aa start -b com.example.probe -a EntryAbility
# 等首帧后按 Home，等 10 秒，再点桌面图标回到应用
```

**影响**：所有 Flutter 应用从后台返回都可能黑屏，属阻断级；应用侧无法规避
（试过重建根子树、连续 `scheduleFrame`、窗口 resize、前台停长时任务，均无效）。

**可能修复方向**：`ExecuteRestore` 时如果 `onscreen_surface_released_` 为真（或
`window_ == nullptr`），强制走 `RebuildOnscreenContext` 而不是直接跳过。

**应用侧临时兜底（echo 已采用，见 `EntryAbility.ets`）**：回前台时做一次
`setWindowLayoutFullScreen(true)` → 260ms 后 `false` 的布局切换，并恢复系统栏/状态栏颜色，
强制系统重建 XComponent surface。另外把窗口底色与状态栏/导航栏颜色都设为应用深色
（`#0D0E10`），避免布局切换后底部露出系统白底。实测多次「后台 4~20s → 回前台」均能
正常出画面、进程不重启、无横竖屏旋转、无白边（早期 LANDSCAPE↔PORTRAIT 方案有可见旋转，
已弃用）。

## 2. AVSession 媒体卡不出现（已在应用侧绕过，保留记录）

**现象**：接入 `audio_service` 0.18.19（CPF-Flutter OHOS 分支）后，长时任务通知正常，
但控制中心/锁屏没有媒体卡；应用日志反复出现：

```
AudioService --> createSession err {"code":401}
AudioService --> AudioService setAVPlaybackState catch {"code":401}
```

**已排除**：单独的 ArkTS 探针调用
`avSession.createAVSession(context, 'avtest', 'audio')` 在同一个模拟器上成功；
`'video'` 类型会报 `6600101`（这也是我们给 audio_service 打补丁、强制音频书用
`audio` session 的原因）。因此 401 更像是插件侧某个调用（`setAVMetadata` /
`setAVQueueItems` / `activate`）的参数在 API 26 上不合法，需要真机或更新 fork 复测。

**结论（2026-12-13 更新）**：用 vendored `packages/audio_service` 定位到三处：
session 创建/销毁竞态（activate 时 session 已置空）、空 MediaItem 下 `setAVMetadata` 401、
activate 失败未重试。加上 epoch 防竞态 + 最小元数据 + 重试后，媒体卡已经能在模拟器出现。
因此这不是上游缺陷；仅剩 `setAVPlaybackState` 偶发 401（已用最小状态兜底）。
