import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 后台连续播放 CPU 唤醒锁服务抽象：
/// 在边看边读期间持有 Android `PARTIAL_WAKE_LOCK`，避免锁屏后系统休眠导致合成/续播停滞。
abstract class PlaybackWakeLockService {
  Future<void> acquire();
  Future<void> release();
}

/// 通过 Android 原生 `org.hancel.echo/wakelock` 通道控制全局 `PARTIAL_WAKE_LOCK`。
class PlatformPlaybackWakeLockService implements PlaybackWakeLockService {
  const PlatformPlaybackWakeLockService();

  static const MethodChannel _channel = MethodChannel('org.hancel.echo/wakelock');

  @override
  Future<void> acquire() => _setCpuWakeLock(true);

  @override
  Future<void> release() => _setCpuWakeLock(false);

  Future<void> _setCpuWakeLock(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setCpuWakeLock', <String, dynamic>{
        'enabled': enabled,
      });
    } on MissingPluginException {
      // 单元测试或非 Android 桌面环境无此通道时静默忽略。
    } catch (_) {}
  }
}

/// 空实现：供单元测试或无需原生保活锁的环境使用。
class NoopPlaybackWakeLockService implements PlaybackWakeLockService {
  const NoopPlaybackWakeLockService();

  @override
  Future<void> acquire() async {}

  @override
  Future<void> release() async {}
}

final Provider<PlaybackWakeLockService> playbackWakeLockServiceProvider =
    Provider<PlaybackWakeLockService>(
      (ref) => const PlatformPlaybackWakeLockService(),
    );
