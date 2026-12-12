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

import { common, Context, UIAbility, WantAgent, wantAgent } from '@kit.AbilityKit';
import { avSession } from '@kit.AVSessionKit';
import { BusinessError, Callback } from '@kit.BasicServicesKit';
import { Any, Log } from '@ohos/flutter_ohos';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { SessionParameter, AudioProcessingState } from './AudioProcessingState';
import { JSON } from '@kit.ArkTS';
import { audio } from '@kit.AudioKit';

const TAG: string = 'AudioService';

// All registerable AVSession commands (excluding the pseudo-command shuffle:
// SHUFFLE is one of the LoopMode values and shares the loop-button listener
// with setLoopMode)
const LISTENER_COMMANDS: string[] = ['play', 'pause', 'stop', 'playNext', 'playPrevious',
  'fastForward', 'rewind', 'seek', 'setSpeed', 'setLoopMode', 'toggleFavorite'];

export default class AudioService {

  private context: Context
  private ability: UIAbility
  private session: avSession.AVSession | null = null
  private sessionCallback: Callback<SessionParameter> | null = null
  private avMetadata: avSession.AVMetadata = {
    assetId: '0'
  }
  private isStartContinuousTask = false
  // Stop (processingState idle) removes the system player. Later media-item
  // updates must not create a new session until playback leaves idle.
  private sessionDismissed: boolean = false
  // echo 补丁：防止 createSession 与 destroySession 竞态把 session 置空后再 activate
  private sessionEpoch: number = 0
  private queueItems: avSession.AVQueueItem[] = []
  private fastForwardInterval: avSession.SkipIntervals = avSession.SkipIntervals.SECONDS_10
  private rewindInterval: number = 0
  // Target type declared via MediaItem.extras.mediaType (default: audio)
  private mediaType: avSession.AVSessionType = 'audio'
  // Actual type of the current AVSession; recreate when it differs from mediaType/controls
  private activeSessionType: avSession.AVSessionType | null = null

  // 在类属性声明部分添加
  private shuffleMode: number = 0; // 0: 正常模式, 1: 随机模式
  private originalQueue: avSession.AVQueueItem[] = [];
  private shuffledQueue: avSession.AVQueueItem[] = [];
  private currentQueueIndex: number = 0;
  // 防止 createSession 异步初始化竞态（重复创建多个 AVSession）
  private isCreatingSession: boolean = false;
  // Enabled command set from Flutter setState(controls/systemActions); null = unrestricted
  private enabledCommands: Set<string> | null = null
  // Heart rating of the current MediaItem; control center favorite icon follows this
  private isFavorite: boolean = false
  // Last playback state pushed to AVSession, so a favorite toggle can update
  // isFavorite without waiting for the next Dart playback event
  private lastPlaybackState: avSession.AVPlaybackState | null = null
  // Currently registered listener commands: the baseline for differential on/off
  // (the OHOS media control center shows a button for every registered listener;
  // unregistering a listener hides its button)
  private registeredCommands: Set<string> = new Set<string>()

  // 预定义事件回调引用：on/off 对称注册取消，避免每次 createSession 重建匿名函数
  private playCallback: () => void = () => {
    this.dispatchSessionEvent('play')
  }
  private pauseCallback: () => void = () => {
    this.dispatchSessionEvent('pause')
  }
  private stopCallback: () => void = () => {
    this.dispatchSessionEvent('stop')
  }
  private playNextCallback: () => void = () => {
    this.dispatchSessionEvent('playNext')
  }
  private playPreviousCallback: () => void = () => {
    this.dispatchSessionEvent('playPrevious')
  }
  private fastForwardCallback: () => void = () => {
    this.dispatchSessionEvent('fastForward')
  }
  private rewindCallback: () => void = () => {
    this.dispatchSessionEvent('rewind')
  }
  private seekCallback: (time: number) => void = (time: number) => {
    this.dispatchSessionEventWithParam('seek', time)
  }
  private setSpeedCallback: (speed: number) => void = (speed: number) => {
    this.dispatchSessionEventWithParam('setSpeed', speed)
  }
  // OHOS LoopMode: SEQUENCE=0, SINGLE=1, LIST=2, SHUFFLE=3
  // Dart AudioServiceRepeatMode: none=0, one=1, all=2, group=3
  // Media center reports the current icon mode;
  // the app must advance to the next and write back (OHOS AVSession convention).
  // Cycle: SEQUENCE(none) -> SINGLE(one) -> LIST(all) -> SEQUENCE;
  // If current is SHUFFLE, exit shuffle and return to SEQUENCE.
  private setLoopModeCallback: (mode: avSession.LoopMode) => void = (mode: avSession.LoopMode) => {
    Log.i(TAG, `on setLoopMode , the loop mode is ${mode}`);
    try {
      if (this.isCommandEnabled('setLoopMode') || this.isCommandEnabled('shuffle')) {
        if (mode == avSession.LoopMode.LOOP_MODE_SHUFFLE) {
          this.dispatchSessionEventWithParam('setShuffleMode', 0)
          this.dispatchSessionEventWithParam('setLoopMode', avSession.LoopMode.LOOP_MODE_SEQUENCE)
        } else {
          // Match previous working logic: LIST(2) wraps to SEQUENCE(0), otherwise +1
          let nextMode: number = mode == avSession.LoopMode.LOOP_MODE_LIST
            ? avSession.LoopMode.LOOP_MODE_SEQUENCE
            : (mode as number) + 1;
          this.dispatchSessionEventWithParam('setLoopMode', nextMode)
        }
      }
    } catch (e) {
      Log.e(TAG, 'sessionCallback setLoopMode catch ' + JSON.stringify(e));
    }
  }
  private toggleFavoriteCallback: (assetId: string) => void = (assetId: string) => {
    this.dispatchSessionEventWithParam('toggleFavorite', assetId)
  }

