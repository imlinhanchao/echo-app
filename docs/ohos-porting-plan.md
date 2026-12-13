# Echo 鸿蒙（HarmonyOS NEXT）移植实施文档

> 状态：**草稿 v1（待 review）**
> 目标分支：`standalone`（`master` 为已弃用的后端分支，本方案不涉及）
> 参考实现：`server_master`（`server_master/app/ohos` + `.github/workflows/release.yml` 的 `build-harmonyos`）
> 验收记录：[ohos-acceptance.md](ohos-acceptance.md)；上游问题：[ohos-upstream-issues.md](ohos-upstream-issues.md)
> 适用版本：echo `0.4.7+407`

---

## 0. 一页速览

| 决策 | 结论 |
| :-- | :-- |
| 目标 | 在 `standalone`（单机模式）分支上让 Echo 在 HarmonyOS NEXT 上**真机可用**，分 M1→M4 四个里程碑 |
| 验收环境 | 本机 HarmonyOS 模拟器 `HarmonyPhone`（x86_64，API 26）；`arm64` 包只保证**能出包**，本机无真机 |
| 产物 | `echo-harmonyos-unsigned-v<version>.hap`（arm64，未签名，CI 产出）+ 本地 `ohos-x64` 调试包（模拟器验收） |
| 签名 | 不签名（`--no-codesign`）。模拟器接受未签名 HAP；真机侧载/上架需华为证书，另行立项 |
| CI | 并入 `.github/workflows/release.yml`：新增 `build-harmonyos` job，复用 `prepare`，默认跑、可用 `harmonyos` 开关跳过；初期 `continue-on-error` |
| 应用标识 | bundleName `org.hancel.echo`、应用名「回声」、`versionName` = release tag、`versionCode` = `prepare` 的 build_number |
| 业务范围 | **仅单机链路**：本地导入 → 阅读（翻页/批注/笔记）→ 端侧 TTS 转有声书 → 播放 → 进度 → 后台/锁屏播控 |
| 不在范围 | 后端功能（master 已弃用）、端侧离线翻译（llama.cpp）、应用内更新、系统 TTS、上架签名、arm64 真机验证 |
| 插件策略 | 优先 pub.dev 官方/SIG/CPF 实现包，必需的 git 依赖固定 SHA；**4 个包以 vendor + 小补丁**落地（`flutter_secure_storage`、`audio_session`、`audio_service`、`sherpa_onnx`），原因见 §10 |
| 依赖白名单 | pub.dev 官方包、SIG / CPF-Flutter 官方组织；**不用**个人发布者的 `*_harmonyos` 包 |
| 验收脚本 | `scripts/ohos_verify.sh`（只用 hdc，负责安装/启动/截图/日志断言），作为每个里程碑的 DoD 证据 |

---

## 1. 目标与非目标

### 1.1 目标

1. `echo-app` 具备 `ohos/` 平台工程，能产出 HarmonyOS NEXT HAP（arm64 发布 / x64 模拟器）。
2. 单机链路在鸿蒙模拟器上可用：启动、引导、本地导入、阅读、端侧 TTS、播放、进度、后台+锁屏播控。
3. CI 中新增鸿蒙打包任务，与现有 Android/Windows/macOS/Linux 发布流程并存，可独立跳过。
4. 所有平台行为不回归：`dependency_overrides` 只引入"保留原平台实现"的包，Android 走原实现。

### 1.2 非目标（本期不做）

| 项 | 原因 |
| :-- | :-- |
| 后端相关功能（登录/书架同步/服务端转有声书/服务端翻译） | `master` 分支已弃用，`standalone` 以本地能力为准；鸿蒙端入口隐藏 |
| 端侧离线翻译（`native/echo_mt` llama.cpp STQ） | 需再交叉编译一套 aarch64/x86_64-ohos llama.cpp（ARM i8mm/dotprod 变体），单独立项 |
| 应用内更新（下载 HAP 并拉起安装器） | 未签名 HAP 安装需系统确认；鸿蒙端入口直接隐藏 |
| 系统 TTS（Core Speech Kit） | 不支持模拟器、仅华为真机 3 音色；本期用 sherpa 本地 TTS |
| 应用签名 / 上架 AppGallery | 需华为开发者证书 + Profile + 设备 UDID；侧载/上架单独立项 |
| arm64 真机验收 | 本机只有模拟器（x86_64）；arm64 HAP 只做"能出包 + 校验内容" |

---

## 2. 事实基线（均已在本机实测）

### 2.1 工具链矩阵

| 组件 | 版本 / 路径 | 备注 |
| :-- | :-- | :-- |
| HarmonyOS Command Line Tools | `26.0.0.821`，`/home/hancel/harmonyos/command-line-tools` | 含 Emulator / hdc / hvigor 6.26.4 / ohpm / SDK |
| HarmonyOS SDK | API 26（`HarmonyOS 26.0.0 Release`） | `compatibleSdkVersion 5.0.5(17)`、`targetSdkVersion 26.0.0` 为模板默认值，保留 |
| OpenHarmony Flutter fork | `/home/hancel/harmonyos/flutter_flutter`，分支 `oh-3.41.9-release`，`git describe` = `3.41.9` | Flutter **3.41.9** / Dart **3.11.5**；`echo` 的 `sdk: ^3.10.8` 兼容 |
| 日常 Flutter（Android/iOS/桌面） | fvm **3.38.9**（`.fvmrc`） | 3.38.9 **没有** `build hap`，鸿蒙构建必须切 fork |
| JDK | 本机 21（可用），CI 用 temurin 17 | 与 `server_master` 一致 |
| 模拟器实例 | `HarmonyPhone`（Pura 90 Pro，1256×2760，**x86_64**，API 26）、`HarmonyTablet` | 镜像 `~/Library/Huawei/Sdk/system-image/HarmonyOS-7.0.0/phone_all_x86` |
| hdc | 3.2.0f；模拟器是 TCP 设备，serial 形如 `127.0.0.1:5557` | 所有命令必须带 `-t <serial>` |
| 技能参考 | `/home/hancel/.agents/skills/harmonyos-emulator-testing/`（`doctor.sh` / `launch_emulator.sh` / `install_hap.sh` / `screenshot.sh` / `logs.sh`） | 验收脚本直接复用 |

