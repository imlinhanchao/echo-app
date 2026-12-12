import {
  FlutterAbility,
  FlutterEngine,
  MethodCall,
  MethodChannel,
  MethodResult,
} from '@ohos/flutter_ohos';
import { window } from '@kit.ArkUI';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';

/// Echo 的鸿蒙入口。
///
/// 除 Flutter 插件注册外，这里实现 Dart 侧 `org.hancel.echo/wakelock` 通道
/// （`lib/core/reader/screen_keep_alive.dart`、`lib/core/audio/playback_wake_lock.dart`）：
/// - setKeepScreenOn：阅读页保持屏幕常亮；
/// - setCpuWakeLock：鸿蒙后台播放由长时任务/AVSession 保活，这里直接返回成功。
export default class EntryAbility extends FlutterAbility {
  configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine);
    GeneratedPluginRegistrant.registerWith(flutterEngine);
    this.registerEchoChannels(flutterEngine);
  }

  private registerEchoChannels(flutterEngine: FlutterEngine) {
    const wakelock = new MethodChannel(
      flutterEngine.dartExecutor.getBinaryMessenger(),
      'org.hancel.echo/wakelock'
    );
    wakelock.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult): void => {
        if (call.method === 'setKeepScreenOn') {
          const enabled = Boolean(call.argument('enabled'));
          window
            .getLastWindow(this.context)
            .then((win) => win.setWindowKeepScreenOn(enabled))
            .then(() => result.success(null))
            .catch(() => result.success(null));
          return;
        }
        if (call.method === 'setCpuWakeLock') {
          result.success(null);
          return;
        }
        result.notImplemented();
      },
    });
  }
}