  constructor(context: Context, ability: UIAbility) {
    this.context = context
    this.ability = ability
    this.createSession()
  }

  setFastForwardInterval(data: number) {
    let interval: number = data / 1000
    if (Object.values(avSession.SkipIntervals).includes(interval)) {
      this.fastForwardInterval = interval
    }
  }

  setRewindInterval(data: number) {
    this.rewindInterval = data
    let interval: number = data / 1000
    if (Object.values(avSession.SkipIntervals).includes(interval)) {
      // AVMetadata.skipIntervals 同时控制快进/快退间隔；优先保留已配置的快进值
      if (this.fastForwardInterval === avSession.SkipIntervals.SECONDS_10) {
        this.fastForwardInterval = interval
      }
    }
    Log.i(TAG, `setRewindInterval: ${this.rewindInterval}ms`)
  }

  private artDownscaleWidth: number = -1
  private artDownscaleHeight: number = -1

  setArtDownscaleSize(width: number, height: number) {
    this.artDownscaleWidth = width
    this.artDownscaleHeight = height
    Log.i(TAG, `setArtDownscaleSize: ${width}x${height}`)
  }

  async setQueueItems(queue: Map<Any, Any>) {
    try {
      const tempItems: avSession.AVQueueItem[] = []
      queue.forEach((data: Map<string, Any>, key: number) => {
        let id: string = data.get('id') as string
        if (!id) {
          Log.w(TAG, `setQueueItems: item ${key} has no id, skipping`)
          return
        }
        let title: string = data.get('title') as string
        let album: string = data.get('album') as string
        let artist: string = data.get('artist') as string
        // Dart MediaItem.genre 为 String?，需允许 null
        let genre: string | null = data.get('genre') as string | null
        let duration: number = data.get('duration') as number
        let artUri: string = data.get('artUri') as string
        // Dart MediaItem.playable 为 bool?（类型对齐；AVSession 无对应字段）
        let playable: boolean | null = data.get('playable') as boolean | null
        let displayTitle: string = data.get('displayTitle') as string
        let displaySubtitle: string = data.get('displaySubtitle') as string
        let displayDescription: string = data.get('displayDescription') as string
        // Dart MediaItem.rating 为 Map?/Rating（类型对齐；AVSession 无对应字段）
        let rating: Map<string, Object> | null = data.get('rating') as Map<string, Object> | null
        let extras: Any = data.get('extras')
        const description: avSession.AVMediaDescription = {
          assetId: id
        }
        if (title) {
          description.title = title
        }
        if (album) {
          description.albumTitle = album
        }
        if (artist) {
          description.artist = artist
        }
        if (displaySubtitle) {
          description.subtitle = displaySubtitle
        } else if (genre != null && genre.length > 0) {
          // OHOS 无 genre 字段，回落到 subtitle
          description.subtitle = genre
        }
        if (displayDescription) {
          description.description = displayDescription
        }
        if (displayTitle) {
          description.title = displayTitle
        }
        if (duration) {
          description.duration = duration
        }
        if (artUri) {
          // artUri 对应封面图，应映射 mediaImage；mediaUri 是媒体内容 URI
          description.mediaImage = artUri
        }
        if (extras) {
          description.extras = extras
        }
        if (playable === true || rating != null) {
          Log.d(TAG, `setQueueItems item ${key} playable=${playable} hasRating=${rating != null}`)
        }
        tempItems.push({
          itemId: key,
          description: description
        })
      })
      await this.session?.setAVQueueItems(tempItems);
      this.queueItems = tempItems;
      this.originalQueue = tempItems.slice()
    } catch (e) {
      Log.e(TAG, 'AudioService setQueueItems catch ' + JSON.stringify(e));
      throw new Error('setQueueItems failed: ' + JSON.stringify(e));
    }
  }

  setSessionCallback(sessionCallback: Callback<SessionParameter>) {
    this.sessionCallback = sessionCallback
  }

  /**
   * Heart rating (RatingStyle.heart = 1, value = true) is the favorite flag
   * the control center reads from AVPlaybackState.isFavorite.
   */
  private favoriteFromMediaItem(mediaItem: Map<string, Any>): boolean {
    if (!mediaItem.has('rating')) {
      return false
    }
    let rating: Any = mediaItem.get('rating')
    if (!(rating instanceof Map)) {
      return false
    }
    let ratingMap: Map<string, Any> = rating as Map<string, Any>
    if (!ratingMap.has('type')) {
      return false
    }
    let type: number = ratingMap.get('type') as number
    let value: Any = ratingMap.get('value')
    return type === 1 && value === true
  }

