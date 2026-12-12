> 模板版本: v0.0.1

<p align="center">
  <h1 align="center"> <code>audio_session</code> </h1>
</p>

本项目基于 [audio_session](https://pub.dev/packages/audio_session) 开发。

## 1. 安装与使用

### 1.1 安装方式

进入到工程目录并在 pubspec.yaml 中添加以下依赖：

<!-- tabs:start -->

#### pubspec.yaml

```yaml
---
dependencies:
  audio_session:
    git:
      url: https://gitcode.com/CPF-Flutter/flutter_audio_session.git
      # ref: 根据下方表格选择不同框架适配的TAG版本
      ref: TAG # 根据下方表格选择不同框架适配的TAG版本
```

执行命令

```bash
flutter pub get
```

> TAG 命名规则：`原库版本-ohos-版本号-betax`，不同 TAG 之间的变更详见 CHANGELOG.OpenHarmony.md。

| Flutter 框架版本  | TAG 名称                | 分支名 |
| ---------------- | ----------------------- | ---- |
| 3.7              | 0.1.18-ohos-1.0.0-beta.1 | master |
| 3.22             | 0.1.21-ohos-1.0.0-beta.1 | br_v0.1.21_ohos |
| 3.27             | 0.2.2-ohos-1.0.1 | br_v0.2.2_ohos |
| 3.35             | 0.2.2-ohos-1.0.1 | br_v0.2.2_ohos |
| 3.41             | 0.2.4-ohos-1.0.0 | br_3.41 |
| 3.44             | 0.2.4-ohos-1.0.0 | br_3.41 |

> 版本升级 / 迁移说明：
> - 跨 Flutter 框架版本升级（如 3.7 → 3.27 / 3.35）时，将 `pubspec.yaml` 中的 `ref` 更新为对应 TAG 后执行 `flutter pub get`。每个 TAG 绑定特定 OHOS Flutter SDK，版本不匹配会导致构建失败。
> - OHOS 实现的 API 在各 TAG 间保持兼容，升级时已有的 Dart 调用（`AudioSession.instance`、`OhosAudioManager()` 等）无需改动。
> - 若基于旧分支二次开发，建议基于目标分支（`br_v0.2.2_ohos`）rebase 而非 cherry-pick，以保证 `ohos/` 原生层与 Dart 代理层一致。

<!-- tabs:end -->

### 1.2 使用案例

完整可运行示例见 [example/lib/main.dart](./example/lib/main.dart)。推荐调用链为：**导入 → 获取会话 → 配置 → 激活**。

```dart
import 'package:audio_session/audio_session.dart';

// 1. 获取单例音频会话。
final session = await AudioSession.instance;

// 2. 配置会话（iOS/Android/OHOS 通用 API）。
await session.configure(const AudioSessionConfiguration.speech());

// 3. 激活会话。OHOS 底层会以请求的并发模式激活 AudioSessionStrategy。
await session.setActive(true);
```

如需使用 OHOS 专属能力，通过平台代理 `OhosAudioManager` 直接调用类型化 API：

```dart
import 'package:audio_session/src/ohos.dart';

// OHOS 专属：使用 DevicesFlags 位掩码查询音频设备。
final manager = OhosAudioManager();
final devices = await manager.getDevices(
  DevicesFlags.outputDevicesFlag | DevicesFlags.inputDevicesFlag,
);

// OHOS 专属：监听设备增删事件。
manager.setAudioDevicesAddedListener((added) {
  // added: List<OhosAudioDeviceDescriptor>
});
manager.setAudioDevicesRemovedListener((removed) {
  // removed: List<OhosAudioDeviceDescriptor>
});

// OHOS 专属：接收音频中断（会话停用）事件。
await manager.setInterruptionEventListener(OhosInterruptListernerRequest(
  audioAttributes: OhosAudioAttributes(
    streamUsage: StreamUsage.music,
    samplingRate: AudioSamplingRate.sampleRate44100,
    channels: AudioChannel.channel2,
    sampleFormat: AudioSampleFormat.sampleFormatS16LE,
    encodingType: AudioEncodingType.encodingTypePcm,
  ),
  isOnListener: true,
  onAudioFocusChanged: (reason) {
    // reason: AudioSessionDeactivatedReason
  },
));
```

## 2. 约束与限制

### 2.1 OHOS 环境配置

在 OpenHarmony / HarmonyOS 上构建并运行本插件前，请准备以下工具链。本项目的实测版本组合见 [2.2 兼容性](#22-兼容性)。

1. **DevEco Studio**：安装 DevEco Studio 并首次启动，使其下载内置 SDK（`ohpm`、`hvigor`、HarmonyOS SDK）。
2. **OHOS 命令行工具**：确保 `ohpm` 与 `hvigorw` 在 `PATH` 中（通常位于 `<DevEcoStudio>/tools/ohpm/bin` 和 `<DevEcoStudio>/tools/hvigor/bin`），可用 `ohpm -v` 验证。
3. **Flutter（OHOS 分支）**：安装支持 OHOS 的 Flutter SDK（`flutter --version` 应显示 `-ohos` 后缀，例如 `3.27.5-ohos`）。平台检测使用 `Platform.isOhos`。
4. **构建示例 HAP**：在 `example/` 目录下执行：

   ```bash
   flutter pub get
   flutter build hap --debug
   # 为保证构建确定性，可在 example/ohos/hvigor/hvigor-config.json5 中
   # 设置 execution.daemon=false 关闭 hvigor daemon
   ```

5. **安装到设备**：`hdc install <hap 路径>`，或通过 DevEco Studio 部署。

### 2.2 兼容性

在以下版本中已测试通过

1. Flutter: 3.41.10-ohos-0.0.1; SDK: 6.1.0(21); IDE: DevEco Studio: 6.1.0.830; ROM: 6.23.0.100 SP6;
2. Flutter: 3.44.9+ohos-0.0.1-canary1; SDK: 6.1.0(21); IDE: DevEco Studio 26.0.0 Beta2; ROM: 7.0.0.102 SP8;

### 2.3 平台能力限制

OHOS 公开 SDK 并未对每个 Android/iOS 音频 API 提供完全对等的能力，主要限制摘要如下，完整对照见[附录](#附录ohos-与-androidios-平台差异说明)：

- `setMicrophoneMute`：底层依赖 `ohos.permission.MANAGE_AUDIO_CONFIG`（仅系统应用可申请）。三方应用调用将返回 `UnsupportedOperation`。只读接口 `isMicrophoneMute` 仍可用。
- `setAllowedCapturePolicy` / `setMode` / 蓝牙 SCO 系列（`startBluetoothSco`、`stopBluetoothSco`、`setBluetoothScoOn`、`isBluetoothScoOn`、`isBluetoothScoAvailableOffCall`）：**公开 SDK 无对等 API**，调用为 no-op 或返回 null。
- `dispatchMediaKeyEvent` / `getProperty` / `adjustSuggestedStreamVolume`：公开 SDK 不支持，返回 `UnsupportedOperation`。
- 通信设备系列接口（`setCommunicationDevice`、`getCommunicationDevice`、`clearCommunicationDevice`、`getAvailableCommunicationDevices`）：公开 `CommunicationDeviceType` 仅 `SPEAKER`，为近似实现。
- `adjustStreamVolume` / `setStreamVolume` / `setRingerMode`：基于 `AudioManager.setVolume` / `setRingerMode` 实现；音量 flags 参数仅为签名兼容，OHOS 无 `FLAG_*` 对等项，会被忽略。
- `getSystemVolumeInDb`：Dart 侧仅传 `AudioVolumeType`，原生侧自动补齐当前音量等级与 `SPEAKER` 设备，返回四舍五入的 `int`。
- 设备描述的 `channelIndexMasks` 字段：OHOS 无此字段，编码时返回空数组。

## 3. API

> [!TIP] "Android Support/iOS Support/ohos Support"列为 yes 表示该平台支持该属性；no 则表示不支持；partially 表示部分支持。使用方法跨平台一致，ohos 效果对标 iOS 或 Android 的效果。

### OhosAudioManager 

| Name                           | Description                      | Type     | Input                                                    | Output                                    | Android Support | iOS Support | ohos Support |
| ------------------------------ | -------------------------------- | -------- | -------------------------------------------------------- | ----------------------------------------- | ------------ | ----------------- | ------------- |
| setAudioDevicesAddedListener   | 设置音频设备添加的监听器         | function | `OhosOnAudioDevicesChanged` listener                     | /                                         | no           | no          | yes          |
| setAudioDevicesRemovedListener | 设置音频设备移除的监听器         | function | `OhosOnAudioDevicesChanged` listener                     | /                                         | no           | no          | yes          |
| setInterruptionEventListener   | 设置中断事件监听器               | function | `OhosInterruptListernerRequest` listernerRequest         | /                                         | no           | no          | yes          |
| setActive                      | 设置音频会话是否激活             | function | `bool` active, {`AudioConcurrencyMode?` concurrencyMode} | `Future<bool>`                            | no           | no          | yes          |
| isVolumeUnadjustable           | 检查音量是否不可调整             | function | /                                                        | `Future<bool>`                            | no           | no          | yes          |
| getRingerMode                  | 获取铃声模式                     | function | /                                                        | `Future<AudioRingMode>`                   | no           | no          | yes          |
| getMaxVolume                   | 获取指定流类型的系统最大音量     | function | `AudioVolumeType` streamType                             | `Future<int>`                             | no           | no          | yes          |
| getMinVolume                   | 获取指定流类型的系统最小音量     | function | `AudioVolumeType` streamType                             | `Future<int>`                             | no           | no          | yes          |
| getVolume                      | 获取指定流类型的当前系统音量     | function | `AudioVolumeType` streamType                             | `Future<int>`                             | no           | no          | yes          |
| getSystemVolumeInDb            | 获取指定流类型在分贝中的系统音量 | function | `AudioVolumeType` streamType                             | `Future<int>`                             | no           | no          | yes          |
| isMute                         | 检查指定流类型是否静音           | function | `AudioVolumeType` streamType                             | `Future<bool>`                            | no           | no          | yes          |
| getDevices                     | 获取所有音频设备                 | function | `DevicesFlags` flags                                     | `Future<List<OhosAudioDeviceDescriptor>>` | no           | no          | yes          |
| setSpeakerphoneOn              | 设置扬声器是否开启               | function | `bool` enabled                                           | `Future<void>`                            | no           | no          | yes          |
| isSpeakerphoneOn               | 检查扬声器是否开启               | function | /                                                        | `Future<bool>`                            | no           | no          | yes          |
| setMicrophoneMute              | 设置麦克风是否静音               | function | `bool` enabled                                           | `Future<void>`                            | no           | no          | no（需系统权限 `MANAGE_AUDIO_CONFIG`，三方应用返回 UnsupportedOperation） |
| isMicrophoneMute               | 检查麦克风是否静音               | function | /                                                        | `Future<bool>`                            | no           | no          | yes          |
| getAudioScene                  | 获取当前音频场景                 | function | /                                                        | `Future<AudioScene>`                      | no           | no          | yes          |
| isMusicActive                  | 检查是否有音乐正在播放           | function | /                                                        | `Future<bool>`                            | no           | no          | yes          |
| setAudioParameter              | 设置音频参数                     | function | `String` parameters, `String` value                      | `Future<void>`                            | no           | no          | yes          |
| getAudioParameter              | 获取音频参数                     | function | `String` key                                             | `Future<String>`                          | no           | no          | yes          |

#### 常用查询示例

```dart
import 'package:audio_session/src/ohos.dart';

final manager = OhosAudioManager();

// 铃声模式（静音 / 震动 / 正常）。
final AudioRingMode mode = await manager.getRingerMode();

// 媒体流的音量查询。
final int current = await manager.getVolume(AudioVolumeType.media);
final int max = await manager.getMaxVolume(AudioVolumeType.media);
final int min = await manager.getMinVolume(AudioVolumeType.media);
final int db = await manager.getSystemVolumeInDb(AudioVolumeType.media);
final bool muted = await manager.isMute(AudioVolumeType.media);

// 系统音量是否固定（不可调整）。
final bool unadjustable = await manager.isVolumeUnadjustable();

// 当前音频场景与播放状态。
final AudioScene scene = await manager.getAudioScene();
final bool musicActive = await manager.isMusicActive();
```

### OhosInterruptEvent API

| Name      | Description  | Type | Input | Output | Android Support | iOS Support | ohos Support |
| --------- | ------------ | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| eventType | 中断事件类型 | enum | /     | /      | no           | no          | yes          |
| forceType | 中断强制类型 | enum | /     | /      | no           | no          | yes          |
| hintType  | 中断提示类型 | enum | /     | /      | no           | no          | yes          |

### OhosInterruptType API

| Name               | Description | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------ | ----------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| interruptTypeBegin | 开始中断    | enum | /     | /      | no           | no          | yes          |
| interruptTypeEnd   | 结束中断    | enum | /     | /      | no           | no          | yes          |

### OhosInterruptTypeExtension API

`OhosInterruptType` 上的扩展，用于枚举值与底层整数值之间的转换。

| Name  | Description                                  | Type   | Input | Output | Android Support | iOS Support | ohos Support |
| ----- | -------------------------------------------- | ------ | ----- | ------ | ------------ | ----------------- | ------------- |
| value | 获取平台整数值（`1` = 开始，`2` = 结束）      | getter | /     | `int`  | no           | no          | yes          |

### OhosInterruptForceType API

| Name           | Description | Type | Input | Output | Android Support | iOS Support | ohos Support |
| -------------- | ----------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| interruptForce | 强制中断    | enum | /     | /      | no           | no          | yes          |
| interruptShare | 共享中断    | enum | /     | /      | no           | no          | yes          |

### OhosInterruptHint API

| Name                | Description  | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------- | ------------ | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| interruptHintNone   | 无提示       | enum | /     | /      | no           | no          | yes          |
| interruptHintResume | 恢复提示     | enum | /     | /      | no           | no          | yes          |
| interruptHintPause  | 暂停提示     | enum | /     | /      | no           | no          | yes          |
| interruptHintStop   | 停止提示     | enum | /     | /      | no           | no          | yes          |
| interruptHintDuck   | 降低音量提示 | enum | /     | /      | no           | no          | yes          |
| interruptHintUnduck | 恢复音量提示 | enum | /     | /      | no           | no          | yes          |

### AudioRingMode API

| Name              | Description | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ----------------- | ----------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| ringerModeSilent  | 静音模式    | enum | /     | /      | no           | no          | yes          |
| ringerModeVibrate | 振动模式    | enum | /     | /      | no           | no          | yes          |
| ringerModeNormal  | 正常模式    | enum | /     | /      | no           | no          | yes          |

### AudioScene API

| Name                | Description  | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------- | ------------ | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| audioSceneDefault   | 默认音频场景 | enum | /     | /      | no           | no          | yes          |
| audioSceneRinging   | 铃声场景     | enum | /     | /      | no           | no          | yes          |
| audioScenePhoneCall | 电话通话场景 | enum | /     | /      | no           | no          | yes          |
| audioSceneVoiceChat | 语音聊天场景 | enum | /     | /      | no           | no          | yes          |

### AudioSessionDeactivatedReason API

| Name                     | Description        | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------------ | ------------------ | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| deactivatedLowerPriority | 因为优先级低被停用 | enum | /     | /      | no           | no          | yes          |
| deactivatedTimeout       | 超时停用           | enum | /     | /      | no           | no          | yes          |

### OhosAudioDeviceDescriptor API

| Name          | Description        | Type              | Input | Output | Android Support | iOS Support | ohos Support |
| ------------- | ------------------ | ----------------- | ----- | ------ | ------------ | ----------------- | ------------- |
| deviceRole    | 设备角色           | DeviceRole        | /     | /      | no           | no          | yes          |
| deviceType    | 设备类型           | DeviceType        | /     | /      | no           | no          | yes          |
| id            | 设备 ID            | int               | /     | /      | no           | no          | yes          |
| name          | 设备名称           | String            | /     | /      | no           | no          | yes          |
| address       | 设备地址           | String            | /     | /      | no           | no          | yes          |
| sampleRates   | 支持的采样率列表   | List<int>         | /     | /      | no           | no          | yes          |
| channelCounts | 支持的声道数列表   | List<int>         | /     | /      | no           | no          | yes          |
| channelMasks  | 支持的声道掩码列表 | List<int>         | /     | /      | no           | no          | yes          |
| displayName   | 显示名称           | String            | /     | /      | no           | no          | yes          |
| encodingTypes | 支持的编码类型     | AudioEncodingType | /     | /      | no           | no          | yes          |

### AudioEncodingType API

| Name                | Description  | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------- | ------------ | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| encodingTypeInvalid | 无效编码类型 | enum | /     | /      | no           | no          | yes          |
| encodingTypeRaw     | 原始编码类型 | enum | /     | /      | no           | no          | yes          |

### DeviceRole API

| Name         | Description | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------ | ----------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| inputDevice  | 输入设备    | enum | /     | /      | no           | no          | yes          |
| outputDevice | 输出设备    | enum | /     | /      | no           | no          | yes          |

### DeviceRoleExtension API

`DeviceRole` 上的扩展，用于将平台整数值转换回枚举（解码设备描述时使用）。

| Name    | Description                                        | Type     | Input | Output      | Android Support | iOS Support | ohos Support |
| ------- | -------------------------------------------------- | -------- | ----- | ----------- | ------------ | ----------------- | ------------- |
| getEnum | 将 `1`/`2` 转换为 `inputDevice`/`outputDevice`      | function | `int` | `DeviceRole` | no           | no          | yes          |

### DeviceType API

| Name            | Description          | Type | Input | Output | Android Support | iOS Support | ohos Support |
| --------------- | -------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| invalid         | 无效设备             | enum | /     | /      | no           | no          | yes          |
| earpiece        | 听筒                 | enum | /     | /      | no           | no          | yes          |
| speaker         | 扬声器               | enum | /     | /      | no           | no          | yes          |
| wiredHeadset    | 有线耳机             | enum | /     | /      | no           | no          | yes          |
| wiredHeadphones | 有线耳机（带麦克风） | enum | /     | /      | no           | no          | yes          |
| bluetoothSco    | 蓝牙 SCO 连接        | enum | /     | /      | no           | no          | yes          |
| bluetoothA2dp   | 蓝牙 A2DP 连接       | enum | /     | /      | no           | no          | yes          |
| mic             | 麦克风               | enum | /     | /      | no           | no          | yes          |
| usbHeadset      | USB 耳机             | enum | /     | /      | no           | no          | yes          |
| defaultDevice   | 默认设备             | enum | /     | /      | no           | no          | yes          |

### DeviceTypeExtension API

`DeviceType` 上的扩展，提供枚举值与平台整数值的双向转换（如 `speaker` = `2`、`mic` = `15`、`defaultDevice` = `1000`）。

| Name    | Description                                                | Type     | Input | Output      | Android Support | iOS Support | ohos Support |
| ------- | ---------------------------------------------------------- | -------- | ----- | ----------- | ------------ | ----------------- | ------------- |
| value   | 获取枚举对应的平台整数值                                    | getter   | /     | `int`       | no           | no          | yes          |
| getEnum | 将平台整数值转换回枚举（未知值映射为 `defaultDevice`）        | function | `int` | `DeviceType` | no           | no          | yes          |

### AudioVolumeType API

| Name           | Description | Type | Input | Output | Android Support | iOS Support | ohos Support |
| -------------- | ----------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| voiceCall      | 语音通话    | enum | /     | /      | no           | no          | yes          |
| ringTone       | 铃声        | enum | /     | /      | no           | no          | yes          |
| media          | 媒体        | enum | /     | /      | no           | no          | yes          |
| alarm          | 闹钟        | enum | /     | /      | no           | no          | yes          |
| accessibility  | 辅助功能    | enum | /     | /      | no           | no          | yes          |
| voiceAssistant | 语音助手    | enum | /     | /      | no           | no          | yes          |
| ultraSonic     | 超声波      | enum | /     | /      | no           | no          | yes          |
| all            | 所有        | enum | /     | /      | no           | no          | yes          |

### AudioVolumeTypeExtension API

`AudioVolumeType` 上的扩展，用于将枚举转换为平台整数值（如 `media` = `3`、`all` = `100`）。

| Name  | Description                  | Type   | Input | Output | Android Support | iOS Support | ohos Support |
| ----- | ---------------------------- | ------ | ----- | ------ | ------------ | ----------------- | ------------- |
| value | 获取枚举对应的平台整数值      | getter | /     | `int`  | no           | no          | yes          |

### OhosAudioAttributes API

| Name         | Description | Type              | Input | Output | Android Support | iOS Support | ohos Support |
| ------------ | ----------- | ----------------- | ----- | ------ | ------------ | ----------------- | ------------- |
| streamUsage  | 流使用      | StreamUsage       | /     | /      | no           | no          | yes          |
| samplingRate | 采样率      | AudioSamplingRate | /     | /      | no           | no          | yes          |
| channels     | 声道        | AudioChannel      | /     | /      | no           | no          | yes          |
| sampleFormat | 样本格式    | AudioSampleFormat | /     | /      | no           | no          | yes          |
| encodingType | 编码类型    | AudioEncodingType | /     | /      | no           | no          | yes          |

### StreamUsage API

| Name               | Description | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------ | ----------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| unknown            | 未知用途    | enum | /     | /      | no           | no          | yes          |
| music              | 音乐        | enum | /     | /      | no           | no          | yes          |
| voiceCommunication | 语音通信    | enum | /     | /      | no           | no          | yes          |
| voiceAssistant     | 语音助手    | enum | /     | /      | no           | no          | yes          |
| alarm              | 闹钟        | enum | /     | /      | no           | no          | yes          |
| voiceMessage       | 语音消息    | enum | /     | /      | no           | no          | yes          |
| ringTone           | 铃声        | enum | /     | /      | no           | no          | yes          |
| notification       | 通知        | enum | /     | /      | no           | no          | yes          |
| accessibility      | 辅助功能    | enum | /     | /      | no           | no          | yes          |
| movie              | 电影        | enum | /     | /      | no           | no          | yes          |
| game               | 游戏        | enum | /     | /      | no           | no          | yes          |
| audioBook          | 有声书      | enum | /     | /      | no           | no          | yes          |
| navigation         | 导航        | enum | /     | /      | no           | no          | yes          |

### OhosInterruptListernerRequest API

| Name                | Description          | Type                | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------- | -------------------- | ------------------- | ----- | ------ | ------------ | ----------------- | ------------- |
| audioAttributes     | 音频属性             | OhosAudioAttributes | /     | /      | no           | no          | yes          |
| onAudioFocusChanged | 音频焦点变化回调函数 | function            | /     | /      | no           | no          | yes          |
| isOnListener        | 是否开启监听器       | bool                | /     | /      | no           | no          | yes          |

### AudioSamplingRate API

| Name            | Description    | Type | Input | Output | Android Support | iOS Support | ohos Support |
| --------------- | -------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| sampleRate8000  | 8000Hz 采样率  | enum | /     | /      | no           | no          | yes          |
| sampleRate11025 | 11025Hz 采样率 | enum | /     | /      | no           | no          | yes          |
| sampleRate12000 | 12000Hz 采样率 | enum | /     | /      | no           | no          | yes          |
| sampleRate16000 | 16000Hz 采样率 | enum | /     | /      | no           | no          | yes          |
| sampleRate22050 | 22050Hz 采样率 | enum | /     | /      | no           | no          | yes          |
| sampleRate24000 | 24000Hz 采样率 | enum | /     | /      | no           | no          | yes          |
| sampleRate32000 | 32000Hz 采样率 | enum | /     | /      | no           | no          | yes          |
| sampleRate44100 | 44100Hz 采样率 | enum | /     | /      | no           | no          | yes          |
| sampleRate48000 | 48000Hz 采样率 | enum | /     | /      | no           | no          | yes          |
| sampleRate64000 | 64000Hz 采样率 | enum | /     | /      | no           | no          | yes          |
| sampleRate96000 | 96000Hz 采样率 | enum | /     | /      | no           | no          | yes          |

### AudioChannel API

| Name      | Description | Type | Input | Output | Android Support | iOS Support | ohos Support |
| --------- | ----------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| channel1  | 单声道      | enum | /     | /      | no           | no          | yes          |
| channel2  | 双声道      | enum | /     | /      | no           | no          | yes          |
| channel3  | 三声道      | enum | /     | /      | no           | no          | yes          |
| channel4  | 四声道      | enum | /     | /      | no           | no          | yes          |
| channel5  | 五声道      | enum | /     | /      | no           | no          | yes          |
| channel6  | 六声道      | enum | /     | /      | no           | no          | yes          |
| channel7  | 七声道      | enum | /     | /      | no           | no          | yes          |
| channel8  | 八声道      | enum | /     | /      | no           | no          | yes          |
| channel9  | 九声道      | enum | /     | /      | no           | no          | yes          |
| channel10 | 十声道      | enum | /     | /      | no           | no          | yes          |
| channel11 | 十一声道    | enum | /     | /      | no           | no          | yes          |
| channel12 | 十二声道    | enum | /     | /      | no           | no          | yes          |
| channel13 | 十三声道    | enum | /     | /      | no           | no          | yes          |
| channel14 | 十四声道    | enum | /     | /      | no           | no          | yes          |
| channel15 | 十五声道    | enum | /     | /      | no           | no          | yes          |
| channel16 | 十六声道    | enum | /     | /      | no           | no          | yes          |

### AudioSampleFormat API

| Name                | Description           | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------- | --------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| sampleFormatInvalid | 无效格式              | enum | /     | /      | no           | no          | yes          |
| sampleFormatU8      | 8 位无符号整型        | enum | /     | /      | no           | no          | yes          |
| sampleFormatS16LE   | 16 位有符号整型小端序 | enum | /     | /      | no           | no          | yes          |
| sampleFormatS24LE   | 24 位有符号整型小端序 | enum | /     | /      | no           | no          | yes          |
| sampleFormatS32LE   | 32 位有符号整型小端序 | enum | /     | /      | no           | no          | yes          |
| sampleFormatF32LE   | 32 位浮点型小端序     | enum | /     | /      | no           | no          | yes          |

### AudioConcurrencyMode API

| Name                     | Description  | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------------ | ------------ | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| concurrencyDefault       | 默认并发模式 | enum | /     | /      | no           | no          | yes          |
| concurrencyMixWithOthers | 与其它混合   | enum | /     | /      | no           | no          | yes          |
| concurrencyDuckOthers    | 让其它变弱   | enum | /     | /      | no           | no          | yes          |
| concurrencyPauseOthers   | 暂停其它     | enum | /     | /      | no           | no          | yes          |

### DevicesFlags API

`OhosAudioManager.getDevices(flags)` 使用的位掩码，用于过滤返回的音频设备。可通过下方位运算符组合使用。

| Name                       | Description                          | Type   | Input           | Output         | Android Support | iOS Support | ohos Support |
| -------------------------- | ------------------------------------ | ------ | --------------- | -------------- | ------------ | ----------------- | ------------- |
| noneDevicesFlag            | 无设备标志（值 `0`）                 | const  | /               | /              | no           | no          | yes          |
| outputDevicesFlag          | 输出设备（值 `1`）                   | const  | /               | /              | no           | no          | yes          |
| inputDevicesFlag           | 输入设备（值 `2`）                   | const  | /               | /              | no           | no          | yes          |
| allDevicesFlag             | 所有本地设备（值 `3`）               | const  | /               | /              | no           | no          | yes          |
| distributedOutputDevicesFlag | 分布式输出设备（值 `4`）           | const  | /               | /              | no           | no          | yes          |
| distributedInputDevicesFlag  | 分布式输入设备（值 `8`）           | const  | /               | /              | no           | no          | yes          |
| addDistributedDevicesFlag  | 所有分布式设备（值 `12`）            | const  | /               | /              | no           | no          | yes          |
| operator \|                | 返回两个标志的并集                   | method | `DevicesFlags`  | `DevicesFlags` | no           | no          | yes          |
| operator &                 | 返回两个标志的交集                   | method | `DevicesFlags`  | `DevicesFlags` | no           | no          | yes          |
| contains                   | 判断是否完整包含另一个标志集         | method | `DevicesFlags`  | `bool`         | no           | no          | yes          |

### InterruptMode API

OHOS 音频中断共享模式。

| Name          | Description                 | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------- | --------------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| shareMode     | 多应用共享音频焦点          | enum | /     | /      | no           | no          | yes          |
| indepentMode  | 独占音频焦点                | enum | /     | /      | no           | no          | yes          |

### OhosOnAudioFocusChanged（typedef）

OHOS 音频会话被停用（发生音频焦点变化）时触发的回调签名。

| Name                    | Description                       | Type    | Input                          | Output | Android Support | iOS Support | ohos Support |
| ----------------------- | --------------------------------- | ------- | ------------------------------ | ------ | ------------ | ----------------- | ------------- |
| OhosOnAudioFocusChanged | 音频焦点 / 中断事件监听回调       | typedef | `AudioSessionDeactivatedReason`| `void` | no           | no          | yes          |

### OhosOnAudioDevicesChanged（typedef）

OHOS 音频设备增删时触发的回调签名。

| Name                      | Description         | Type    | Input                            | Output | Android Support | iOS Support | ohos Support |
| ------------------------- | ------------------- | ------- | -------------------------------- | ------ | ------------ | ----------------- | ------------- |
| OhosOnAudioDevicesChanged | 音频设备变化监听回调 | typedef | `List<OhosAudioDeviceDescriptor>`| `void` | no           | no          | yes          |

## 4. 遗留问题

- OHOS 上对已停用的音频会话再次调用 `deactivateAudioSession` 会抛出系统错误 `6800301`；插件在 `setActive(false)` 内部已将该场景按幂等成功处理。
- Ability 配置变更（如屏幕旋转）时 engine 存活、Ability 重建；插件会自动恢复 `deviceChange` 监听及 Dart 已注册的中断监听，事件不会丢失，Dart 侧无需重新注册。
- `getCommunicationDevice` 在 OHOS 公开 SDK 无同步查询接口；当前通过 `isCommunicationDeviceActiveSync(SPEAKER)` 近似推断，仅能反映扬声器通路的激活状态。

## 5. 其他

- 鸿蒙化源码位于 `ohos/` 目录；Dart 侧 OHOS 实现位于 `lib/src/ohos.dart`。
- 欢迎通过仓库 issue 反馈问题与贡献代码。

## 6. 开源协议

本项目基于 [The MIT License (MIT)](./LICENSE) ，请自由地享受和参与开源。

## 附录：OHOS 与 Android/iOS 平台差异说明

以下差异属于鸿蒙平台能力边界或有意适配策略，接入时请注意：

| 能力 | Android / iOS | OHOS 现状 |
| --- | --- | --- |
| `getSystemVolumeInDb` | Android 需 stream/index/device 三参 | Dart OHOS API 仅传 `AudioVolumeType`；原生侧用当前音量等级 + `SPEAKER` 补齐后查询，并四舍五入为 `int` |
| `isVolumeUnadjustable` | Android `isVolumeFixed` | 对应 `VolumeGroupManager.isVolumeUnadjustable()` |
| 音频焦点 / 中断 | AudioFocus / AVAudioSession interruption | 使用 `AudioSessionManager` 的 `activateAudioSession` / `audioSessionDeactivated` |
| `channelIndexMasks` | Android 设备描述含该字段 | OHOS `AudioDeviceDescriptor` 无此字段，编码时返回空数组，避免误用 `channelMasks` |
| `adjustStreamVolume` / `adjustVolume` / `setStreamVolume` / `setRingerMode` | 有原生实现 | 已用 `AudioManager.setVolume` / `setRingerMode`（API 9 起标记废弃，仍可编译调用）实现 |
| `setCommunicationDevice` / `getCommunicationDevice` / `clearCommunicationDevice` | 有原生实现 | 公开 `CommunicationDeviceType` 仅 `SPEAKER`；通过 `setCommunicationDevice(SPEAKER, …)` / `isCommunicationDeviceActiveSync` 近似实现 |
| `setAllowedCapturePolicy` / `getAllowedCapturePolicy` / `setMode(setAudioScene)` | 有原生实现 | **公开 SDK 无对等 API**（系统能力），调用 no-op 并打日志 |
| `startBluetoothSco` / `setBluetoothScoOn` / `generateAudioSessionId` 等 | 有原生实现 | **公开 SDK 无对等 API**，调用返回 null |

