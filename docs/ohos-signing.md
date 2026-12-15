# 鸿蒙真机签名与安装（Echo）

> 环境：HarmonyOS 真机 `HBN-AL00`（HarmonyOS 7.0.0.111 SP10，API 26），
> 通过 `hdc tconn <ip>:<port>` 连接。未签名 HAP 只能装模拟器，
> 真机会报 `9568320 no signature file`。

## 一键脚本（推荐）

```bash
# 打包并安装到 157（默认设备 192.168.50.157:38647）
scripts/build_install_ohos.sh

# 指定设备 / 安装后截图 / 只安装不启动 / 跳过构建
scripts/build_install_ohos.sh 192.168.50.157:38647 --shot /tmp/echo.png
scripts/build_install_ohos.sh --no-launch
scripts/build_install_ohos.sh --skip-build
```

脚本流程：下载 sherpa arm64 库 → `devecocli signature generate --type debug` →
`flutter build hap --release --codesign`（版本号取自 `pubspec.yaml`）→ `hdc tconn` →
`install -r` → 启动 →（可选）截图。

- 签名配置只在脚本运行期间写入 `ohos/build-profile.json5`，退出（含失败）自动还原
- `pubspec.lock` 若运行前是干净的，退出时也会还原
- 需要：已 `devecocli auth login`、设备与电脑同一 Wi-Fi 且解锁
- 默认设备可用 `OHOS_DEVICE` 覆盖；`HARMONYOS_CLT` / `HARMONYOS_FLUTTER` 可覆盖工具链路径
- 若报 `9568332 install sign info inconsistent`：设备上之前装的是未签名/其它证书的包，
  先 `hdc -t <device> uninstall org.hancel.echo` 再重试（会清数据）

## 一次性准备：Huawei 账号登录

`devecocli` 已全局安装（v1.3.12）。登录需要浏览器完成华为账号授权：

```bash
# 注意：本机 HTTP(S)_PROXY 指向 clash，devecocli 会报
# "Invalid proxy authorization (ERR_BAD_OPTION)"，登录时先去掉代理。
env -u HTTP_PROXY -u HTTPS_PROXY -u http_proxy -u https_proxy \
    -u ALL_PROXY -u all_proxy -u NODE_USE_ENV_PROXY \
    devecocli auth login --no-prompt
```

登录状态持久化，后续命令不用重复登录（`devecocli auth status` 可查）。

## 生成调试签名材料（设备需在线）

```bash
cd echo-app/ohos        # 必须在这里执行：devecocli 以 build-profile.json5 判定工程根
env -u HTTP_PROXY -u HTTPS_PROXY -u http_proxy -u https_proxy \
    -u ALL_PROXY -u all_proxy -u NODE_USE_ENV_PROXY \
    devecocli signature generate --type debug
```

产物：
- 证书/Profile/密钥：`~/.ohos/config/default_ohos_*.{p12,cer,p7b,csr}`
- 签名配置写入 `ohos/build-profile.json5` 的 `app.signingConfigs`

⚠️ `build-profile.json5` 是**入库文件**，生成后会多出包含本机路径与密码密文的
`signingConfigs`。**不要把该改动提交**（仓库里的版本保持 `signingConfigs: []`），
需要签名构建时再执行一次上面的命令即可。

调试证书的 Profile 绑定了当前设备 UDID（首次安装即登记），换设备需要重新生成。
上架 AppGallery 需要 `--type release` + 已备案的 release 证书/Profile。

## 构建并安装

```bash
cd echo-app
source /home/hancel/harmonyos/env.sh
export PATH=/home/hancel/harmonyos/flutter_flutter/bin:$PATH
HARMONYOS_CLT=/home/hancel/harmonyos/command-line-tools \
  scripts/fetch_ohos_native_libs.sh arm64-v8a        # 真机产物只带 arm64 ABI
flutter build hap --release --codesign \
  --build-name=0.4.7 --build-number=407

hdc tconn <ip>:<port>
hdc -t <ip>:<port> install -r build/ohos/hap/entry-default-signed.hap
hdc -t <ip>:<port> shell aa start -b org.hancel.echo -a EntryAbility
```

安装成功后 `bm dump -n org.hancel.echo` 可查，`uitest screenCap` 可截图验证。

## 2026-12-13 真机记录

- 设备：`HBN-AL00`，HarmonyOS `7.0.0.111(SP10C00E111R5P2)`，API 26
- 产物：`entry-default-signed.hap`（46.4MB，arm64，version 0.4.7+407）
- 安装：`install bundle successfully`
- 启动：引导页「欢迎使用回声」正常渲染，无 MissingPluginException / 崩溃日志
