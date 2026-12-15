#!/usr/bin/env bash
# 一键打包 Echo 鸿蒙版并安装到真机（默认 157 那台）。
#
# 流程：取 arm64 原生库 → 生成调试签名材料 → 构建 signed arm64 HAP →
#       hdc 连接设备 → 安装 → 启动（可选）→ 截图（可选）。
#
# 用法：
#   scripts/build_install_ohos.sh [device] [options]
#
#   device                 设备地址，默认 192.168.50.157:38647（也可用 OHOS_DEVICE 环境变量）
#   --shot <png>           安装启动后截图到指定路径
#   --skip-build           跳过下载原生库/签名/构建，直接安装已有的 signed HAP
#   --reuse-sign           跳过 devecocli signature generate（复用现有 signingConfigs）
#   --no-launch            只安装，不拉起应用
#   -h, --help             显示帮助
#
# 环境变量：
#   OHOS_DEVICE           默认设备地址
#   HARMONYOS_CLT         HarmonyOS Command Line Tools 根目录
#   HARMONYOS_FLUTTER     OpenHarmony Flutter fork 的 flutter 可执行文件
#
# 说明：
#   - 调试签名材料由 devecocli 生成（需已 `devecocli auth login`，且设备在线）；
#     脚本会临时把 signingConfigs 写进 ohos/build-profile.json5，退出时（含失败）
#     自动还原，不会把证书路径/密码留在仓库里。
#   - 真机装的是 build/ohos/hap/entry-default-signed.hap（arm64）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
HARMONYOS_CLT="${HARMONYOS_CLT:-/home/hancel/harmonyos/command-line-tools}"
FLUTTER_BIN="${HARMONYOS_FLUTTER:-/home/hancel/harmonyos/flutter_flutter/bin/flutter}"
DEVICE="${OHOS_DEVICE:-192.168.50.157:38647}"
BUNDLE="${ECHO_OHOS_BUNDLE:-org.hancel.echo}"
ABILITY="${ECHO_OHOS_ABILITY:-EntryAbility}"
SHOT=""
SKIP_BUILD=0
REUSE_SIGN=0
DO_LAUNCH=1

log() { printf '[ohos-build] %s\n' "$*" >&2; }
die() { printf '[ohos-build][ERROR] %s\n' "$*" >&2; exit 1; }

usage() {
  sed -n '2,28p' "$0" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --shot) SHOT="${2:?--shot 需要路径}"; shift 2 ;;
    --skip-build) SKIP_BUILD=1; shift ;;
    --reuse-sign) REUSE_SIGN=1; shift ;;
    --no-launch) DO_LAUNCH=0; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) die "未知参数: $1（--help 查看用法）" ;;
    *) DEVICE="$1"; shift ;;
  esac
done

HDC="$HARMONYOS_CLT/sdk/default/openharmony/toolchains/hdc"
[[ -x "$HDC" ]] || die "找不到 hdc: $HDC（检查 HARMONYOS_CLT）"
[[ -x "$FLUTTER_BIN" ]] || die "找不到 OpenHarmony Flutter fork: $FLUTTER_BIN（检查 HARMONYOS_FLUTTER）"

PROFILE="$ROOT/ohos/build-profile.json5"
PROFILE_BACKUP="$(mktemp)"
cp "$PROFILE" "$PROFILE_BACKUP"
# 记录 pubspec.lock 运行前是否干净：fork 的 pub get 会改写 SDK 固定包版本，
# 退出时若原本干净则还原，避免污染工作区。
LOCK_WAS_CLEAN=0
if [[ -z "$(git -C "$ROOT" status --porcelain -- pubspec.lock 2>/dev/null)" ]]; then
  LOCK_WAS_CLEAN=1
fi

cleanup() {
  # 还原 build-profile（去掉签名配置里的本机路径与密码）与 pubspec.lock
  if [[ -f "$PROFILE_BACKUP" ]]; then
    cp "$PROFILE_BACKUP" "$PROFILE" 2>/dev/null || true
    rm -f "$PROFILE_BACKUP"
  fi
  if [[ "$LOCK_WAS_CLEAN" == "1" ]]; then
    git -C "$ROOT" checkout -- pubspec.lock 2>/dev/null || true
  fi
}
trap cleanup EXIT