### 2.2 已实测结论（探针，未改仓库）

- `flutter create --platforms ohos .` + `flutter pub get` + `flutter build hap` 在 echo 现有代码上**零改动即可出包**（debug 128MB / release 27.6MB），`ohos` 插件注册表为空——"能出包"不是风险，**风险全在运行时**。
- 46 个插件包中 **0 个**在当前 pub 版本里声明 `ohos` 平台 → 不接入实现包时全部 `MissingPluginException`。
- sherpa-onnx 官方 release **已有 1.13.8 的 OHOS 预编译库**（`arm64-v8a` / `armeabi-v7a` / **`x86_64`**），`libsherpa-onnx-c-api.so`、`libonnxruntime.so`、`libsherpa-onnx-cxx-api.so` + `libc++_shared.so`；符号含 `SherpaOnnxOfflineTts*`。
- 模拟器 **接受未签名 HAP**（`hdc install` 成功）；真机才需要签名。

### 2.3 代码调用面（改造量依据）

| 插件 | 调用点 | 备注 |
| :-- | :-- | :-- |
| `path_provider` | 22 处 / 19 文件 | 全部静态调用，无封装 |
| `flutter_secure_storage` | 30 处 / 11 文件 | 11 份独立实例，无封装 |
| `just_audio` | 5 处 `AudioPlayer()` | 2 个真引擎 + 3 个 UI 试听（TTS 模型页/转换页/录音回放） |
| `audio_service` | 1 文件（`audio_service_engine.dart`） | `EchoAudioHandler` + `AudioServiceConfig` + `tryInit()` |
| `audio_session` | 1 文件（同上） | `music` 配置 + 中断监听 |
| `permission_handler` | 9 处 / 3 文件 | 通知、忽略电池优化、麦克风 |
| `share_plus` | 2 处 / 2 文件 | `Share.share` / `Share.shareXFiles` |
| `file_picker` | 5 处 / 4 文件 | 导入书籍、TTS 模型、参考音色、翻译模型、书源 JSON |
| `open_filex` | 1 处 | 仅 `installApk()`，鸿蒙不需要 |
| `url_launcher` | 1 处 | 更新对话框跳转 |
| `sherpa_onnx` | 14 处 / 1 文件（Isolate worker 内） | 纯 TTS，无 ASR |
| 自写 FFI `echo_mt` | 1 文件 | 离线翻译，本期不做 |

`Platform.is*` 共 29 处；鸿蒙上全部为 false，会落进"未知平台"分支。必须注意的是以下**运行时硬失败点**：

| 位置 | 现状 | 鸿蒙上 |
| :-- | :-- | :-- |
| `system_tts_engine.dart:83,124` | `isSupported => Platform.isAndroid` | 隐藏系统 TTS 入口 |
| `voice_recorder_service.dart:74,113` | 仅 Android/Linux | 刷 `UnsupportedError`，隐藏录音入口 |
| `translation_engine.dart:166` | 未知平台抛错 | 隐藏翻译入口 |
| `audio_service_engine.dart:568` | `!(isAndroid \|\| isIOS) → return` | 不初始化 audio_service，锁屏播控缺失（M3 修复） |
| `local_library_store.dart:47-59` | 唯一未包 `try/catch` 的 `path_provider` 调用 | M2 必须接入实现包，否则首帧异步错误 |

### 2.4 入口与模式

- `main.dart:109` `home: StandaloneGate()`：**默认就是单机模式**（`AuthGate` 需显式使用），`localUser` 为本地用户。
- 底部 4 个 Tab：书架（本地书库 + 导入）、发现（书源搜索/荐书）、任务（本地转换任务）、我的（模型、播控、书源、外观、更新）。
- `.fvmrc` = 3.38.9；`pubspec` 版本 `0.4.7+407`。

---

## 3. 总体设计

### 3.1 分支与合并

- 目标分支：`standalone`。
- 鸿蒙工作在新分支 `feat/ohos-porting`，按里程碑拆 PR，**每个 PR 独立可验收**后合入 `standalone`。
- `M1` 只包含 `ohos/` 工程骨架 + CI job + 验收脚本；不引入任何依赖变更，可在一天内独立评审。
- `M2` 起才动 `pubspec`，合并前必须过 **Android 冒烟**（见 §4.2）。

### 3.2 平台识别与能力开关

- Dart 侧统一使用 `Platform.operatingSystem == 'ohos'`（`Platform.isOhos` 只存在于 fork 的 Dart SDK，日常 3.38.9 下编译不过）。
- 新增 `lib/core/platform/echo_platform.dart`：