  async setMediaItem(mediaItem: Map<string, Any>) {
    try {
      let extrasMap: Map<string, Any> = mediaItem.get('extras') as Map<string, Any>;
      if (extrasMap != null) {
        if (extrasMap.has('mediaType')) {
          this.mediaType = extrasMap.get('mediaType') as avSession.AVSessionType
        }
      }
      let id: string = mediaItem.get('id') as string;
      if (!id) {
        throw new Error('mediaItem.id is required');
      }
      let index = this.queueItems.findIndex(item => item.description?.assetId === id);
      if (index != -1 && this.queueItems.length > 1) {
        //列表首
        if (index == 0) {
          this.avMetadata.nextAssetId = this.queueItems[index+1].description?.assetId

        }
        //列表尾
        else if (index == this.queueItems.length - 1) {
          this.avMetadata.previousAssetId = this.queueItems[index-1].description?.assetId
        }
        //中间
        else {
          this.avMetadata.nextAssetId = this.queueItems[index+1].description?.assetId
          this.avMetadata.previousAssetId = this.queueItems[index-1].description?.assetId
        }
      }
      this.avMetadata.assetId = id
      let title: string = mediaItem.get('title') as string
      let artUri: string = mediaItem.get('artUri') as string
      let artist: string = mediaItem.get('artist') as string
      let album: string = mediaItem.get('album') as string
      let duration: number = mediaItem.get('duration') as number
      if (title) {
        this.avMetadata.title = title
      }
      if (artUri) {
        this.avMetadata.mediaImage = artUri
      }
      if (artist) {
        this.avMetadata.artist = artist
      }
      if (album) {
        // AVMetadata.album（@since 10）；勿用 albumTitle（部分 SDK 声明不可见）
        this.avMetadata.album = album
      }
      if (mediaItem.has('duration')) {
        this.avMetadata.duration = duration
      }
      this.avMetadata.skipIntervals = this.fastForwardInterval
      this.isFavorite = this.favoriteFromMediaItem(mediaItem)
      Log.i(TAG, 'AudioService setMediaItem ' + JSON.stringify(this.avMetadata));
      // Stop already removed the control-center / notification player.
      // Keep the metadata for the next play, but do not bring that player back.
      if (this.sessionDismissed) {
        return
      }
      // A favorite toggle arrives as a new MediaItem (heart rating) without a
      // playback event; the last state is re-pushed with the new flag so the
      // control center heart follows it immediately. The cached state is
      // stamped even without a live session (createAVSession fails when the
      // context is not a UIAbility/ExtensionContext), so the flag is never
      // left stale for the next push.
      let playbackState: avSession.AVPlaybackState | null = this.lastPlaybackState
      if (playbackState != null) {
        playbackState.isFavorite = this.isFavorite
      }
      // Align with Android: recreate session when mediaType/controls change so lock screen shows matching controls
      await this.ensureAlignedSession()
      if (this.session != null) {
        await this.session.setAVMetadata(this.avMetadata)
        if (playbackState != null) {
          await this.session.setAVPlaybackState(playbackState)
        }
        await this.session.activate()
      }
    } catch (e) {
      Log.e(TAG, 'AudioService setMediaItem catch ' + JSON.stringify(e));
      throw new Error('setMediaItem failed: ' + JSON.stringify(e));
    }
  }

  /**
   * Map Dart (playing, processingState) onto the AVSession playback state.
   * Notification, control center, and lock screen advance the clock as
   * elapsedTime + (now - updateTime) * speed while the state is PLAY, and
   * the latter two also do so for BUFFERING. Reporting speed 0 stops that
   * clock but the skip buttons use the same speed, so fast-forward becomes
   * a zero step.
   * loading / buffering / error are reported as PAUSE: a source that never
   * becomes ready (unreachable URL, still loading) must not move the system
   * progress and timer. idle is not shown: setAVPlaybackState dismisses the
   * session instead. ready, completed, or an omitted state still follow
   * `playing`. The background task still follows the Dart playing flag.
   */
  static resolvePlaybackState(playing: boolean, processingState: number): avSession.PlaybackState {
    if (processingState == AudioProcessingState.idle ||
      processingState == AudioProcessingState.loading ||
      processingState == AudioProcessingState.buffering ||
      processingState == AudioProcessingState.error) {
      return avSession.PlaybackState.PLAYBACK_STATE_PAUSE
    }
    if (playing) {
      return avSession.PlaybackState.PLAYBACK_STATE_PLAY
    }
    return avSession.PlaybackState.PLAYBACK_STATE_PAUSE
  }

