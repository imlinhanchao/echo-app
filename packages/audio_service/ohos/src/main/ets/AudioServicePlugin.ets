/*
* Copyright (c) 2024 SwanLink (Jiangsu) Technology Development Co., LTD.
* Licensed under the Apache License, Version 2.0 (the "License");
* you may not use this file except in compliance with the License.
* You may obtain a copy of the License at
*
*     http://www.apache.org/licenses/LICENSE-2.0
*
* Unless required by applicable law or agreed to in writing, software
* distributed under the License is distributed on an "AS IS" BASIS,
* WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
* See the License for the specific language governing permissions and
* limitations under the License.
*/

import {
  AbilityAware,
  AbilityPluginBinding,
  Any,
  BinaryMessenger,
  FlutterPlugin,
  FlutterPluginBinding,
  Log,
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult,
} from '@ohos/flutter_ohos';
import AudioService, { ServiceListener } from './AudioService';
import { SessionParameter } from './AudioProcessingState';
import { JSON } from '@kit.ArkTS';

const TAG: string = 'AudioServicePlugin';

const CHANNEL_CLIENT = 'com.ryanheise.audio_service.client.methods';
const CHANNEL_HANDLER = 'com.ryanheise.audio_service.handler.methods';

export default class AudioServicePlugin implements FlutterPlugin, AbilityAware {
  private flutterPluginBinding: FlutterPluginBinding | null = null;
  private abilityPluginBinding: AbilityPluginBinding | null = null;
  private audioServiceHandle: AudioServiceHandle | null = null;

  getUniqueClassName(): string {
    return TAG;
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.flutterPluginBinding = binding;
    if (this.audioServiceHandle == null && this.abilityPluginBinding != null) {
      this.audioServiceHandle =
        new AudioServiceHandle(this.flutterPluginBinding.getBinaryMessenger(),
          this.flutterPluginBinding.getApplicationContext(), this.abilityPluginBinding)
    }
  }

  onDetachedFromEngine(binding: FlutterPluginBinding): void {
    Log.i(TAG, 'onDetachedFromEngine');
    this.flutterPluginBinding = null;
    // 完整清理引用：释放音频服务资源并清空 handle / Ability 绑定
    if (this.audioServiceHandle != null) {
      this.audioServiceHandle.release()
      this.audioServiceHandle = null
    }
    this.abilityPluginBinding = null
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    Log.i(TAG, 'onAttachedToAbility');
    this.abilityPluginBinding = binding
    if (this.audioServiceHandle == null && this.flutterPluginBinding != null) {
      this.audioServiceHandle =
        new AudioServiceHandle(this.flutterPluginBinding.getBinaryMessenger(),
          this.flutterPluginBinding.getApplicationContext(), this.abilityPluginBinding)
    }
  }

  onDetachedFromAbility(): void {
    // Ability 分离时（应用切后台/销毁）必须释放资源：AVSession 会话、后台长时任务、事件订阅
    Log.i(TAG, 'onDetachedFromAbility');
    this.abilityPluginBinding = null;
    if (this.audioServiceHandle != null) {
      this.audioServiceHandle.release()
      this.audioServiceHandle = null
    }
  }
}

class AudioServiceHandle implements MethodCallHandler, ServiceListener {
  private context: Context;
  private messenger: BinaryMessenger;
  private clientMethodChannel: MethodChannel;
  private handleMethodChannel: MethodChannel;
  private abilityPluginBinding: AbilityPluginBinding;
  // 音频服务实例字段（替代模块级全局变量，避免多实例共享状态）
  private audioService: AudioService | null = null;
  // 预绑定会话回调，避免反复 .bind(this) 产生新闭包
  private boundSessionCallback: (sessionParameter: SessionParameter) => void =
    (sessionParameter: SessionParameter) => {
      this.sessionCallback(sessionParameter)
    }

  constructor(messenger: BinaryMessenger, context: Context, abilityPluginBinding: AbilityPluginBinding) {
    this.context = context
    this.messenger = messenger
    this.abilityPluginBinding = abilityPluginBinding
    this.clientMethodChannel = new MethodChannel(this.messenger, CHANNEL_CLIENT)
    this.clientMethodChannel.setMethodCallHandler(this)
    this.handleMethodChannel = new MethodChannel(this.messenger, CHANNEL_HANDLER)
    this.handleMethodChannel.setMethodCallHandler(this)
  }