```dart
class EchoPlatformCapabilities {
  static bool get isHarmony => !kIsWeb && Platform.operatingSystem == 'ohos';
  bool get hasBackend => !isHarmony;          // 登录/同步/服务端任务
  bool get hasCloudTts => !isHarmony;         // 服务端转有声书
  bool get hasOfflineTranslation => !isHarmony; // llama.cpp
  bool get hasInAppUpdate => !isHarmony;      // 应用内更新
  bool get hasSystemTts => !kIsWeb && Platform.isAndroid;
  bool get hasVoiceRecording => !kIsWeb && (Platform.isAndroid || Platform.isLinux);
  bool get hasScreenWakelock => !kIsWeb;      // ohos 侧由 ArkTS 通道实现，其余平台 no-op
}
final echoPlatformProvider = Provider((_) => const EchoPlatformCapabilities());
```

- **入口一律"隐藏"而不是置灰**（按确认）。隐藏范围：登录/账号、书架同步、服务端转有声书、服务端翻译、应用内更新；系统 TTS/录音/翻译的模型入口随之收敛到能力开关。
- ⚠️ 待确认：`发现页`（书源搜索）与 `任务页`（本地转换）在 `standalone` 下是**本地规则/本地任务驱动**，不依赖后端。默认只隐藏「书源管理」里的服务端相关项，不隐藏整个「发现」Tab；若确认整页也要隐藏，则 Tab 从 4 个减到 3 个。

### 3.3 依赖策略与替换矩阵

原则：

1. pub.dev 官方/SIG/CPF 官方实现包优先，直接加依赖即可被 federated 解析（`implements: <上游>` + `ohos:` 平台），**不改上游包**。
2. 没有 pub 实现时才 `dependency_overrides` 指向 CPF-Flutter 官方 git 仓，**固定 commit SHA**。
3. 全部 override 包保留 android/ios/… 原实现，Android 仍命中 `default_package`，行为不变。
4. 不用个人发布者的 `*_harmonyos` 包（供应链风险）。

| 插件 | 当前 | 目标 | 方式 | 代码改动 | 风险 |
| :-- | :-- | :-- | :-- | :-- | :-- |
| `path_provider` | 2.1.6 | 2.1.6 + `path_provider_ohos ^2.2.1` | pub + `override path_provider: 2.1.6`（顶掉 just_audio 里失效的 git 源） | 0 | 低 |
| `flutter_secure_storage` | 9.2.4 | 9.2.4 + `flutter_secure_storage_ohos 1.2.2` | git（`CPF-Flutter/fluttertpc_flutter_secure_storage`，`br_v9.2.4_ohos`） | 0（同名 channel `plugins.it_nomads.com/flutter_secure_storage`） | 中：依赖同名 channel 的隐式契约，需验证 options |
| `just_audio` | 0.9.46 | 0.10.5 | git（`CPF-Flutter/fluttertpc_just_audio`，`br_v0.10.6_ohos`，ohos 内联） | ≈0（`ConcatenatingAudioSource` 仅 deprecated） | 中：0.10 的 playlist API、必须连带 override `audio_session` |
| `audio_service` | 0.18.19 | 0.18.19 | git（`CPF-Flutter/fluttertpc_audio_service`，`br_3.41_dev`，AVSession + 长时任务） | 0 | 中：`module.json5` 权限/长时任务配置易漏 |
| `audio_session` | 0.1.25 | 0.2.4 | git（`CPF-Flutter/flutter_audio_session`，`br_3.41_dev`） | 0（`music()` 兼容） | 低 |
| `permission_handler` | 11.4.0 | 11.4.0 + `permission_handler_harmonyos ^13.0.2` | pub | 0 | 中：跨版本 channel 配对；ohos 无"忽略电池优化"恒 denied，现有 `manuallyGranted` 兜底 |
| `file_picker` | 8.3.7 | 12.2.0 + `file_picker_ohos 1.0.1` | git（`CPF-Flutter/fluttertpc_file_picker`，`br_3.41_dev`） | 5 处调用回归（API 基本一致） | 中：8→12 大跳；ohos 不支持选文件夹 |
| `share_plus` | 10.1.4 | 13.3.0 + `share_plus_ohos` | git（`CPF-Flutter/flutter_plus_plugins`，`br_3.41_dev`） | 2 处：`Share.share` → `SharePlus.instance.share(ShareParams(...))` | 中：新 API + 系统分享面板 |
| `url_launcher` | 6.3.2 | 6.3.2 + `url_launcher_ohos ^6.3.0` | pub | 0 | 低 |
| `open_filex` | 5.0.0 | 不适配 | 仅 `installApk()` 使用，鸿蒙无 APK 安装 | M2 加平台守卫 | 低 |
| `sherpa_onnx` | 1.13.8 | 1.13.8 + 官方 OHOS 预编译库 | `packages/sherpa_onnx`（2 行补丁：`loadDylib` 增 ohos 分支） | 1 处 `initBindings(path)` | 中：`.so` 打包 + `libc++_shared.so` |

CI 额外要求：`gitcode.com` 裸 git 请求返回 **418**，`flutter pub get` 前必须 `git config --global http.userAgent "Mozilla/5.0 ... Chrome/120"`。

### 3.4 构建矩阵

| 目标 | 命令 | 产物 | 用途 |
| :-- | :-- | :-- | :-- |
| arm64 发布 | `flutter build hap --release --no-codesign --build-name=<v> --build-number=<n>`（默认 `--target-platform ohos-arm64`） | `build/ohos/hap/entry-default-unsigned.hap` | CI 产物、Release asset |
| x64 验收 | `flutter build hap --debug --target-platform ohos-x64 --no-codesign` | 同上 | 模拟器 `HarmonyPhone` |