  async setAVPlaybackState(mediaItem: Map<string, Any>) {
    Log.i(TAG, `aVPlaybackState mediaItem JSON  : ${JSON.stringify(Array.from(mediaItem))}`);
    let aVPlaybackState: avSession.AVPlaybackState = {}
    try {
      let playing: boolean = mediaItem.get('playing') as boolean
      let processingState: number = mediaItem.get('processingState') as number;
      // Android removes the notification when playback becomes idle (stop).
      // Deactivate the AVSession so the control center and notification player
      // disappear, and ignore this update instead of pausing a still-visible card.
      if (processingState === AudioProcessingState.idle) {
        this.sessionDismissed = true
        this.stopContinuousTask()
        await this.destroySession()
        return
      }
      this.sessionDismissed = false
      aVPlaybackState.state = AudioService.resolvePlaybackState(playing, processingState)
      if (playing === true) {
        await this.startContinuousTask()
        //播放完成初始化进度条
      } else {
        this.stopContinuousTask()
      }

      let updatePosition = mediaItem.get('updatePosition') as number;
      let updateTimeValue: number = mediaItem.has('updateTime')
        ? (mediaItem.get('updateTime') as number) : new Date().getTime()
      // 不仅在播放状态下要更新卡片状态条，只要updatePosition有效都需要进行更新
      if (updatePosition != undefined && updatePosition != null) {
        aVPlaybackState.position = {
          elapsedTime: updatePosition,
          updateTime: updateTimeValue
        }
        //播放完成初始化进度条
      } else if (processingState == AudioProcessingState.completed) {
        aVPlaybackState.position = {
          elapsedTime: 0,
          updateTime: updateTimeValue
        }
      }

      // echo 适配补丁：Dart 侧 queueIndex 为 null 时 mediaItem.has('queueIndex') 仍为 true，
      // 直接赋值会在 API 26 上让 setAVPlaybackState 报 401（activeItemId 不能是 null）。
      if (mediaItem.has('queueIndex') && mediaItem.get('queueIndex') !== null &&
        mediaItem.get('queueIndex') !== undefined) {
        let queueIndex: number = mediaItem.get('queueIndex') as number
        aVPlaybackState.activeItemId = queueIndex
      }

      // Dart repeatMode: none=0, one=1, all=2, group=3
      // OHOS LoopMode: SEQUENCE=0, SINGLE=1, LIST=2, SHUFFLE=3
      let shuffleMode: number = mediaItem.has('shuffleMode')
        ? (mediaItem.get('shuffleMode') as number) : 0
      let repeatMode: number = mediaItem.has('repeatMode')
        ? (mediaItem.get('repeatMode') as number) : 0
      if (shuffleMode === 1 || shuffleMode === 2) {
        aVPlaybackState.loopMode = avSession.LoopMode.LOOP_MODE_SHUFFLE
      } else if (repeatMode === 1) {
        aVPlaybackState.loopMode = avSession.LoopMode.LOOP_MODE_SINGLE
      } else if (repeatMode === 2 || repeatMode === 3) {
        aVPlaybackState.loopMode = avSession.LoopMode.LOOP_MODE_LIST
      } else {
        aVPlaybackState.loopMode = avSession.LoopMode.LOOP_MODE_SEQUENCE
      }
      if (mediaItem.has('speed')) {
        let speed: number = mediaItem.get('speed') as number
        aVPlaybackState.speed = speed
      }
      // Dart PlaybackState carries no rating; the favorite icon follows the
      // heart rating of the current MediaItem instead.
      aVPlaybackState.isFavorite = this.isFavorite
      this.lastPlaybackState = aVPlaybackState
      // Parse controls/systemActions for command filtering and session-type alignment
      this.updateEnabledCommands(mediaItem)
      // Align with Android setState(controls):
      // OHOS needs a video session to show FF/rewind when those controls are present
      await this.ensureAlignedSession()
      if (this.session == null && playing === true) {
        await this.createSession();
      }
      // Diff-sync listeners after a controls/systemActions change (effective
      // when no session recreation was triggered), so favorite/repeat/etc.
      // buttons follow the Dart configuration dynamically (issue #40)
      this.syncEventListeners()
      Log.w(TAG, `aVPlaybackState  : ${JSON.stringify(aVPlaybackState)}`);
      // 平台限制字段：AVSession 不支持，仅记录日志避免静默丢弃
      if (mediaItem.has('bufferedPosition')) {
        Log.i(TAG, 'bufferedPosition ignored: AVSession has no buffered position field')
      }
      if (mediaItem.has('errorCode') || mediaItem.has('errorMessage')) {
        Log.i(TAG, 'errorCode/errorMessage ignored: AVSession has no error fields')
      }
      if (mediaItem.has('captioningEnabled')) {
        Log.i(TAG, 'captioningEnabled ignored: AVSession has no captioning API')
      }
      try {
        await this.session?.setAVPlaybackState(aVPlaybackState)
      } catch (e) {
        Log.w(TAG, 'setAVPlaybackState full catch ' + JSON.stringify(e) + ', retry minimal')
        const minimal: avSession.AVPlaybackState = {
          state: aVPlaybackState.state,
          position: aVPlaybackState.position,
          speed: 1,
        }
        await this.session?.setAVPlaybackState(minimal)
        Log.i(TAG, 'setAVPlaybackState minimal ok')
      }
      await this.session?.activate()
    } catch (e) {
      Log.e(TAG, 'AudioService setAVPlaybackState catch ' + JSON.stringify(e));
      throw new Error('setAVPlaybackState failed: ' + JSON.stringify(e));
    }

  }