  // 释放资源：取消 MethodChannel handler、释放音频服务（AVSession/后台任务/事件订阅）
  release(): void {
    Log.i(TAG, 'AudioServiceHandle release');
    try {
      this.clientMethodChannel.setMethodCallHandler(null)
      this.handleMethodChannel.setMethodCallHandler(null)
      this.audioService?.release()
      this.audioService = null
    } catch (e) {
      Log.e(TAG, 'AudioServiceHandle release catch ' + JSON.stringify(e));
    }
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    Log.i(TAG, 'onMethodCall : ' + call.method);
    switch (call.method) {
      case 'configure':
        try {
          let config: Map<string, Any> = call.argument('config');
          if (config == null) {
            result.error('INVALID_ARG', 'config is null', null);
            break;
          }
          // 空值防护：配置项可能缺失，避免 NaN
          let fastForwardInterval: number = 0
          if (config.has('fastForwardInterval') && config.get('fastForwardInterval') != null) {
            fastForwardInterval = config.get('fastForwardInterval') as number
          }
          let rewindInterval: number = 0
          if (config.has('rewindInterval') && config.get('rewindInterval') != null) {
            rewindInterval = config.get('rewindInterval') as number
          }
          let artDownscaleWidth: number = -1
          if (config.has('artDownscaleWidth') && config.get('artDownscaleWidth') != null) {
            artDownscaleWidth = config.get('artDownscaleWidth') as number
          }
          let artDownscaleHeight: number = -1
          if (config.has('artDownscaleHeight') && config.get('artDownscaleHeight') != null) {
            artDownscaleHeight = config.get('artDownscaleHeight') as number
          }
          if (this.audioService == null) {
            this.audioService = new AudioService(this.context, this.abilityPluginBinding.getAbility())
            this.audioService.setSessionCallback(this.boundSessionCallback)
          }
          this.audioService.setFastForwardInterval(fastForwardInterval)
          this.audioService.setRewindInterval(rewindInterval)
          this.audioService.setArtDownscaleSize(artDownscaleWidth, artDownscaleHeight)
          result.success(new Map<string, object>())
        } catch (e) {
          Log.e(TAG, 'onMethodCall configure catch : ' + JSON.stringify(e));
          // 与 Android 一致：向 Flutter 传播异常消息
          result.error(`${e}`, `${e}`, null);
        }
        break
      case 'setState':
        try {
          if (this.audioService == null) {
            result.error('NOT_INITIALIZED', 'AudioService not configured', null);
            break;
          }
          let state: Map<string, Any> = call.argument('state')
          if (state == null) {
            result.error('INVALID_ARG', 'state is null', null);
            break;
          }
          // 异步方法用 .catch() 捕获 Promise rejection，并传播到 Flutter
          this.audioService.setAVPlaybackState(state).then(() => {
            result.success(null)
          }).catch((e: Error) => {
            Log.e(TAG, 'onMethodCall setState async error: ' + e.message);
            result.error(`${e.message}`, `${e.message}`, null);
          })
        } catch (e) {
          Log.e(TAG, 'onMethodCall setState catch : ' + JSON.stringify(e));
          result.error(`${e}`, `${e}`, null);
        }
        break
      case 'setQueue':
        try {
          if (this.audioService == null) {
            result.error('NOT_INITIALIZED', 'AudioService not configured', null);
            break;
          }
          let queue: Map<Any, Any> = call.argument('queue')
          if (queue == null) {
            result.error('INVALID_ARG', 'queue is null', null);
            break;
          }
          this.audioService.setQueueItems(queue).then(() => {
            result.success(null)
          }).catch((e: Error) => {
            Log.e(TAG, 'onMethodCall setQueue async error: ' + e.message);
            result.error(`${e.message}`, `${e.message}`, null);
          })
        } catch (e) {
          Log.e(TAG, 'onMethodCall setQueue catch : ' + JSON.stringify(e));
          result.error(`${e}`, `${e}`, null);
        }
        break
      case 'setMediaItem':
        try {
          if (this.audioService == null) {
            result.error('NOT_INITIALIZED', 'AudioService not configured', null);
            break;
          }
          let mediaItem: Map<string, Any> = call.argument('mediaItem')
          if (mediaItem == null) {
            result.error('INVALID_ARG', 'mediaItem is null', null);
            break;
          }
          // 异步方法用 .catch() 捕获 Promise rejection，并传播到 Flutter
          this.audioService.setMediaItem(mediaItem).then(() => {
            result.success(null)
          }).catch((e: Error) => {
            Log.e(TAG, 'onMethodCall setMediaItem async error: ' + e.message);
            result.error(`${e.message}`, `${e.message}`, null);
          })
        } catch (e) {
          Log.e(TAG, 'onMethodCall setMediaItem catch : ' + JSON.stringify(e));
          result.error(`${e}`, `${e}`, null);
        }
        break
      // OHOS 平台限制：AVSession 不支持远程音量控制（同 iOS 空实现）
      case 'setPlaybackInfo':
        result.success(null)
        break
      // OHOS 平台限制：AVSession 不支持媒体浏览/订阅（同 iOS 空实现）
      case 'notifyChildrenChanged':
        result.success(null)
        break
      // OHOS 平台限制：Android 特有远程播放信息，非 OHOS 职责
      case 'setAndroidPlaybackInfo':
        result.success(null)
        break
      // OHOS 平台限制：Android 特有媒体按钮强制启用，非 OHOS 职责
      case 'androidForceEnableMediaButtons':
        result.success(null)
        break
      case 'stopService':
        try {
          // Destroy only the AVSession, keep the AudioService instance: Dart-side
          // configure is sent only at init; nulling the instance makes setState/setMediaItem
          // keep returning NOT_INITIALIZED and the notification center cannot recover.
          // Await teardown so the control center / notification player is gone
          // before Flutter continues.
          let service = this.audioService
          if (service == null) {
            result.success(null)
            break
          }
          service.destroySession().then(() => {
            result.success(null)
          }).catch((e: Error) => {
            Log.e(TAG, 'onMethodCall stopService async error: ' + e.message);
            result.error('STOP_SERVICE_ERROR', `${e.message}`, null);
          })
        } catch (e) {
          Log.e(TAG, 'onMethodCall stopService catch : ' + JSON.stringify(e));
          result.error('STOP_SERVICE_ERROR', `${e}`, null);
        }
        break
      case 'setShuffleMode':
        try {
          Log.i(TAG, '收到setShuffleMode调用');
          if (this.audioService == null) {
            result.error('NOT_INITIALIZED', 'AudioService not configured', null);
            break;
          }
          let shuffleModeArg: Object | null = call.argument('shuffleMode')
          if (shuffleModeArg == null) {
            result.error('INVALID_ARG', 'shuffleMode is null', null);
            break;
          }
          let shuffleMode: number = shuffleModeArg as number
          if (shuffleMode !== 0 && shuffleMode !== 1 && shuffleMode !== 2) {
            result.error('INVALID_ARG', `unsupported shuffleMode: ${shuffleMode}`, null);
            break;
          }
          Log.i(TAG, `设置随机播放模式: ${shuffleMode}`);
          this.audioService.setShuffleMode(shuffleMode);
          Log.i(TAG, 'setShuffleMode调用完成');
          result.success(null);
        } catch (e) {
          Log.e(TAG, 'onMethodCall setShuffleMode catch : ' + JSON.stringify(e));
          result.error(`${e}`, `${e}`, null);
        }
        break;
      default:
        result.notImplemented()
        break
    }
  }