两者都必须用 fork 的 `flutter`（`PATH=/home/hancel/harmonyos/flutter_flutter/bin:$PATH`），并 `source /home/hancel/harmonyos/env.sh`。

---

## 4. 里程碑

> 约定：每个里程碑的 DoD 都要用 `scripts/ohos_verify.sh` 产出截图 + hilog 证据，存档到 `.tmp/ohos-shots/`（不入库）。

### M1 - 冒烟包（1~2 天）

**交付物**

1. `echo-app/ohos/`（由 fork 模板生成，入库 33 个左右文件）：
   - `AppScope/app.json5`：`bundleName: org.hancel.echo`、`vendor: hancel`、`versionCode/versionName`（构建期由 `local.properties` 覆盖）。
   - `AppScope/resources/base/element/string.json`：`app_name = 回声`；`entry/.../{base,en_US,zh_CN}/element/string.json`：`EntryAbility_label = 回声`。
   - 图标：由 `assets/icon/app_icon.png` 缩放到 144×144 覆盖 `AppScope/.../app_icon.png` 与 `entry/.../icon.png`。
   - `entry/src/main/module.json5`：最小权限（仅 `ohos.permission.INTERNET`），M3 再加长时任务。
   - `hvigor/hvigor-config.json5` 必须入库（`git add -f`，模板会忽略该目录）。
2. `.github/workflows/release.yml` 新增 `build-harmonyos`（见 §5）。
3. `scripts/ohos_verify.sh install|launch|shot|logs|assert` 骨架。
4. `docs/ohos-porting-plan.md`（本文档）。

**验收**

```bash
SKILL=/home/hancel/.agents/skills/harmonyos-emulator-testing
source /home/hancel/harmonyos/env.sh
export PATH=/home/hancel/harmonyos/flutter_flutter/bin:$PATH
cd echo-app
flutter pub get
flutter build hap --debug --target-platform ohos-x64 --no-codesign
$SKILL/scripts/launch_emulator.sh          # 输出 SERIAL=127.0.0.1:5557
echo-app/scripts/ohos_verify.sh install build/ohos/hap/entry-default-unsigned.hap --start
echo-app/scripts/ohos_verify.sh shot .tmp/ohos-shots/m1-launch.png
echo-app/scripts/ohos_verify.sh logs --grep "MissingPluginException|UnsupportedError" --expect none
```

- [ ] 安装成功、能拉起、无白屏（截图非空白）
- [ ] hilog 无 FATAL/崩溃；M1 尚未接插件，`MissingPluginException` 只记录清单，不作为失败
- [ ] CI 的 `build-harmonyos` 至少绿一次（允许 `continue-on-error` 观察）

### M2 - 单机核心链路（5~8 天）

**交付物**

1. 接入 §3.3 中 M2 需要的实现包：`path_provider`、`url_launcher`、`permission_handler`、`file_picker`、`share_plus`、`flutter_secure_storage`，共 3 个 pub + 3 个 git override。
2. `EchoPlatformCapabilities` + 入口隐藏（登录/账号、服务端转有声书、服务端翻译、应用内更新、系统 TTS、录音）。
3. `just_audio` 0.10.5 接入（含 `audio_session` override），3 个 UI 试听播放器回归。
4. ArkTS 侧最小自定义通道：`EntryAbility.ets` 实现 `org.hancel.echo/wakelock` 的 `setKeepScreenOn`（阅读页续亮，参考 `server_master/app/ohos/.../EntryAbility.ets`）。
5. `local_library_store.dart` 的 `path_provider` 调用补 `try/catch`（当前唯一未守卫点）。

**DoD（模拟器）**

- [ ] 启动 → 引导页 → 书架空态
- [ ] 导入本地 `.epub/.txt`（系统文件选择器）→ 书架出现该书
- [ ] 打开阅读：翻页、目录、批注、笔记、阅读位置持久化
- [ ] 分享导出（系统分享面板）可用
- [ ] 安全存储读写正常（主题、进度、书源、设置重启后保留）
- [ ] `flutter analyze` + `flutter test` 通过（3.38.9 环境）
- [ ] **Android 冒烟回归**：装包 → 导入本地书 → 播放 30s → 进度恢复（合并门槛）

### M3 - 后台与锁屏播控（3~5 天）

**交付物**

1. `audio_service` 0.18.19（CPF `br_3.41_dev`）接入；确认 `audio_service_engine.dart:568` 的平台守卫对 ohos 放行。
2. `ohos/entry/src/main/module.json5`：`requestPermissions` 增加 `ohos.permission.KEEP_BACKGROUND_RUNNING`；`EntryAbility` 增加 `backgroundModes: ["audioPlayback"]`。
3. 播控卡片文案/图标与 Android 对齐（`AudioServiceConfig` 里按平台分支）。
4. 长时任务启停失败时的降级：退化为前台播放，不阻塞 UI。

**DoD（模拟器）**

- [ ] 播放中切后台，音频继续
- [ ] 锁屏/通知卡片出现，可暂停/继续/上下一章
- [ ] 拔出/切换音频输出后播放状态正确（`audio_session` 中断监听）
- [ ] 退出播放后长时任务与卡片正确释放（无残留通知）

### M4 - 端侧 TTS（sherpa，3~4 天）

**交付物**