read_version() {
  local full name build
  full="$(sed -nE 's/^version:[[:space:]]*([^[:space:]#]+).*/\1/p' "$ROOT/pubspec.yaml" | head -n 1)"
  [[ -n "$full" ]] || die "pubspec.yaml 里没有 version"
  name="${full%%+*}"
  if [[ "$full" == *+* ]]; then
    build="${full#*+}"
  else
    IFS='.' read -r major minor patch <<< "$name"
    major="${major:-0}"; minor="${minor:-0}"; patch="${patch:-0}"
    build=$(( 10#$major * 10000 + 10#$minor * 100 + 10#$patch ))
  fi
  [[ "$build" =~ ^[0-9]+$ ]] || die "无法解析构建号: $full"
  echo "$name $build"
}

setup_env() {
  export HARMONYOS_CLT
  export DEVECO_CLI_CLT_PATH="$HARMONYOS_CLT"
  export DEVECO_SDK_HOME="$HARMONYOS_CLT/sdk"
  export DEVECO_NODE_HOME="$HARMONYOS_CLT/tool/node"
  export PATH="$(dirname "$FLUTTER_BIN"):$HARMONYOS_CLT/bin:$HARMONYOS_CLT/tool/node/bin:$HARMONYOS_CLT/sdk/default/openharmony/toolchains:$PATH"
}

# devecocli 的网络请求不能走本机 clash 代理（会报 ERR_BAD_OPTION）
run_devecocli() {
  env -u HTTP_PROXY -u HTTPS_PROXY -u http_proxy -u https_proxy \
      -u ALL_PROXY -u all_proxy -u NODE_USE_ENV_PROXY \
      devecocli "$@"
}

build_hap() {
  local version="$1" build="$2"
  log "版本 $version+$build"

  log "下载 sherpa-onnx arm64 原生库"
  HARMONYOS_CLT="$HARMONYOS_CLT" "$SCRIPT_DIR/fetch_ohos_native_libs.sh" arm64-v8a >/dev/null

  if [[ "$REUSE_SIGN" == "0" ]]; then
    if command -v devecocli >/dev/null 2>&1; then
      if ! run_devecocli auth status 2>/dev/null | grep -q "Not logged in"; then
        log "生成调试签名材料（devecocli signature generate）"
        ( cd "$ROOT/ohos" && run_devecocli signature generate --type debug >/dev/null ) \
          || die "签名材料生成失败；先执行 devecocli auth login（见 docs/ohos-signing.md）"
      else
        die "devecocli 未登录：先执行 devecocli auth login（见 docs/ohos-signing.md）"
      fi
    else
      die "找不到 devecocli：npm i -g @deveco/deveco-cli 并登录（见 docs/ohos-signing.md）"
    fi
  else
    log "复用现有 signingConfigs（--reuse-sign）"
  fi

  setup_env
  log "构建 signed arm64 HAP"
  ( cd "$ROOT" && "$FLUTTER_BIN" build hap --release --codesign \
      --build-name="$version" --build-number="$build" ) || die "flutter build hap 失败"
}

wait_device() {
  local tries=40
  for ((i = 1; i <= tries; i++)); do
    if timeout 10 "$HDC" -t "$DEVICE" shell "echo ready" 2>/dev/null | grep -q ready; then
      return 0
    fi
    if [[ "$i" == "1" ]]; then
      log "连接设备 $DEVICE"
      timeout 10 "$HDC" tconn "$DEVICE" >/dev/null 2>&1 || true
    fi
    sleep 3
  done
  die "设备 $DEVICE 无响应：检查手机是否连着同一 Wi-Fi、是否解锁、adb 调试是否打开"
}

install_hap() {
  local hap="$1" out
  [[ -f "$hap" ]] || die "HAP 不存在: $hap"
  wait_device
  out="$(timeout 300 "$HDC" -t "$DEVICE" install -r "$hap" 2>&1 || true)"
  printf '%s\n' "$out" | tail -2 >&2
  if ! printf '%s' "$out" | grep -q "successfully"; then
    if printf '%s' "$out" | grep -q "9568332"; then
      die "安装失败：签名信息与已安装版本不一致（设备上装过未签名/其它证书的包）。先卸载旧包再重试（会清数据）：hdc -t $DEVICE uninstall $BUNDLE"
    fi
    die "安装失败（见上方错误）"
  fi
  log "安装成功"
}

launch_app() {
  local out
  out="$(timeout 30 "$HDC" -t "$DEVICE" shell aa start -b "$BUNDLE" -a "$ABILITY" 2>&1 || true)"
  if printf '%s' "$out" | grep -q "successfully"; then
    log "已启动 $BUNDLE"
    return 0
  fi
  printf '%s\n' "$out" | tail -3 >&2
  case "$out" in
    *10106102*|*"screen is locked"*|*"screen cannot be unlocked"*)
      log "已安装，但设备锁屏无法自动启动：解锁后手动打开「回声」"
      return 0
      ;;
    *) log "启动失败（已安装）；可手动打开应用"; return 0 ;;
  esac
}

take_shot() {
  local out="$1" remote="/data/local/tmp/echo_install_shot.png"
  sleep 6
  timeout 30 "$HDC" -t "$DEVICE" shell uitest screenCap -p "$remote" >/dev/null 2>&1 || true
  mkdir -p "$(dirname "$out")"
  timeout 30 "$HDC" -t "$DEVICE" file recv "$remote" "$out" >/dev/null 2>&1 || true
  timeout 15 "$HDC" -t "$DEVICE" shell rm -f "$remote" >/dev/null 2>&1 || true
  if [[ -s "$out" ]]; then
    log "截图: $out"
  else
    log "截图失败（设备可能已锁屏或掉线）"
  fi
}

main() {
  local version="" build="" hap="$ROOT/build/ohos/hap/entry-default-signed.hap"
  if [[ "$SKIP_BUILD" == "0" ]]; then
    read version build < <(read_version)
    build_hap "$version" "$build"
  else
    log "跳过构建，直接安装现有 signed HAP"
  fi
  [[ -f "$hap" ]] || die "找不到 $hap（先去掉 --skip-build 构建一次）"
  install_hap "$hap"
  if [[ "$DO_LAUNCH" == "1" ]]; then
    launch_app
  fi
  if [[ -n "$SHOT" ]]; then
    take_shot "$SHOT"
  fi
  log "完成：$(basename "$hap")（$(du -h "$hap" | cut -f1)）已安装到 $DEVICE${version:+（$version+$build）}"
}

main