  async startContinuousTask() {
    Log.d(TAG, `startContinuousTask`);
    if (this.isStartContinuousTask) {
      return;
    }
    let context = this.ability.context;
    let wantAgentInfo: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: context?.abilityInfo.bundleName,
          abilityName: context?.abilityInfo.name
        }
      ],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: 0,
      wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    };
    try {
      let wantAgentObj: WantAgent = await wantAgent.getWantAgent(wantAgentInfo)
      await backgroundTaskManager.startBackgroundRunning(
        context, backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK, wantAgentObj)
      this.isStartContinuousTask = true
      Log.d(TAG, `Succeeded in operationing startBackgroundRunning.`)
    } catch (e) {
      this.isStartContinuousTask = false
      let err = e as BusinessError
      Log.e(TAG, `startContinuousTask failed. Code is ${err.code}, message is ${err.message}`)
      throw new Error(`startContinuousTask failed: ${err.message}`)
    }
  }

  async stopContinuousTask() {
    Log.d(TAG, `stopContinuousTask`);
    if (!this.isStartContinuousTask) {
      return;
    }
    this.isStartContinuousTask = false;
    backgroundTaskManager.stopBackgroundRunning(this.ability.context).then(() => {
      Log.d(TAG, `Succeeded in operationing stopBackgroundRunning.`);
    }).catch((err: BusinessError) => {
      Log.e(TAG, `Failed to operation stopBackgroundRunning. Code is ${err.code}, message is ${err.message}`);
    });
  }

  /**
   * Safely coerce a Map value to number; return defaultValue when missing/invalid.
   */
  private asNumber(value: Any, defaultValue: number): number {
    if (value == null || value == undefined) {
      return defaultValue;
    }
    let parsed: number = value as number;
    if (Number.isNaN(parsed)) {
      return defaultValue;
    }
    return parsed;
  }

  /**
   * Parse Flutter setState controls/systemActions into the enabled command set.
   * When controls have never been provided (null), no filtering is applied.
   */
  private updateEnabledCommands(state: Map<string, Any>): void {
    let commands: Set<string> = new Set<string>();
    let hasControls: boolean = false;
    let rawControls: Any = state.get('controls');
    if (rawControls != null && rawControls != undefined) {
      let controls: Map<string, Any>[] = rawControls as Map<string, Any>[];
      controls.forEach((control: Map<string, Any>) => {
        this.addCommandForAction(commands, this.asNumber(control.get('action'), -1));
      })
      hasControls = true;
    }
    let rawSystemActions: Any = state.get('systemActions');
    if (rawSystemActions != null && rawSystemActions != undefined) {
      let systemActions: number[] = rawSystemActions as number[];
      systemActions.forEach((action: number) => {
        this.addCommandForAction(commands, action);
      })
      hasControls = true;
    }
    if (hasControls) {
      this.enabledCommands = commands;
    }
  }

  /**
   * Add the AVSession command(s) for a Dart MediaAction enum index.
   * playPause(9) maps to both play and pause; other actions map 1:1, except
   * play/pause which are always added as a pair (see below).
   */
  private addCommandForAction(commands: Set<string>, action: number): void {
    if (action === 9) {
      commands.add('play');
      commands.add('pause');
      return;
    }
    let command: string | null = this.actionToCommand(action);
    if (command === 'play' || command === 'pause') {
      // The OHOS play/pause is a single controller button that sends 'play'
      // or 'pause' according to its own view of the playback state, so both
      // commands must stay valid at all times. Dart's canonical
      // `if (playing) MediaControl.pause else MediaControl.play` conditional
      // control flips only one of them per broadcast; registering just one
      // leaves the button dead in the other state (verified on device:
      // del play / add pause on every play toggle, taps then no-op).
      commands.add('play');
      commands.add('pause');
      return;
    }
    if (command != null) {
      commands.add(command);
    }
  }

  /**
   * Map Dart MediaAction enum index to AVSession command name.
   */
  private actionToCommand(action: number): string | null {
    switch (action) {
      case 0:
        return 'stop';
      case 1:
        return 'pause';
      case 2:
        return 'play';
      case 3:
        return 'rewind';
      case 4:
        return 'playPrevious';
      case 5:
        return 'playNext';
      case 6:
        return 'fastForward';
      case 7:
        // Dart has no favorite-specific MediaAction; setRating is the closest
        // match (and acts as the switch to show the favorite button on demand)
        return 'toggleFavorite';
      case 8:
        return 'seek';
      case 18:
        return 'setLoopMode';
      case 21:
        return 'shuffle';
      case 24:
        return 'setSpeed';
      default:
        return null;
    }
  }

  /**
   * Whether a command is enabled:
   * - when controls are not set (null), all commands are enabled by default;
   * - when controls are set, only commands in the set are allowed
   *   (repeat/shuffle/favorite included — they follow Dart's config, issue #40).
   */
  private isCommandEnabled(command: string): boolean {
    if (this.enabledCommands == null) {
      return true;
    }
    return this.enabledCommands.has(command);
  }

  /**
   * Resolve AVSession type for lock-screen controls, matching Android "controls decide buttons":
   * - MediaItem.extras.mediaType=video → video
   * - controls include fastForward/rewind → video (OHOS shows FF/rewind only on video sessions)
   * - otherwise keep mediaType (default: audio)
   */
  private resolveDesiredSessionType(): avSession.AVSessionType {
    // echo 适配补丁：有声书是纯音频。上游在出现 fastForward/rewind 时会切成 'video'
    // session，但 HarmonyOS 模拟器/普通应用无法创建 video session（6600101/401），
    // 导致锁屏播控整块失效。这里只有真的在放视频时才用 'video'。
    if (this.mediaType === 'video') {
      return 'video';
    }
    return 'audio';
  }

  /**
   * Recreate AVSession when the desired session type differs from the current one.
   * createAVSession type is immutable after creation; only destroy + recreate works.
   */
  private async ensureAlignedSession(): Promise<void> {
    let desired: avSession.AVSessionType = this.resolveDesiredSessionType();
    if (this.session != null && this.activeSessionType === desired) {
      return;
    }
    Log.i(TAG, `ensureAlignedSession recreate session: ${this.activeSessionType} -> ${desired}`);
    await this.createSession(desired);
  }

  /**
   * True once the async createSession (including the one fired by the
   * constructor) has finished and left a usable session. Lets callers wait on
   * the real state instead of guessing a delay.
   */
  isSessionReady(): boolean {
    return this.session != null && !this.isCreatingSession;
  }

  /**
   * The playback state object last handed to the AVSession (setMediaItem
   * re-pushes it with a new favorite flag), or null before the first state
   * and after the session is destroyed. Read-only, so tests can assert on
   * what was written.
   */
  getLastPlaybackState(): avSession.AVPlaybackState | null {
    return this.lastPlaybackState
  }

  // Create session; falls back to mediaType when sessionType is omitted
  async createSession(sessionType?: avSession.AVSessionType) {
    // 防重入：避免在前一次 createSession 完成前重复调用导致创建多个 AVSession
    if (this.isCreatingSession) {
      return;
    }
    this.isCreatingSession = true;
    const epoch = ++this.sessionEpoch;
    let type: avSession.AVSessionType = sessionType ?? this.resolveDesiredSessionType();
    try {
      if (this.session != null) {
        this.unregisterListeners();
        try {
          await this.session.deactivate();
        } catch (e) {
          Log.w(TAG, 'createSession deactivate catch ' + JSON.stringify(e));
        }
        try {
          await this.session.destroy();
        } catch (e) {
          Log.w(TAG, 'createSession destroy catch ' + JSON.stringify(e));
        }
        this.session = null;
        this.activeSessionType = null;
      }
      const created = await avSession.createAVSession(this.ability.context, 'SESSION_NAME', type);
      if (epoch !== this.sessionEpoch) {
        created.destroy().catch(() => {});
        return;
      }
      this.session = created;
      this.activeSessionType = type;
      // echo 适配补丁：实时朗读等场景没有 MediaItem，avMetadata 缺 assetId/title 时
      // setAVMetadata 在 API 26 上会报 401，系统因此不渲染媒体卡。这里补默认值。
      // echo 适配补丁：API 26 对 AVMetadata 字段校验很严，插件的完整 metadata 里
      // 某个字段（duration/mediaImage/...）会触发 401，导致媒体卡不显示。
      // 先用最小元数据验证链路，成功后再按需补字段。
      const src: avSession.AVMetadata = this.avMetadata;
      const minimal: avSession.AVMetadata = {
        assetId: (src.assetId !== undefined && src.assetId !== null && src.assetId !== '')
          ? src.assetId : 'echo',
        title: (src.title !== undefined && src.title !== null && src.title !== '')
          ? src.title : '回声',
        artist: (src.artist !== undefined && src.artist !== null && src.artist !== '')
          ? src.artist : '回声',
      };
      try {
        await this.session.setAVMetadata(minimal)
        Log.i(TAG, 'minimal metadata ok')
      } catch (e) {
        Log.w(TAG, 'setAVMetadata catch ' + JSON.stringify(e));
      }
      if (this.queueItems.length > 0) {
        try {
          await this.session.setAVQueueItems(this.queueItems)
        } catch (e) {
          Log.w(TAG, 'setAVQueueItems catch ' + JSON.stringify(e));
        }
      }
      if (this.session === null || epoch !== this.sessionEpoch) {
        Log.w(TAG, 'session destroyed during create, skip activate')
        return;
      }
      try {
        await this.session.activate()
        Log.i(TAG, 'activate ok id=' + this.session.sessionId)
      } catch (e) {
        Log.w(TAG, 'activate catch: ' + JSON.stringify(e) + ' msg=' + (e as Error).message +
          ' name=' + (e as Error).name + ' sessionNull=' + (this.session === null))
        // 首次 activate 可能因为会话刚创建而失败，重试一次
        await new Promise<void>((resolve: () => void) => setTimeout(resolve, 200));
        try {
          await this.session.activate()
          Log.i(TAG, 'activate retry ok')
        } catch (e2) {
          Log.w(TAG, 'activate retry err: ' + JSON.stringify(e2) + ' sessionNull=' + (this.session === null))
        }
      }
      if (this.lastPlaybackState !== null) {
        try {
          await this.session.setAVPlaybackState(this.lastPlaybackState)
        } catch (e) {
          Log.w(TAG, 'setAVPlaybackState after activate catch ' + JSON.stringify(e) + ', retry minimal');
          const st = this.lastPlaybackState;
          const minimalState: avSession.AVPlaybackState = {
            state: st.state,
            position: st.position,
            speed: 1,
          };
          try {
            await this.session.setAVPlaybackState(minimalState)
            Log.i(TAG, 'post-activate minimal state ok')
          } catch (e2) {
            Log.w(TAG, 'post-activate minimal state err ' + JSON.stringify(e2))
          }
        }
      }
      //监听事件
      this.setListenerForMesFromController(this.session)
      Log.i(TAG, `session create done : sessionId : ${this.session.sessionId}, type : ${type}`);
    } catch (e) {
      this.activeSessionType = null;
      Log.e(TAG, 'createSession err ' + JSON.stringify(e));
    } finally {
      this.isCreatingSession = false;
    }
  }

  private unregisterListeners(): void {
    if (this.session != null) {
      let session: avSession.AVSession = this.session
      this.registeredCommands.forEach((command: string) => {
        this.offListener(session, command)
      })
    }
    this.registeredCommands.clear()
  }

  release() {
    this.destroySession()
    try {
      // 清空回调引用，打破 AudioService → session → callbacks → this 闭包循环
      this.sessionCallback = null
      // 回调属性替换为 no-op，释放对 this 的强引用语义（off 后不再被 session 持有）
      this.playCallback = () => {}
      this.pauseCallback = () => {}
      this.stopCallback = () => {}
      this.playNextCallback = () => {}
      this.playPreviousCallback = () => {}
      this.fastForwardCallback = () => {}
      this.rewindCallback = () => {}
      this.seekCallback = (time: number) => {
        Log.d(TAG, `noop seek ${time}`)
      }
      this.setSpeedCallback = (speed: number) => {
        Log.d(TAG, `noop speed ${speed}`)
      }
      this.setLoopModeCallback = (mode: avSession.LoopMode) => {
        Log.d(TAG, `noop loopMode ${mode}`)
      }
      this.toggleFavoriteCallback = (assetId: string) => {
        Log.d(TAG, `noop favorite ${assetId}`)
      }
      this.enabledCommands = null
      this.isFavorite = false
      this.lastPlaybackState = null
      this.mediaType = 'audio'
      // 清理持久化队列数据，释放 AVQueueItem 持有的 AVMediaDescription 引用
      this.queueItems = []
      this.originalQueue = []
      this.shuffledQueue = []
      this.currentQueueIndex = 0
      this.shuffleMode = 0
      this.avMetadata = {
        assetId: '0'
      }
    } catch (e) {
      Log.e(TAG, 'release catch ' + JSON.stringify(e));
    }
  }

  /**
   * Destroys only the AVSession, keeping instance state (sessionCallback, event callbacks,
   * avMetadata, queueItems). Used by stopService: Dart-side configure is sent only once at
   * init, so the instance must not be destroyed; on next playback setAVPlaybackState →
   * createSession lazily rebuilds the session with the retained metadata.
   */
  async destroySession(): Promise<void> {
    this.sessionEpoch++
    try {
      // Unregister all event listeners (symmetric on/off with predefined callback refs)
      this.unregisterListeners()
      // Capture before any await so release() can continue while teardown runs.
      const sessionToRelease = this.session
      this.session = null
      this.activeSessionType = null
      // The session that received the last state is gone; setMediaItem must not
      // re-push it to the session rebuilt by the next playback state.
      this.lastPlaybackState = null
      if (sessionToRelease !== null) {
        const activeSession: avSession.AVSession = sessionToRelease
        try {
          // STOP then deactivate is what removes the control-center and
          // notification player. A paused card stays on screen.
          let stopped: avSession.AVPlaybackState = {
            state: avSession.PlaybackState.PLAYBACK_STATE_STOP,
            position: {
              elapsedTime: 0,
              updateTime: new Date().getTime()
            }
          }
          await activeSession.setAVPlaybackState(stopped)
        } catch (err) {
          let error = err as BusinessError
          Log.e(TAG, `destroySession stop state failed: code=${error.code}, msg=${error.message}`)
        }
        try {
          await activeSession.deactivate()
        } catch (err) {
          let error = err as BusinessError
          Log.e(TAG, `destroySession deactivate failed: code=${error.code}, msg=${error.message}`)
        }
        try {
          await activeSession.destroy()
        } catch (err) {
          let error = err as BusinessError
          Log.e(TAG, `destroySession destroy failed: code=${error.code}, msg=${error.message}`)
        }
      }
      this.stopContinuousTask()
    } catch (e) {
      Log.e(TAG, 'destroySession catch ' + JSON.stringify(e));
    }
  }

  setListenerForMesFromController(session: avSession.AVSession) {
    // The OHOS media control center shows a button for every registered
    // listener: register only the commands enabled by the Dart
    // controls/systemActions; disabled ones (e.g. favorite/repeat) are not
    // registered and therefore not shown (issue #40). Register via the
    // predefined callback references so on/off stay symmetric and precisely
    // cancellable.
    let desired: Set<string> = this.desiredListenerCommands()
    desired.forEach((command: string) => {
      this.onListener(session, command)
    })
    this.registeredCommands = desired
  }

  /**
   * The desired set of listener commands: when enabledCommands is null (no
   * Dart configuration received yet), all commands are registered.
   * shuffle has no dedicated listener: SHUFFLE is one of the LoopMode values
   * and shares the loop button with setLoopMode.
   */
  private desiredListenerCommands(): Set<string> {
    let desired: Set<string> = new Set<string>()
    LISTENER_COMMANDS.forEach((command: string) => {
      if (this.isCommandEnabled(command)) {
        desired.add(command)
      }
    })
    if (!desired.has('setLoopMode') && this.isCommandEnabled('shuffle')) {
      desired.add('setLoopMode')
    }
    return desired
  }

  /**
   * Diff-sync listeners after the Dart controls/systemActions change:
   * removed commands are unregistered (button hidden) and added commands are
   * registered (button shown).
   */
  private syncEventListeners(): void {
    if (this.session == null) {
      return
    }
    let session: avSession.AVSession = this.session
    let desired: Set<string> = this.desiredListenerCommands()
    let toRemove: string[] = []
    this.registeredCommands.forEach((command: string) => {
      if (!desired.has(command)) {
        toRemove.push(command)
      }
    })
    toRemove.forEach((command: string) => {
      this.offListener(session, command)
      this.registeredCommands.delete(command)
    })
    desired.forEach((command: string) => {
      if (!this.registeredCommands.has(command)) {
        this.onListener(session, command)
        this.registeredCommands.add(command)
      }
    })
  }

  private onListener(session: avSession.AVSession, command: string): void {
    switch (command) {
      case 'play':
        session.on('play', this.playCallback)
        break
      case 'pause':
        session.on('pause', this.pauseCallback)
        break
      case 'stop':
        session.on('stop', this.stopCallback)
        break
      case 'playNext':
        session.on('playNext', this.playNextCallback)
        break
      case 'playPrevious':
        session.on('playPrevious', this.playPreviousCallback)
        break
      case 'fastForward':
        session.on('fastForward', this.fastForwardCallback)
        break
      case 'rewind':
        session.on('rewind', this.rewindCallback)
        break
      case 'seek':
        session.on('seek', this.seekCallback)
        break
      case 'setSpeed':
        session.on('setSpeed', this.setSpeedCallback)
        break
      case 'setLoopMode':
        session.on('setLoopMode', this.setLoopModeCallback)
        break
      case 'toggleFavorite':
        session.on('toggleFavorite', this.toggleFavoriteCallback)
        break
      default:
        break
    }
  }

  private offListener(session: avSession.AVSession, command: string): void {
    switch (command) {
      case 'play':
        session.off('play', this.playCallback)
        break
      case 'pause':
        session.off('pause', this.pauseCallback)
        break
      case 'stop':
        session.off('stop', this.stopCallback)
        break
      case 'playNext':
        session.off('playNext', this.playNextCallback)
        break
      case 'playPrevious':
        session.off('playPrevious', this.playPreviousCallback)
        break
      case 'fastForward':
        session.off('fastForward', this.fastForwardCallback)
        break
      case 'rewind':
        session.off('rewind', this.rewindCallback)
        break
      case 'seek':
        session.off('seek', this.seekCallback)
        break
      case 'setSpeed':
        session.off('setSpeed', this.setSpeedCallback)
        break
      case 'setLoopMode':
        session.off('setLoopMode', this.setLoopModeCallback)
        break
      case 'toggleFavorite':
        session.off('toggleFavorite', this.toggleFavoriteCallback)
        break
      default:
        break
    }
  }

  // 派发无参会话事件（统一日志 + 异常捕获）
  private dispatchSessionEvent(type: string): void {
    Log.i(TAG, `on ${type} , do ${type} task`);
    try {
      if (this.sessionCallback && this.isCommandEnabled(type)) {
        this.sessionCallback({ type: type })
      }
    } catch (e) {
      Log.e(TAG, `sessionCallback ${type} catch ` + JSON.stringify(e));
    }
  }

  // 派发带参会话事件
  private dispatchSessionEventWithParam(type: string, params: number | string): void {
    Log.i(TAG, `on ${type} , param is ${params}`);
    try {
      // Map plugin event name to MediaAction command name used by enabledCommands
      let command: string = type === 'setShuffleMode' ? 'shuffle' : type
      if (this.sessionCallback && this.isCommandEnabled(command)) {
        this.sessionCallback({ type: type, params: params })
      }
    } catch (e) {
      Log.e(TAG, `sessionCallback ${type} catch ` + JSON.stringify(e));
    }
  }


  // 在类方法部分添加（在 release() 方法之前）

  // 获取随机播放模式 - 必须返回 number 类型
  getShuffleMode(): number {
    return this.shuffleMode;
  }

  // 设置随机播放模式
  // 设置随机播放模式
  setShuffleMode(enabled: number): void {
    Log.i(TAG, `AudioService setShuffleMode: ${enabled}`);
    this.shuffleMode = enabled;
    if (enabled === 1) {
      Log.i(TAG, '启用随机播放，打乱播放列表');
      this.shufflePlaylist();
    } else {
      Log.i(TAG, '禁用随机播放，恢复原始播放列表');
      this.restoreOriginalPlaylist();
    }
    Log.i(TAG, `随机播放模式设置完成，当前模式: ${this.shuffleMode}`);
  }

  // 获取下一首歌曲索引
  getNextTrackIndex(): number {
    const currentQueue = this.getCurrentQueue();
    if (currentQueue.length === 0) return 0;

    if (this.shuffleMode === 1) {
      // 随机模式：返回随机索引
      return Math.floor(Math.random() * currentQueue.length);
    } else {
      // 正常模式：返回下一首
      return (this.currentQueueIndex + 1) % currentQueue.length;
    }
  }

  // 获取上一首歌曲索引
  getPreviousTrackIndex(): number {
    const currentQueue = this.getCurrentQueue();
    if (currentQueue.length === 0) return 0;

    if (this.shuffleMode === 1) {
      // 随机模式：返回随机索引
      return Math.floor(Math.random() * currentQueue.length);
    } else {
      // 正常模式：返回上一首
      return this.currentQueueIndex === 0 ? currentQueue.length - 1 : this.currentQueueIndex - 1;
    }
  }

  // 打乱播放列表
  private shufflePlaylist(): void {
    if (this.originalQueue.length === 0) {
      this.originalQueue = [...this.queueItems];
    }

    this.shuffledQueue = [...this.originalQueue];
    // Fisher-Yates 洗牌算法
    for (let i = this.shuffledQueue.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      const temp = this.shuffledQueue[i];
      this.shuffledQueue[i] = this.shuffledQueue[j];
      this.shuffledQueue[j] = temp;
    }

    this.queueItems = this.shuffledQueue;
    this.currentQueueIndex = 0;
  }

  // 恢复原始播放列表
  private restoreOriginalPlaylist(): void {
    if (this.originalQueue.length > 0) {
      this.queueItems = [...this.originalQueue];
      this.currentQueueIndex = 0;
    }
  }

  // 获取当前播放列表
  getCurrentQueue(): avSession.AVQueueItem[] {
    return this.shuffleMode === 1 ? this.shuffledQueue : this.originalQueue;
  }

}