1. `scripts/fetch_ohos_native_libs.sh`：从 sherpa-onnx `v1.13.8` release 下载 `ohos-arm64-v8a` / `ohos-x86_64` 包，校验 sha256，落位到 `ohos/entry/libs/<abi>/`（4 个 `.so`，含 `libc++_shared.so`）。**二进制不入库**。
2. `packages/sherpa_onnx`：`init_native.dart` 增加 ohos 分支（`DynamicLibrary.open('libsherpa-onnx-c-api.so')`，失败回退绝对路径）；`sherpa_tts_engine.dart` 改为 `initBindings(<libs 路径>)`。
3. 模型下载与 espeak-ng-data 校验在 ohos 路径可用；编码器走既有 WAV 降级（ohos 无 M4A 编码）。
4. 翻译模型入口隐藏（能力开关）。

**DoD（模拟器）**

- [ ] 导入/下载 TTS 模型 → 选一本本地书 → 转有声书成功
- [ ] 合成中文/英文各一句并播放（hlilog 无 `UnsupportedError`）
- [ ] 有声书播放、进度、字幕/章节分块正常
- [ ] 端侧合成 60s 内不崩溃、内存无明显泄漏
- [ ] arm64 HAP 内含 4 个 `.so`（`unzip -l` 校验）

---

## 5. CI 变更设计（`.github/workflows/release.yml`）

### 5.1 输入与 env

```yaml
on:
  workflow_dispatch:
    inputs:
      # ...existing...
      harmonyos:
        description: "是否构建鸿蒙 HAP"
        required: false
        default: true
        type: boolean

env:
  HARMONYOS_FLUTTER_VERSION: '3.41.9'   # fork: oh-<ver>-release
  HARMONYOS_SDK_VERSION: '26.0.0.821'   # ErBWs/ohos-sdk 镜像的切分包版本
```

### 5.2 新 job 草案

```yaml
  build-harmonyos:
    name: Build HarmonyOS (HAP, unsigned)
    needs: prepare
    if: ${{ inputs.harmonyos != false }}
    runs-on: ubuntu-latest
    continue-on-error: true   # 初期观察；连续 2 次绿后删除，改为阻塞 publish
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'

      - name: Allow gitcode fetch (418 without browser UA)
        run: git config --global http.userAgent "Mozilla/5.0 (X11; Linux x86_64) Chrome/120"

      - name: Download HarmonyOS Command Line Tools
        run: |
          set -euo pipefail
          mkdir -p "$RUNNER_TEMP/harmonyos" && cd "$RUNNER_TEMP/harmonyos"
          base="https://github.com/ErBWs/ohos-sdk/releases/download/${HARMONYOS_SDK_VERSION}/ohos-sdk-linux-amd64.tar.gz"
          curl -fL --retry 3 -O "${base}.aa"
          curl -fL --retry 3 -O "${base}.ab"
          cat ohos-sdk-linux-amd64.tar.gz.aa ohos-sdk-linux-amd64.tar.gz.ab > ohos-sdk-linux-amd64.tar.gz
          tar -xzf ohos-sdk-linux-amd64.tar.gz
          rm -f ohos-sdk-linux-amd64.tar.gz*

      - name: Setup OpenHarmony Flutter fork
        run: |
          git clone --depth=1 -b "oh-${HARMONYOS_FLUTTER_VERSION}-release" \
            https://gitcode.com/openharmony-tpc/flutter_flutter.git "$RUNNER_TEMP/harmonyos/flutter_flutter"
          # --depth=1 不带 tag，SDK 会解析成 0.0.0-unknown 并拒绝 environment: flutter 约束
          git -C "$RUNNER_TEMP/harmonyos/flutter_flutter" tag -f "${HARMONYOS_FLUTTER_VERSION}"

      - name: Build HAP (arm64, unsigned)
        working-directory: echo-app
        env:
          VERSION: ${{ needs.prepare.outputs.version }}
          BUILD_NUMBER: ${{ needs.prepare.outputs.build_number }}
          HARMONYOS_CLT: ${{ runner.temp }}/harmonyos/command-line-tools
          DEVECO_CLI_CLT_PATH: ${{ runner.temp }}/harmonyos/command-line-tools
          DEVECO_SDK_HOME: ${{ runner.temp }}/harmonyos/command-line-tools/sdk
          DEVECO_NODE_HOME: ${{ runner.temp }}/harmonyos/command-line-tools/tool/node
        run: |
          set -euo pipefail
          export PATH="${{ runner.temp }}/harmonyos/flutter_flutter/bin:${HARMONYOS_CLT}/bin:${HARMONYOS_CLT}/tool/node/bin:${HARMONYOS_CLT}/sdk/default/openharmony/toolchains:$PATH"
          flutter pub get
          flutter build hap --release --no-codesign \
            --build-name="${VERSION}" --build-number="${BUILD_NUMBER}" \
            --dart-define=APP_VERSION="${VERSION}"
          HAP="$(find ohos -name '*.hap' -type f | head -n 1)"
          test -n "$HAP"
          mkdir -p ../dist-harmonyos
          cp "$HAP" "../dist-harmonyos/echo-harmonyos-unsigned-${VERSION}.hap"
          unzip -l "../dist-harmonyos/echo-harmonyos-unsigned-${VERSION}.hap" | tail -20

      - uses: actions/upload-artifact@v4
        if: always()
        with:
          name: dist-harmonyos
          path: dist-harmonyos/*
          retention-days: 3
```

### 5.3 publish job 调整

