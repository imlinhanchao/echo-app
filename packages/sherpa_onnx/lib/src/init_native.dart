// Native platform initialization (dart:io available).
import 'dart:io';
import 'dart:ffi';

import 'sherpa_onnx_bindings.dart';

DynamicLibrary loadDylib(String? path) {
  if (Platform.isMacOS) {
    if (path == null) {
      return DynamicLibrary.process();
    } else {
      return DynamicLibrary.open(
        '$path/sherpa_onnx_macos/sherpa-onnx.xcframework/macos-arm64_x86_64/libsherpa-onnx-c-api.dylib',
      );
    }
  }

  if (Platform.isIOS) {
    return DynamicLibrary.process();
  }

  if (Platform.isAndroid || Platform.isLinux) {
    if (path == null) {
      return DynamicLibrary.open('libsherpa-onnx-c-api.so');
    } else {
      return DynamicLibrary.open('$path/libsherpa-onnx-c-api.so');
    }
  }

  if (Platform.isWindows) {
    if (path == null) {
      return DynamicLibrary.open('sherpa-onnx-c-api.dll');
    } else {
      return DynamicLibrary.open('$path\\sherpa-onnx-c-api.dll');
    }
  }

  // echo 适配补丁：HarmonyOS NEXT。so 由 scripts/fetch_ohos_native_libs.sh 放进
  // ohos/entry/libs/<abi>/，运行时按 SONAME 从 HAP 的 libs 目录加载。
  if (Platform.operatingSystem == 'ohos') {
    if (path == null || path.isEmpty) {
      return DynamicLibrary.open('libsherpa-onnx-c-api.so');
    }
    return DynamicLibrary.open('$path/libsherpa-onnx-c-api.so');
  }

  throw UnsupportedError('Unknown platform: ${Platform.operatingSystem}');
}

void initNativeBindings(String? path) {
  final dylib = loadDylib(path);
  SherpaOnnxBindings.init(dylib);
}
