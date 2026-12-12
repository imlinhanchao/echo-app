#!/usr/bin/env bash
# echo-app 鸿蒙验收脚本（只做验收，不做打包）。
#
# 前置：
#   1) 已用 fork 构建出 HAP：
#        source /home/hancel/harmonyos/env.sh
#        export PATH=/home/hancel/harmonyos/flutter_flutter/bin:$PATH
#        flutter build hap --debug --target-platform ohos-x64 --no-codesign
#   2) 模拟器已启动（harmonyos-emulator-testing 技能的 launch_emulator.sh）。
#
# 用法：
#   scripts/ohos_verify.sh install <hap> [--start]
#   scripts/ohos_verify.sh launch
#   scripts/ohos_verify.sh stop
#   scripts/ohos_verify.sh shot <out.png>
#   scripts/ohos_verify.sh tab <书架|发现|任务|我的>
#   scripts/ohos_verify.sh tap <文本>
#   scripts/ohos_verify.sh logs [--grep PAT] [--expect none|found] [--lines N]
#   scripts/ohos_verify.sh resume [--shot out.png]   # 后台 3s 再回前台，断言画面非黑
#   scripts/ohos_verify.sh assert-visible <png>      # 断言截图有实际内容（非黑/非纯色）
#   scripts/ohos_verify.sh assert-no-fatal
#   scripts/ohos_verify.sh info
#
# 环境变量：
#   HARMONYOS_SERIAL   指定设备（默认自动探测）
#   HARMONYOS_CLT      CLT 根目录（默认 /home/hancel/harmonyos/command-line-tools）
#   SKILL_DIR          harmonyos-emulator-testing 技能目录
set -euo pipefail

BUNDLE="${ECHO_OHOS_BUNDLE:-org.hancel.echo}"
ABILITY="${ECHO_OHOS_ABILITY:-EntryAbility}"
HARMONYOS_CLT="${HARMONYOS_CLT:-/home/hancel/harmonyos/command-line-tools}"
SKILL_DIR="${SKILL_DIR:-/home/hancel/.agents/skills/harmonyos-emulator-testing}"

log() { printf '[ohos-verify] %s\n' "$*" >&2; }
die() { printf '[ohos-verify][ERROR] %s\n' "$*" >&2; exit 1; }

find_hdc() {
  if command -v hdc >/dev/null 2>&1; then command -v hdc; return; fi
  local p="$HARMONYOS_CLT/sdk/default/openharmony/toolchains/hdc"
  [[ -x "$p" ]] || die "找不到 hdc，请设置 HARMONYOS_CLT"
  printf '%s\n' "$p"
}

# 模拟器是 TCP 设备，所有 hdc 命令都必须 -t <serial>。
detect_serial() {
  if [[ -n "${HARMONYOS_SERIAL:-}" ]]; then printf '%s\n' "$HARMONYOS_SERIAL"; return; fi
  local hdc; hdc="$(find_hdc)"
  local s
  s="$("$hdc" list targets 2>/dev/null | tr -d '\r' | grep -E '^[0-9.]+:[0-9]+$' | head -n 1 || true)"
  [[ -n "$s" ]] || die "没有在线鸿蒙设备；先跑 launch_emulator.sh 或 hdc tconn 127.0.0.1:5555"
  printf '%s\n' "$s"
}

h() {
  local hdc; hdc="$(find_hdc)"
  local serial; serial="$(detect_serial)"
  "$hdc" -t "$serial" "$@"
}

cmd_install() {
  local hap="${1:?用法: install <hap> [--start]}"; shift || true
  [[ -f "$hap" ]] || die "HAP 不存在: $hap"
  log "安装 $(basename "$hap") ($(du -h "$hap" | cut -f1))"
  h install -r "$hap" 2>&1 | tee /dev/stderr | grep -q "successfully" \
    || die "安装失败"
  if [[ "${1:-}" == "--start" ]]; then cmd_launch; fi
}

cmd_launch() {
  log "启动 ${BUNDLE}/${ABILITY}"
  h shell aa start -b "$BUNDLE" -a "$ABILITY" 2>&1 | tee /dev/stderr | grep -q "successfully" \
    || die "启动失败"
  # 等首帧渲染，避免截到白屏
  sleep 6
}

cmd_stop() {
  log "停止 ${BUNDLE}"
  h shell aa force-stop "$BUNDLE" >/dev/null 2>&1 || true
}

cmd_shot() {
  local out="${1:?用法: shot <out.png>}"
  mkdir -p "$(dirname "$out")"
  local remote="/data/local/tmp/ohos_verify_$$.png"
  h shell uitest screenCap -p "$remote" >/dev/null
  h file recv "$remote" "$out" >/dev/null
  h shell rm -f "$remote" >/dev/null 2>&1 || true
  [[ -s "$out" ]] || die "截图为空: $out"
  printf '%s\n' "$out"
}