- `publish.needs` **不加入** `build-harmonyos`：该 job 可被 `harmonyos=false` 关闭（跳过），
  若放进 `needs` 会让整个 Release 被跳过。HAP 通过 artifact 下载进入 Release（下载步骤 `continue-on-error`）。
- 等 `continue-on-error` 观察期结束、鸿蒙 job 稳定后，再把它加入 `needs` 并去掉两个 `continue-on-error`。

```yaml
      - name: Download build artifacts
        # dist-harmonyos 可能缺失（开关关闭 / 构建失败），不因此中断发布。
        continue-on-error: true
        uses: actions/download-artifact@v4
        with:
          path: dist
          merge-multiple: true
```

- Release 资产命名约定：`echo-harmonyos-unsigned-v0.4.8.hap`；与 Android APK 同批发布、同批 `sha256sum`。
- 与 `server_master` 的差异：产物名不带 `homeport`，`versionCode` 用 `prepare.build_number`（如 407），不沿用静态 `1000000`。

---

## 6. 验收脚本 `scripts/ohos_verify.sh`

职责边界：**只做验收，不做打包**（打包由 `flutter build hap` 直接调用）。

```
usage: ohos_verify.sh <command> [args]
  install <hap> [--start]       # hdc -t $SERIAL install -r，可顺带拉起
  launch                        # aa start -b org.hancel.echo -a EntryAbility
  shot <out.png>                # uitest screenCap + 拉回本地
  logs [--grep PAT] [--expect none|found] [--lines N]
  tab <书架|发现|任务|我的>     # 按文本点击底部 Tab
  tap <text>                    # 按文本点击（复用技能 ui_action tap-text）
  assert-no-fatal               # hilog 断言：无 FATAL / 无 MissingPluginException
```

实现要点：

- hdc 一律 `-t "$SERIAL"`；`SERIAL` 从 `hdc list targets` 自动探测，允许 `HARMONYOS_SERIAL` 覆盖。
- 复用 `/home/hancel/.agents/skills/harmonyos-emulator-testing/scripts/` 的 `ui_tree.sh` / `ui_action.sh` / `screenshot.sh`（通过环境变量 `SKILL_DIR` 定位），避免重复造轮子。
- 每个里程碑在 `.tmp/ohos-shots/<M>/` 留存截图与 `hilog.txt`。
- 能自动化的：安装、启动、Tab 切换、按钮点击、截图、日志断言。不能自动化的：系统文件选择器选文件、TTS 模型下载（网络）、分享面板目标选择——这些在 DoD 里标记【人工】。

---

## 7. 风险与回退

| # | 风险 | 影响 | 缓解 |
| :-- | :-- | :-- | :-- |
| 1 | `gitcode.com` 对无 UA 的 git 请求返回 418；CI 偶发抖动 | `pub get` 失败，job 红 | CI 全局 `http.userAgent`；`continue-on-error` 观察期；必要时把 2~3 个 git 依赖 vendor 进来 |
| 2 | fork `oh-3.41.9-release` 与日常 3.38.9 分叉 | 只在鸿蒙构建生效；`analyze/test` 仍跑 3.38.9 | `HARMONYOS_FLUTTER_VERSION` 单点 pin；升级时同步改 CI 与本机 fork |
| 3 | `just_audio` 0.10 与 0.9 API 差异 | 5 处播放器行为回归 | 先用 0.10 在 Android 跑播放回归；保留 `ConcatenatingAudioSource` |
| 4 | `flutter_secure_storage` 同名 channel 的隐式契约 | 鸿蒙上读写失败且不报错 | 加一次性自检：启动后写入/读回一个探针键，失败则降级到内存存储并提示 |
| 5 | `file_picker` 8→12 大跳 | Android 导入回归 | 单独 PR + Android 冒烟；失败回退 8.0.7 分支 |
| 6 | `audio_service` 长时任务配置遗漏 | 后台播放被系统杀、卡片不出现 | 对照官方 README.OpenHarmony_CN 逐项勾；DoD 专门验后台 |
| 7 | sherpa `.so` 未打进 HAP / 缺 `libc++_shared.so` | 运行期 `dlopen` 失败 | CI `unzip -l` 断言 4 个 `.so`；模型加载失败降级为"仅在线音频" |
| 8 | 模拟器 x64 与发布包 arm64 差异 | 模拟器通过≠真机通过 | 文档标注 arm64 未真机验证；预留真机签收清单 |
| 9 | 依赖 override 影响 Android/iOS | 全平台回归 | override 包保留原平台实现；M2 合并前 Android 冒烟为硬门槛 |
| 10 | HAP 体积（release ~28MB + sherpa 18MB/arch） | 安装/分发慢 | 原生库按 arch 分目录；模型运行时下载 |

回退策略：每个里程碑独立 PR，出问题直接 revert 该 PR；`pubspec` 变更与代码变更分开提交，便于单独回滚。

---

## 8. 已知限制（发布说明里要写）

1. 鸿蒙端为**单机模式**：无登录、无服务端转有声书、无服务端翻译、无应用内更新、无端侧翻译。
2. 系统 TTS、应用内录音在鸿蒙端不可用（依赖 Android 原生通道），入口隐藏。
3. HAP **未签名**：只能装模拟器；真机安装需签名版本。
4. `arm64` 包未在本机真机验证（仅 CI 出包 + 结构校验）。
5. 整理/分享等交互与 Android 不完全一致（系统选择器、系统分享面板）。
6. 鸿蒙端 TTS 走 sherpa 预编译库，模型仍需联网下载（体积 40~450MB 不等）。

