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
  /// 兜底：HarmonyOS fork 在 aggressive GpuReclaim（后台约 1s 触发）后，
  /// 回前台不会重建 onscreen surface，画面全黑（语义树与帧回调正常）。
  /// 这里在回前台时把窗口方向来回切一次，强制系统重建 XComponent surface。
  private wasBackgrounded: boolean = false;
  private stage: window.WindowStage | null = null;

  onWindowStageCreate(windowStage: window.WindowStage): void {
    super.onWindowStageCreate(windowStage);
    this.stage = windowStage;
    // 窗口底色跟应用深色表面一致，避免布局切换/系统栏过渡时露出白底。
    windowStage.getMainWindow()
      .then((win) => {
        try {
          win.setWindowBackgroundColor('#0D0E10');
        } catch (e) {
        }
      })
      .catch(() => {});
  }

  onBackground(): void {
    super.onBackground();
    this.wasBackgrounded = true;
  }

  onForeground(): void {
    super.onForeground();
    // 只在「从后台回来」时重建 surface；冷启动不抖动，避免首帧白屏。
    if (!this.wasBackgrounded) {
      return;
    }
    this.wasBackgrounded = false;
    window.getLastWindow(this.context).then((win) => {
      // 通过一次「全屏 ↔ 非全屏」布局切换逼系统重建 XComponent surface（不旋转屏幕）。
      // 之后恢复系统栏并重设状态栏颜色，避免顶部留下白条。
      win.setWindowLayoutFullScreen(true).then(() => {
        setTimeout(() => {
          win.setWindowLayoutFullScreen(false).catch(() => {});
          win.setWindowSystemBarEnable(['status', 'navigation']).catch(() => {});
          win.setWindowSystemBarProperties({
            statusBarColor: '#0D0E10',
            navigationBarColor: '#0D0E10',
            statusBarContentColor: '#FFFFFF',
            navigationBarContentColor: '#FFFFFF',
          }).catch(() => {});
          try {
            win.setWindowBackgroundColor('#0D0E10');
          } catch (e) {
          }
        }, 260);
      }).catch(() => {});
    }).catch(() => {});
  }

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