export interface ServiceListener {

  // onLoadChildren(): void
  //
  // onLoadItem(): void
  //
  // onSearch(): void
  //
  // onClick(): void
  //
  // onPrepare(): void
  //
  // onPrepareFromMediaId(): void
  //
  // onPrepareFromSearch(): void
  //
  // onPrepareFromUri(): void
  //
  onPlay(): void

  //
  // onPlayFromMediaId(): void
  //
  // onPlayFromSearch(): void
  //
  // onPlayFromUri(): void
  //
  // onSkipToQueueItem(): void
  //
  onPause(): void

  //
  onSkipToNext(): void

  //
  onSkipToPrevious(): void

  //
  onFastForward(): void

  //
  onRewind(): void

  //
  onStop(): void

  //
  onSeekTo(pos: number): void

  //
  // onSetRating(): void

  //循环模式
  onSetRepeatMode(repeatMode: number): void

  //随机模式
  onSetShuffleMode(shuffleMode: number): void

  //
  // onCustomAction(): void
  //
  // onAddQueueItem(): void
  //
  // onAddQueueItemAt(): void
  //
  // onRemoveQueueItem(): void
  //
  // onRemoveQueueItemAt(): void

  //调整播放速度
  onSetPlaybackSpeed(speed: number): void

  // 收藏切换（AVSession toggleFavorite）
  onToggleFavorite(assetId: string): void

  //
  // onSetCaptioningEnabled(): void
  //
  // onSetVolumeTo(): void
  //
  // onAdjustVolume(): void
  //
  // onPlayMediaItem(): void
  //
  // onTaskRemoved(): void
  //
  // onClose(): void
  //
  // onDestroy(): void
}