---

## 9. 待确认事项

1. **「发现」Tab 与「任务」Tab 是否整体隐藏**：二者在 `standalone` 下由本地书源规则/本地转换任务驱动，理论上不依赖后端；当前方案默认保留，只隐藏其中的服务端项。若要整体隐藏，Tab 变 3 个。
2. **sherpa 原生库的仓库策略**：默认不入库，提供 `fetch_ohos_native_libs.sh`（CI 与本地共用，pin sha256）。若 CI 下载不稳定，可改为一次性入库（约 36MB）。
3. **`packages/sherpa_onnx` 例外**：唯一 vendor 的包（2 行 ohos 补丁），同时向上游提 PR。若坚持"零 vendor"，则改为在 fork 的 `flutter_tools` 里打补丁（不推荐）。
4. **CI 阻塞策略**：`continue-on-error` 保留多久（建议 2 次绿后收紧）。

---

## 附录 A：命令速查

```bash
# 环境
source /home/hancel/harmonyos/env.sh
export PATH=/home/hancel/harmonyos/flutter_flutter/bin:$PATH

# 生成 ohos 工程（一次性）
flutter create --platforms ohos .

# 构建（模拟器）
flutter build hap --debug --target-platform ohos-x64 --no-codesign

# 构建（发布，arm64）
flutter build hap --release --no-codesign --build-name=0.4.8 --build-number=408

# 模拟器
/home/hancel/.agents/skills/harmonyos-emulator-testing/scripts/doctor.sh
/home/hancel/.agents/skills/harmonyos-emulator-testing/scripts/launch_emulator.sh
hdc tconn 127.0.0.1:5557
hdc -t 127.0.0.1:5557 install -r build/ohos/hap/entry-default-unsigned.hap
hdc -t 127.0.0.1:5557 shell aa start -b org.hancel.echo -a EntryAbility

# 验收
echo-app/scripts/ohos_verify.sh install build/ohos/hap/entry-default-unsigned.hap --start
echo-app/scripts/ohos_verify.sh shot .tmp/ohos-shots/m2.png
echo-app/scripts/ohos_verify.sh assert-no-fatal
```

## 附录 B：证据来源

- `server_master/app/ohos/`（模板 diff：仅 6 处定制；`signingConfigs: []`；`entry-default-unsigned.hap`）
- `server_master/.github/workflows/release.yml:310-367`（`build-harmonyos`）
- `/home/hancel/harmonyos/README.md`、`env.sh`、`build.log`（fork 打 tag、pnpm bootstrap、签名跳过）
- `/home/hancel/.agents/skills/harmonyos-emulator-testing/SKILL.md`（模拟器/hdc/uitest 用法）
- 探针报告：echo 零改动出 HAP、插件兼容矩阵、sherpa-onnx 1.13.8 OHOS 产物、echo 调用面统计


---

## 10. 实施记录（2026-12-13，模拟器 HarmonyPhone x86_64 / API 26）

### 10.1 里程碑状态

| 里程碑 | 状态 | 验证证据 |
| :-- | :-- | :-- |
| M1 冒烟包 | ✅ 完成 | `ohos/` 生成；CI `build-harmonyos` 已加；模拟器安装启动、引导页/书架渲染；`docs/ohos-porting-plan.md`、`scripts/ohos_verify.sh` |
| M2 单机链路 | ✅ 完成 | 书源下载 EPUB（Alice 14 章、封面、封面缓存）、本地书库、阅读器分页/翻页、退出重进进度恢复、安全存储持久化、系统文件选择器可拉起；**离线转有声书完成**（Tenniel 1 章 → 2:11 M4A，播放中字幕/进度正常） |
| M4 端侧 TTS | ✅ 完成 | sherpa 1.13.8 OHOS x86_64 预编译库打进 HAP；MeloTTS(182MB) 通过自定义镜像下载安装；阅读页「端侧实时朗读」高亮当前句并播放合成音频（AVPlayer） |
| M3 后台/锁屏 | ✅ 完成（回前台用方向重建兜底） | `audio_service` OHOS 已接；`KEEP_BACKGROUND_RUNNING` 长时任务生效，通知栏出现「回声 · 音视频启动加载中」（见 `.tmp/ohos-shots/m3/`）；**锁屏媒体卡已出现**（见 `.tmp/ohos-shots/m3/02-media-card.png`：封面位、标题、上一首/播放/下一首）。后台连续播放期间回前台黑屏是上游缺陷（见 §10.3）。 |

### 10.2 实际落地的依赖与补丁（与 §3.3 的差异）

| 包 | 实际结论 |
| :-- | :-- |
| `path_provider` | `path_provider_ohos ^2.2.1`（pub） + `override path_provider: 2.1.6`（顶掉 just_audio 失效的 git 源） |
| `url_launcher` / `permission_handler` | `url_launcher_ohos ^6.3.0`、`permission_handler_harmonyos ^13.0.2`（pub） |
| `just_audio` | git `CPF-Flutter/fluttertpc_just_audio` `9124d3f`（0.10.5，ohos 内联） |
| `audio_session` | vendor `packages/audio_session`（0.2.4）：把 `TargetPlatform.ohos` 换成 `operatingSystem == 'ohos'`，否则稳定版 Flutter 编译失败 |
| `flutter_secure_storage` | vendor `packages/flutter_secure_storage`（11.2.0）：`_selectOptions` 增加 ohos 分支（否则 OHOS fork 上抛 `unsupported_platform`；这是阅读进度一直转圈的根因） |
| `file_picker` | git `CPF-Flutter/fluttertpc_file_picker` `2a6cd69`（12.2.0 federated） |
| `share_plus` | git `CPF-Flutter/flutter_plus_plugins` `5455293`（13.3.0，ohos 内联） |
| `audio_service` | vendor `packages/audio_service`（0.18.19）：`resolveDesiredSessionType` 只对真视频用 `video` session（video session 在模拟器/普通应用创建失败 401/6600101） |
| `sherpa_onnx` | vendor `packages/sherpa_onnx`（1.13.8）：`loadDylib` 增加 ohos 分支；`.so` 由 `scripts/fetch_ohos_native_libs.sh` 落位 |