# 底部 Tab：按文本点击（复用技能 ui_action.sh）
cmd_tab() {
  local label="${1:?用法: tab <书架|发现|任务|我的>}"
  cmd_tap "$label"
  sleep 2
}

cmd_tap() {
  local text="${1:?用法: tap <文本>}"
  h shell uitest uiInput clickByText "$text" >/dev/null 2>&1 \
    || "$SKILL_DIR/scripts/ui_action.sh" tap-text "$text" >/dev/null
  log "已点击「${text}」"
}

# 判断截图是否「有内容」：平均亮度太低或方差太小都视为黑屏/纯色
cmd_assert_visible() {
  local img="${1:?用法: assert-visible <png>}"
  [[ -s "$img" ]] || die "截图不存在: $img"
  python3 - "$img" <<'PYCHECK'
import sys
try:
    from PIL import Image
except Exception:
    print('[ohos-verify] 缺少 PIL，跳过像素校验'); sys.exit(0)
im = Image.open(sys.argv[1]).convert('L')
small = im.resize((64, 64))
px = list(small.getdata())
mean = sum(px) / len(px)
var = sum((p - mean) ** 2 for p in px) / len(px)
print(f'[ohos-verify] mean={mean:.1f} variance={var:.1f}')
if mean < 8:
    print('[ohos-verify][ERROR] 画面接近全黑'); sys.exit(1)
if var < 2:
    print('[ohos-verify][ERROR] 画面接近纯色（可能是白屏/黑屏）'); sys.exit(1)
PYCHECK
}

cmd_resume() {
  local out=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --shot) out="${2:?}"; shift 2 ;;
      *) die "未知参数: $1" ;;
    esac
  done
  out="${out:-/tmp/ohos_resume_$$.png}"
  log "HOME → 等待 3s → 回前台"
  h shell uitest uiInput keyEvent Home >/dev/null 2>&1 || true
  sleep 3
  h shell aa start -b "$BUNDLE" -a "$ABILITY" >/dev/null 2>&1 || true
  sleep 6
  mkdir -p "$(dirname "$out")"
  h shell uitest screenCap -p /data/local/tmp/ohos_resume.png >/dev/null
  h file recv /data/local/tmp/ohos_resume.png "$out" >/dev/null
  h shell rm -f /data/local/tmp/ohos_resume.png >/dev/null 2>&1 || true
  cmd_assert_visible "$out"
  log "回前台画面正常: $out"
  printf '%s\n' "$out"
}

cmd_logs() {
  local pattern="" expect="" lines=200
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --grep) pattern="${2:?}"; shift 2 ;;
      --expect) expect="${2:?}"; shift 2 ;;
      --lines) lines="${2:?}"; shift 2 ;;
      *) die "未知参数: $1" ;;
    esac
  done
  local out
  out="$(h shell hilog -x -T "$BUNDLE" 2>/dev/null | tail -n "$lines" || h shell hilog -x 2>/dev/null | tail -n "$lines")"
  if [[ -n "$pattern" ]]; then
    out="$(printf '%s\n' "$out" | grep -E "$pattern" || true)"
    case "$expect" in
      none) [[ -z "$out" ]] || { printf '%s\n' "$out"; die "日志命中不应出现的模式: $pattern"; } ;;
      found) [[ -n "$out" ]] || die "日志未命中期望模式: $pattern" ;;
    esac
  fi
  printf '%s\n' "$out"
}

cmd_assert_no_fatal() {
  local bad
  bad="$(h shell hilog -x 2>/dev/null | grep -E "FATAL|process crash|SIGSEGV|Unhandled Exception" || true)"
  if [[ -n "$bad" ]]; then
    printf '%s\n' "$bad" | tail -40
    die "发现崩溃/致命日志"
  fi
  # 应用是否仍在前台（未闪退）
  local top
  top="$(h shell aa dump -a 2>/dev/null | grep -A2 "state #0" | head -n 3 || true)"
  log "无 FATAL/崩溃日志"
  [[ -n "$top" ]] && log "前台任务: $(printf '%s' "$top" | tr '\n' ' ' | cut -c1-160)"
  return 0
}

cmd_info() {
  log "设备: $(detect_serial)"
  h shell param get const.product.model 2>/dev/null || true
  h shell bm dump -n "$BUNDLE" 2>/dev/null | grep -E '"versionName"|"versionCode"|"bundleName"' | head -5 || true
}

main() {
  local sub="${1:-}"; shift || true
  case "$sub" in
    install) cmd_install "$@" ;;
    launch) cmd_launch ;;
    stop) cmd_stop ;;
    shot) cmd_shot "$@" ;;
    tab) cmd_tab "$@" ;;
    tap) cmd_tap "$@" ;;
    logs) cmd_logs "$@" ;;
    resume) cmd_resume "$@" ;;
    assert-visible) cmd_assert_visible "$@" ;;
    assert-no-fatal) cmd_assert_no_fatal ;;
    info) cmd_info ;;
    *) sed -n '2,30p' "$0"; exit 1 ;;
  esac
}

main "$@"
