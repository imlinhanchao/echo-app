import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Echo 平台能力开关。
///
/// 鸿蒙（HarmonyOS NEXT）端定位是「单机模式」：后端相关能力、未适配的端侧能力
/// 统一在这里收口，UI 侧只判断这些布尔值，不要散落 `Platform.is*`。
///
/// 注意：日常 Flutter（3.38.9）的 Dart SDK 没有 `Platform.isOhos`，
/// 所以鸿蒙判断用 `operatingSystem == 'ohos'`，两个 SDK 下都能编译。
class EchoPlatformCapabilities {
  const EchoPlatformCapabilities();

  static bool get isHarmony =>
      !kIsWeb && Platform.operatingSystem == 'ohos';

  static bool get isAndroid => !kIsWeb && Platform.isAndroid;

  /// 后端（echo-service / 登录 / 书架同步 / 服务端任务）——鸿蒙端不使用。
  bool get hasBackend => !isHarmony;

  /// 服务端转有声书。
  bool get hasCloudTts => !isHarmony;

  /// 端侧离线翻译（native/echo_mt，llama.cpp）。
  bool get hasOfflineTranslation => !isHarmony && !kIsWeb;

  /// 应用内更新（下载安装包并拉起安装器）——鸿蒙未签名 HAP 不支持，入口隐藏。
  bool get hasInAppUpdate => !isHarmony;

  /// Android 系统 TTS（鸿蒙改用 sherpa 端侧 TTS，见 M4）。
  bool get hasSystemTts => isAndroid;

  /// 应用内录音（Android/Linux 原生通道，鸿蒙未适配）。
  bool get hasVoiceRecording =>
      !kIsWeb && (Platform.isAndroid || Platform.isLinux);

  /// 阅读时保持屏幕常亮（鸿蒙由 ArkTS 通道实现，其余平台走各自原生实现）。
  bool get hasScreenWakelock => !kIsWeb;
}

final echoPlatformProvider = Provider<EchoPlatformCapabilities>(
  (_) => const EchoPlatformCapabilities(),
);