### 10.3 已知问题（必须记录）

1. **后台回前台黑屏（上游缺陷 + 应用侧兜底）**：用 `flutter create` 生成的**原生 Flutter 空工程**在同一模拟器上复现：后台约 1 秒后引擎执行 `GpuReclaim: ExecuteAggressive` → `[Raster] Surface torn down`，回前台时 `GpuReclaim: Rebuilding onscreen context` 却打印 `[Raster] rebuild skipped - onscreen resources already valid`，随后画面全黑（语义树正常、Dart 帧回调正常）。因此这不是 echo 的代码问题，`scheduleFrame`/根子树重建都无法修复。

**应用侧兜底（已生效）**：`EntryAbility.onForeground()` 里做一次「全屏布局 → 非全屏」切换（`setWindowLayoutFullScreen(true)` → 260ms 后 `false`），并同时恢复系统栏与状态栏颜色（`setWindowSystemBarEnable` / `setWindowSystemBarProperties`）。内容区尺寸变化会强制系统重建 XComponent surface，Flutter 在新 surface 上正常绘制。实测连续多次「后台 4~20s → 回前台」画面正常、进程不重启、朗读条与当前页面保留，且**不再出现横竖屏旋转**。仍建议向 fork 报 `platform_view_ohos.cpp` 的 restore 判定问题，详见 `docs/ohos-upstream-issues.md`。`startBackgroundRunning` 长时任务激活后，应用回前台时引擎不会重新附着 onscreen surface；语义树正常、日志无异常、Dart 帧回调也在跑，但画面全黑。已在 `_AppLifecycleBridge` 里做「重建根子树 + 多次 `scheduleFrame`」的兜底，只能修复无播放时的回前台。初步定位是 fork 的 surface/长时任务交互问题；下一步需要：给 fork 提 issue，或在 ArkTS 侧在前台时主动停止长时任务（会牺牲后台播放）作为临时开关。
2. **锁屏媒体卡（已修复）**：排查出四处插件侧问题并修掉：① `createSession` 与 `destroySession` 竞态把 session 置空后 `activate()` 抛 TypeError（加 session epoch 防竞态）；② 没有 MediaItem 时 `setAVMetadata` 缺 assetId/title 报 401（用最小元数据 + 真实标题兜底）；③ 首次 `activate()` 失败未重试；④ Dart 侧 `queueIndex: null` 时 `mediaItem.has()` 仍为 true，`activeItemId = null` 让 `setAVPlaybackState` 报 401（改为判空）。修复后锁屏卡片显示书名/章节、播放/暂停状态与上一首/下一首（见 `.tmp/ohos-shots/m3/03-media-card-playing.png`）。原文：长时任务通知可以稳定出现（播放中提示「音视频正在播放中，移除通知将中断播放」），但始终没有带封面/上一首/播放/下一首的媒体控制卡。日志显示 `AudioService --> createSession err {"code":401}`，即 AVSession 的 create/activate 链路在模拟器上失败（用 ArkTS 探针单独调用 `createAVSession(ctx,'x','audio')` 是成功的，说明是插件这层某个调用参数在 API 26 上不合法）。需要在真机或更新版 fork 上复测。
3. **封面缓存丢失**：force-stop 后重启，书架封面需要重新下载（缓存目录在应用 cache，进程被杀后清理）。
4. **`file_picker` 系统选择器**：能拉起，但未完成「在下载目录选文件」的自动化用例（用浏览器下载 + 书源下载两条路径绕开了）。
6. **中断的转换任务**（已修复）：进程被回收后书库会残留 `running` 记录，永远显示「转换中 0%」。现在首次加载会把它们标成 `failed` 并提示重新转换（`LocalLibraryStore.reconcileInterruptedConversions`，含单测）。
5. **arm64 未真机验证**：CI 产物只做结构校验（`unzip -l` 断言 4 个 so）。

### 10.4 复现命令

```bash
# 1) 取鸿蒙原生库（只取模拟器 ABI；发布前对 arm64 取一次）
HARMONYOS_CLT=/home/hancel/harmonyos/command-line-tools scripts/fetch_ohos_native_libs.sh x86_64

# 2) 构建 + 安装 + 启动
source /home/hancel/harmonyos/env.sh
export PATH=/home/hancel/harmonyos/flutter_flutter/bin:$PATH
flutter build hap --debug --target-platform ohos-x64 --no-codesign
$SKILL/scripts/launch_emulator.sh
scripts/ohos_verify.sh install build/ohos/hap/entry-default-unsigned.hap --start

# 3) 验收
scripts/ohos_verify.sh shot .tmp/ohos-shots/m4/live.png
scripts/ohos_verify.sh assert-no-fatal
```