  invokeMethod(method: string, arg: Any): void {
    try {
      this.handleMethodChannel.invokeMethod(method, arg)
    } catch (e) {
      Log.e(TAG, 'invokeMethod ' + method + ' catch : ' + JSON.stringify(e));
    }
  }

  sessionCallback(sessionParameter: SessionParameter) {
    Log.i(TAG, 'AudioHandlerInterface sessionCallback : ' + JSON.stringify(sessionParameter));
    switch (sessionParameter.type) {
      case 'play':
        this.onPlay()
        break
      case 'pause':
        this.onPause()
        break
      case 'stop':
        this.onStop()
        break
      case 'seek':
        this.onSeekTo(sessionParameter.params as number * 1000)
        break
      case 'playNext':
        this.onSkipToNext()
        break
      case 'playPrevious':
        this.onSkipToPrevious()
        break
      case 'rewind':
        this.onRewind()
        break
      case 'fastForward':
        this.onFastForward()
        break
      case 'setSpeed':
        this.onSetPlaybackSpeed(sessionParameter.params as number)
        break
      case 'setLoopMode':
        this.onSetRepeatMode(sessionParameter.params as number)
        break
      case 'setShuffleMode':
        this.onSetShuffleMode(sessionParameter.params as number)
        break
      case 'toggleFavorite':
        this.onToggleFavorite(sessionParameter.params as string)
        break
    }
  }

  onPlay() {
    this.invokeMethod('play', null)
  }

  onPause() {
    this.invokeMethod('pause', null)
  }

  onSkipToNext() {
    this.invokeMethod('skipToNext', null);
  }

  onSkipToPrevious() { 
    this.invokeMethod('skipToPrevious', null);
  }

  onFastForward() {
    this.invokeMethod('fastForward', null);
  }

  onRewind() {
    this.invokeMethod('rewind', null);
  }

  onStop() {
    this.invokeMethod('stop', null)
  }

  onSeekTo(pos: number) {
    let map: Map<String, Any> = new Map();
    map.set('position', pos)
    this.invokeMethod('seek', map)
  }

  onSetRepeatMode(repeatMode: number) {
    let map: Map<String, Any> = new Map();
    map.set('repeatMode', repeatMode)
    this.invokeMethod('setRepeatMode', map)
  }

  onSetShuffleMode(shuffleMode: number) {
    let map: Map<String, Any> = new Map();
    map.set('shuffleMode', shuffleMode)
    this.invokeMethod('setShuffleMode', map)
  }

  onToggleFavorite(assetId: string) {
    // Dart's customAction callback receives extras as Map<String, dynamic>?
    // (matching Android's bundleToMap); sending the raw assetId string would
    // fail the cast on the Dart side and silently drop the favorite tap.
    let extras: Map<string, string> = new Map();
    extras.set('assetId', assetId)
    let map: Map<String, Any> = new Map();
    map.set('name', 'toggleFavorite')
    map.set('extras', extras)
    this.invokeMethod('customAction', map)
  }

  onSetPlaybackSpeed(speed: number) {
    let map: Map<String, Any> = new Map();
    map.set('speed', speed)
    this.invokeMethod('setSpeed', map)
  }
}
