#!/usr/bin/env bash
# 下载 sherpa-onnx 的 OHOS 预编译库并落位到鸿蒙工程的 libs 目录。
#
# 背景：sherpa_onnx 1.13.8 官方 release 提供 ohos-arm64-v8a / ohos-x86_64 预编译包，
# 里面是 libsherpa-onnx-c-api.so / libsherpa-onnx-cxx-api.so / libonnxruntime.so。
# 它们依赖 libc++_shared.so（官方包里没有），因此从 Command Line Tools 的
# native/llvm 目录补一份。
#
# 产物（不入库，见 ohos/.gitignore）：
#   ohos/entry/libs/arm64-v8a/{libsherpa-onnx-c-api,libsherpa-onnx-cxx-api,libonnxruntime,libc++_shared}.so
#   ohos/entry/libs/x86_64/{...}
#
# 用法：
#   scripts/fetch_ohos_native_libs.sh              # 两种 ABI 都下载
#   scripts/fetch_ohos_native_libs.sh x86_64       # 只下模拟器用的
#   HARMONYOS_CLT=/path/to/clt scripts/...         # 指定 CLT（CI 里已导出）
set -euo pipefail

SHERPA_VERSION="${SHERPA_VERSION:-1.13.8}"
HARMONYOS_CLT="${HARMONYOS_CLT:-/home/hancel/harmonyos/command-line-tools}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LIBS_DIR="$ROOT/ohos/entry/libs"
CACHE_DIR="${SHERPA_CACHE:-$ROOT/.tmp/sherpa-ohos}"

# release 资产的 sha256（下载后校验；升级版本时同步更新）
sha_of() {
  case "$1" in
    arm64-v8a) echo "7473e1f6138c2d33a26adda01dd94f4d618089370957ed374f8cc0d50b8cdfa7" ;;
    x86_64)    echo "64134d7f176e4fe8581f32208ddd1ca6b57663d3755dbbd8bc6ef59514a242d0" ;;
    *) return 1 ;;
  esac
}

log() { printf '[ohos-libs] %s\n' "$*" >&2; }
die() { printf '[ohos-libs][ERROR] %s\n' "$*" >&2; exit 1; }

llvm_libcxx() {
  local abi="$1" dir
  case "$abi" in
    arm64-v8a) dir="aarch64-linux-ohos" ;;
    x86_64)    dir="x86_64-linux-ohos" ;;
  esac
  local p="$HARMONYOS_CLT/sdk/default/openharmony/native/llvm/lib/$dir/libc++_shared.so"
  [[ -f "$p" ]] || die "找不到 $p（检查 HARMONYOS_CLT）"
  printf '%s\n' "$p"
}

fetch_abi() {
  local abi="$1"
  local asset="sherpa-onnx-v${SHERPA_VERSION}-ohos-${abi}.tar.bz2"
  local url="https://github.com/k2-fsa/sherpa-onnx/releases/download/v${SHERPA_VERSION}/${asset}"
  local expect; expect="$(sha_of "$abi")" || die "未知 ABI: $abi"
  mkdir -p "$CACHE_DIR" "$LIBS_DIR/$abi"

  if [[ ! -f "$CACHE_DIR/$asset" ]]; then
    log "下载 $asset"
    curl -fL --retry 3 -o "$CACHE_DIR/$asset.part" "$url"
    mv "$CACHE_DIR/$asset.part" "$CACHE_DIR/$asset"
  fi

  local actual; actual="$(sha256sum "$CACHE_DIR/$asset" | cut -d' ' -f1)"
  [[ "$actual" == "$expect" ]] || die "$asset sha256 不匹配: $actual"

  local extract="$CACHE_DIR/extract-$abi"
  rm -rf "$extract" && mkdir -p "$extract"
  tar -xjf "$CACHE_DIR/$asset" -C "$extract"

  local libdir="$extract/sherpa-onnx-v${SHERPA_VERSION}-ohos-${abi}/lib"
  [[ -d "$libdir" ]] || die "包里没有 lib 目录: $libdir"

  cp -f "$libdir/libsherpa-onnx-c-api.so" \
        "$libdir/libsherpa-onnx-cxx-api.so" \
        "$libdir/libonnxruntime.so" "$LIBS_DIR/$abi/"
  cp -f "$(llvm_libcxx "$abi")" "$LIBS_DIR/$abi/libc++_shared.so"

  log "$abi 就绪：$(ls "$LIBS_DIR/$abi" | tr '\n' ' ')"
}

main() {
  local abis=("$@")
  local explicit=1
  [[ ${#abis[@]} -eq 0 ]] && { abis=(arm64-v8a x86_64); explicit=0; }

  # hvigor 会把 entry/libs 下所有 ABI 目录都打进 HAP，所以只保留本次目标 ABI，
  # 否则 arm64 发布包里会混进 x86_64 的 so（+20MB）。
  if [[ $explicit -eq 1 ]]; then
    for dir in "$LIBS_DIR"/*/; do
      [[ -d "$dir" ]] || continue
      local name; name="$(basename "$dir")"
      local keep=0
      for abi in "${abis[@]}"; do [[ "$name" == "$abi" ]] && keep=1; done
      if [[ $keep -eq 0 ]]; then
        log "清理非目标 ABI: $name"
        rm -rf "$dir"
      fi
    done
  fi

  for abi in "${abis[@]}"; do fetch_abi "$abi"; done
  log "完成。构建时 hvigor 会按目标 ABI 打进 HAP。"
}

main "$@"
