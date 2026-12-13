# Echo 鸿蒙（HarmonyOS NEXT）验收记录

> 环境：HarmonyOS Command Line Tools 26.0.0.821 / SDK API 26 / 模拟器 `HarmonyPhone`
> （x86_64，HarmonyOS 7.0.0(26.0.0)）/ OpenHarmony Flutter fork `oh-3.41.9-release`
> （Flutter 3.41.9 / Dart 3.11.5）。
> 自动化脚本：`scripts/ohos_verify.sh`；截图与日志：`.tmp/ohos-shots/acceptance/`。

## 1. 构建矩阵

| 目标 | 命令 | 结果 |
| :-- | :-- | :-- |
| 模拟器（x86_64） | `scripts/fetch_ohos_native_libs.sh x86_64` → `flutter build hap --debug --target-platform ohos-x64 --no-codesign` | debug HAP ≈154MB（含 sherpa x86_64 库） |
| CI 发布（arm64） | `scripts/fetch_ohos_native_libs.sh arm64-v8a` → `flutter build hap --release --no-codesign --build-name=0.4.7 --build-number=407` | release HAP 46.0MB；`pack.info` = `{code:407, name:"0.4.7"}`；只含 `libs/arm64-v8a/`（4 个 sherpa so + libapp/libflutter） |

> 注意：`fetch_ohos_native_libs.sh` 在指定单个 ABI 时会清掉其它 ABI 目录，
> 因为 hvigor 会把 `entry/libs` 下所有 ABI 都打进 HAP。

## 2. 模拟器验收（脚本化）

```bash
SKILL=/home/hancel/.agents/skills/harmonyos-emulator-testing
source /home/hancel/harmonyos/env.sh
export PATH=/home/hancel/harmonyos/flutter_flutter/bin:$PATH
HARMONYOS_CLT=/home/hancel/harmonyos/command-line-tools \
  scripts/fetch_ohos_native_libs.sh x86_64
flutter build hap --debug --target-platform ohos-x64 --no-codesign
$SKILL/scripts/launch_emulator.sh                 # SERIAL=127.0.0.1:5555
scripts/ohos_verify.sh install build/ohos/hap/entry-default-unsigned.hap --start
scripts/ohos_verify.sh shot .tmp/ohos-shots/acceptance/01-launch.png
scripts/ohos_verify.sh assert-visible .tmp/ohos-shots/acceptance/01-launch.png
scripts/ohos_verify.sh resume --shot .tmp/ohos-shots/acceptance/05-resume.png
scripts/ohos_verify.sh assert-no-fatal
```

| # | 用例 | 判据 | 结果 |
| :-- | :-- | :-- | :-- |
| 1 | 冷启动 | 截图 `assert-visible` 通过（mean=34.2，非黑非纯色） | ✅ |
| 2 | 单机书架/书籍详情 | 详情页正常渲染（mean=40.1） | ✅ |
| 3 | 阅读器 | 正文分页渲染，恢复到「第 2/14 章 · 3/33 页」 | ✅ |
| 4 | 端侧实时朗读 | 高亮当前句并播放（mean=28.3） | ✅ |
| 5 | 后台回前台 | HOME→3s→回前台 后 `assert-visible`（mean=36.2）、进程不重启 | ✅ |
| 5b | 后台回前台保持当前页面 | 在阅读器（第 2/14 章 · 3/33 页）切到后台再回来，仍停留在阅读器 | ✅ |
| 6 | 崩溃检查 | hilog 无 FATAL/SIGSEGV/Unhandled Exception | ✅ |
| 7 | 长时任务 | 通知栏「回声 · 音视频正在播放中，移除通知将中断播放」 | ✅（见 m3 证据） |
| 8 | 锁屏媒体卡 | 锁屏卡片显示书名/章节、播放态、上一首/下一首 | ✅（见 m3 证据） |
| 9 | 离线转有声书 | Tenniel 1 章 → 2:11 M4A，播放/字幕/进度正常 | ✅ |
| 10 | 端侧 TTS 模型 | 自定义镜像下载 MeloTTS（182MB）并安装成功 | ✅ |

## 3. 真机（HBN-AL00，HarmonyOS 7.0.0.111，API 26）

- 签名：`devecocli auth login` + `devecocli signature generate --type debug`，
  详见 `docs/ohos-signing.md`
- 安装：`entry-default-signed.hap`（46.4MB，arm64，0.4.7+407）→ `install bundle successfully`
- 启动：引导页「欢迎使用回声」渲染正常；hilog 无 FATAL / MissingPluginException
- 说明：该签名配置**不入库**（`build-profile.json5` 保持 `signingConfigs: []`），
  需要重新签名构建时按 `docs/ohos-signing.md` 再生成一次

## 4. 已知限制

1. **arm64 未真机验证**：release HAP 只做了结构校验（`unzip -l` 断言 so 存在、`pack.info` 版本正确），本机无鸿蒙真机。
2. **CI 未实跑**：`build-harmonyos` job 需要 push 分支到 GitHub 后手动 dispatch 才能验证；本地已验证其核心命令（fork 构建 + 版本号透传）。
3. **回前台黑屏的上游修复未落地**：当前用「切方向强制重建 surface」兜底，见 `docs/ohos-upstream-issues.md`。
4. **冷启动 6~12s**（debug HAP + JIT），release 会明显更快。
5. `file_picker` 系统选择器能拉起，但「在下载目录选文件」未纳入自动化（用书源/浏览器下载路径代替）。
