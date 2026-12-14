import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../features/auth/auth_controller.dart';
import '../api/echo_api.dart';
import '../api/models.dart';
import '../media/cover_cache.dart';
import '../offline/offline_store.dart';
import '../stats/stats_store.dart';
import '../storage/progress_store.dart';
import '../sync/progress_sync_service.dart';
import 'audio_service_engine.dart';
import 'srt_parser.dart';

/// 底层音频播放引擎抽象：生产环境由 [JustAudioEngine] 或
/// [AudioServiceEngine]（audio_service 后台媒体）驱动，
/// 测试环境可注入 [FakeAudioEngine] 进行确定性断言。
abstract class AudioEngine {
  Stream<Duration> get positionStream;
  Stream<bool> get playingStream;
  Stream<void> get completedStream;

  /// [mediaTitle]/[mediaArtist]/[mediaDuration] 供系统媒体通知
  /// （锁屏/通知栏：书名 + 章节名 + 进度条）。
  Future<void> setSource(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    Duration initialPosition = Duration.zero,
    String? mediaTitle,
    String? mediaArtist,
    Duration? mediaDuration,
    String? mediaArtUrl,
  });

  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Future<void> setVolume(double volume);
  Future<void> dispose();
}

/// 系统播控（锁屏/通知栏/耳机按键）请求流：由支持后台媒体的引擎实现。
/// 控制器把"上一首/下一首"映射为章节切换，把快进/快退映射为 ±15s（支持跨块边界），
/// 并感知系统或耳机主动发起的播放/暂停指令。
abstract class LockScreenControls {
  Stream<void> get skipToNextRequests;
  Stream<void> get skipToPreviousRequests;
  Stream<void> get fastForwardRequests;
  Stream<void> get rewindRequests;
  Stream<void> get playRequests;
  Stream<void> get pauseRequests;
}

/// 支持原生无缝队列播放的音频引擎接口（用于边看边读连续播放，避免句间停播导致锁屏中断）。
abstract class QueueAudioEngine {
  Stream<int?> get queueIndexStream;

  Future<void> setQueueSource(
    List<Uri> uris, {
    int initialIndex = 0,
    String? mediaTitle,
    String? mediaArtist,
    String? mediaArtUrl,
  });

  Future<void> appendQueueSource(Uri uri);

  Future<void> seekToQueueIndex(int index);

  Future<void> updateQueueMetadata({
    String? mediaTitle,
    String? mediaArtist,
    String? mediaArtUrl,
  });
}

/// 基于 just_audio 的生产音频引擎（支持携带 Bearer Authorization 头）。
class JustAudioEngine implements AudioEngine, QueueAudioEngine {
  JustAudioEngine({AudioPlayer? player}) : _player = player ?? AudioPlayer();

  final AudioPlayer _player;
  // ignore: deprecated_member_use
  ConcatenatingAudioSource? _playlist;

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<bool> get playingStream => _player.playingStream;

  @override
  Stream<void> get completedStream => _player.processingStateStream
      .where((s) => s == ProcessingState.completed)
      .map((_) {});

  @override
  Stream<int?> get queueIndexStream =>
      _player.currentIndexStream.where((_) => _playlist != null);

  @override
  Future<void> setSource(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    Duration initialPosition = Duration.zero,
    String? mediaTitle,
    String? mediaArtist,
    Duration? mediaDuration,
    String? mediaArtUrl,
  }) async {
    _playlist = null;
    final source = AudioSource.uri(
      uri,
      headers: headers.isEmpty ? null : headers,
    );
    await _player.setAudioSource(source, initialPosition: initialPosition);
  }

  @override
  Future<void> setQueueSource(
    List<Uri> uris, {
    int initialIndex = 0,
    String? mediaTitle,
    String? mediaArtist,
    String? mediaArtUrl,
  }) async {
    if (uris.isEmpty) return;
    final safeIdx = initialIndex.clamp(0, uris.length - 1);
    // ignore: deprecated_member_use
    final playlist = ConcatenatingAudioSource(
      useLazyPreparation: true,
      children: uris.map((u) => AudioSource.uri(u)).toList(),
    );
    _playlist = playlist;
    await _player.setAudioSource(
      playlist,
      initialIndex: safeIdx,
      initialPosition: Duration.zero,
    );
  }

  @override
  Future<void> appendQueueSource(Uri uri) async {
    final playlist = _playlist;
    if (playlist == null) return;
    final targetIndex = playlist.length;
    await playlist.add(AudioSource.uri(uri));
    if (_player.processingState == ProcessingState.completed &&
        _player.playing) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (_playlist == playlist &&
          _player.processingState == ProcessingState.completed &&
          _player.playing &&
          (_player.currentIndex ?? -1) < targetIndex) {
        await _player.seek(Duration.zero, index: targetIndex);
        unawaited(_player.play().catchError((Object _) {}));
      }
    }
  }

  @override
  Future<void> seekToQueueIndex(int index) async {
    if (_playlist == null) return;
    await _player.seek(Duration.zero, index: index);
  }

  @override
  Future<void> updateQueueMetadata({
    String? mediaTitle,
    String? mediaArtist,
    String? mediaArtUrl,
  }) async {}

  @override
  Future<void> play() async {
    unawaited(_player.play().catchError((Object _) {}));
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    _playlist = null;
    await _player.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> setVolume(double volume) =>
      _player.setVolume(volume.clamp(0.0, 1.0));

  @override
  Future<void> dispose() async {
    _playlist = null;
    await _player.dispose();
  }
}

/// 纯内存音频引擎：供单元测试与 Widget 测试驱动分块续播、跨块跳转、锁屏播控与字幕同步。
class FakeAudioEngine
    implements AudioEngine, LockScreenControls, QueueAudioEngine {
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<bool> _playingController =
      StreamController<bool>.broadcast();
  final StreamController<void> _completedController =
      StreamController<void>.broadcast();
  final StreamController<int?> _queueIndexController =
      StreamController<int?>.broadcast();
  final StreamController<void> _skipNextController =
      StreamController<void>.broadcast();
  final StreamController<void> _skipPrevController =
      StreamController<void>.broadcast();
  final StreamController<void> _fastForwardController =
      StreamController<void>.broadcast();
  final StreamController<void> _rewindController =
      StreamController<void>.broadcast();
  final StreamController<void> _playController =
      StreamController<void>.broadcast();
  final StreamController<void> _pauseController =
      StreamController<void>.broadcast();

  Uri? lastUri;
  Map<String, String> lastHeaders = const <String, String>{};
  String? lastMediaArtUrl;
  String? lastMediaTitle;
  String? lastMediaArtist;
  Duration? lastMediaDuration;
  Duration position = Duration.zero;
  bool playing = false;
  double speed = 1.0;
  double volume = 1.0;
  int stopCount = 0;

  final List<Uri> queueUris = <Uri>[];
  int currentQueueIndex = 0;
  bool _queueCompletedWaiting = false;
  int setQueueCalls = 0;
  int appendQueueCalls = 0;
  int metadataUpdateCalls = 0;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<bool> get playingStream => _playingController.stream;

  @override
  Stream<void> get completedStream => _completedController.stream;

  @override
  Stream<int?> get queueIndexStream => _queueIndexController.stream;

  @override
  Stream<void> get skipToNextRequests => _skipNextController.stream;

  @override
  Stream<void> get skipToPreviousRequests => _skipPrevController.stream;

  @override
  Stream<void> get fastForwardRequests => _fastForwardController.stream;

  @override
  Stream<void> get rewindRequests => _rewindController.stream;

  @override
  Stream<void> get playRequests => _playController.stream;

  @override
  Stream<void> get pauseRequests => _pauseController.stream;

  @override
  Future<void> setSource(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    Duration initialPosition = Duration.zero,
    String? mediaTitle,
    String? mediaArtist,
    Duration? mediaDuration,
    String? mediaArtUrl,
  }) async {
    queueUris.clear();
    currentQueueIndex = 0;
    _queueCompletedWaiting = false;
    lastUri = uri;
    lastHeaders = headers;
    lastMediaTitle = mediaTitle;
    lastMediaArtist = mediaArtist;
    lastMediaDuration = mediaDuration;
    lastMediaArtUrl = mediaArtUrl;
    position = initialPosition;
    _positionController.add(position);
  }

  @override
  Future<void> setQueueSource(
    List<Uri> uris, {
    int initialIndex = 0,
    String? mediaTitle,
    String? mediaArtist,
    String? mediaArtUrl,
  }) async {
    if (uris.isEmpty) return;
    setQueueCalls++;
    final safeIdx = initialIndex.clamp(0, uris.length - 1);
    await setSource(
      uris[safeIdx],
      mediaTitle: mediaTitle,
      mediaArtist: mediaArtist,
      mediaArtUrl: mediaArtUrl,
    );
    queueUris
      ..clear()
      ..addAll(uris);
    currentQueueIndex = safeIdx;
    _queueCompletedWaiting = false;
    _queueIndexController.add(currentQueueIndex);
  }

  @override
  Future<void> appendQueueSource(Uri uri) async {
    appendQueueCalls++;
    queueUris.add(uri);
    if (playing &&
        _queueCompletedWaiting &&
        currentQueueIndex + 1 < queueUris.length) {
      _queueCompletedWaiting = false;
      currentQueueIndex++;
      lastUri = queueUris[currentQueueIndex];
      position = Duration.zero;
      _positionController.add(position);
      _queueIndexController.add(currentQueueIndex);
    }
  }

  @override
  Future<void> seekToQueueIndex(int index) async {
    if (index < 0 || index >= queueUris.length) return;
    currentQueueIndex = index;
    lastUri = queueUris[index];
    position = Duration.zero;
    _queueCompletedWaiting = false;
    _positionController.add(position);
    _queueIndexController.add(currentQueueIndex);
  }

  @override
  Future<void> updateQueueMetadata({
    String? mediaTitle,
    String? mediaArtist,
    String? mediaArtUrl,
  }) async {
    metadataUpdateCalls++;
    lastMediaTitle = mediaTitle;
    lastMediaArtist = mediaArtist;
    lastMediaArtUrl = mediaArtUrl;
  }

  @override
  Future<void> play() async {
    playing = true;
    _playingController.add(true);
  }

  @override
  Future<void> pause() async {
    playing = false;
    _playingController.add(false);
  }

  @override
  Future<void> stop() async {
    stopCount++;
    queueUris.clear();
    currentQueueIndex = 0;
    _queueCompletedWaiting = false;
    playing = false;
    _playingController.add(false);
  }

  @override
  Future<void> seek(Duration target) async {
    position = target;
    _positionController.add(position);
  }

  @override
  Future<void> setSpeed(double targetSpeed) async {
    speed = targetSpeed;
  }

  @override
  Future<void> setVolume(double targetVolume) async {
    volume = targetVolume.clamp(0.0, 1.0);
  }

  /// 测试辅助：推进播放位置。
  void emitPosition(Duration next) {
    position = next;
    _positionController.add(next);
  }

  /// 测试辅助：模拟当前分块播放完毕；在队列模式下自动滑入下一条，到尾时触发 completedStream。
  void emitCompleted() {
    if (queueUris.isNotEmpty) {
      if (currentQueueIndex + 1 < queueUris.length) {
        currentQueueIndex++;
        lastUri = queueUris[currentQueueIndex];
        position = Duration.zero;
        _positionController.add(position);
        _queueIndexController.add(currentQueueIndex);
        return;
      }
      _queueCompletedWaiting = true;
      _completedController.add(null);
      return;
    }
    _completedController.add(null);
  }

  /// 测试辅助：模拟锁屏快进 15s / 快退 15s / 切章。
  void emitFastForward() => _fastForwardController.add(null);
  void emitRewind() => _rewindController.add(null);
  void emitSkipNext() => _skipNextController.add(null);
  void emitSkipPrevious() => _skipPrevController.add(null);
  void emitExternalPlay() => _playController.add(null);
  void emitExternalPause() => _pauseController.add(null);

  @override
  Future<void> dispose() async {
    await _positionController.close();
    await _playingController.close();
    await _completedController.close();
    await _queueIndexController.close();
    await _skipNextController.close();
    await _skipPrevController.close();
    await _fastForwardController.close();
    await _rewindController.close();
    await _playController.close();
    await _pauseController.close();
  }
}

/// 分块播放器完整不可变状态。
@immutable
class ChunkedPlayerState {
  const ChunkedPlayerState({
    this.audiobook,
    this.chunks = const <ChapterChunk>[],
    this.currentChunkIndex = 0,
    this.positionMs = 0,
    this.isPlaying = false,
    this.isLoading = false,
    this.speed = 1.0,
    this.volume = 1.0,
    this.cues = const <SrtCue>[],
    this.activeCueIndex = -1,
    this.error,
    this.sleepUntil,
    this.isSkimming = false,
  });

  final AudiobookInfo? audiobook;
  final List<ChapterChunk> chunks;
  final int currentChunkIndex;
  final int positionMs;
  final bool isPlaying;
  final bool isLoading;
  final double speed;
  final double volume;
  final List<SrtCue> cues;
  final int activeCueIndex;
  final String? error;

  /// 睡眠定时到点时刻（null = 未启用）。UI 显示"至 HH:mm"。
  final DateTime? sleepUntil;

  /// 跨章略读模式（每章预览 30s 自动切下一章）。
  final bool isSkimming;

  bool get hasBook => audiobook != null && chunks.isNotEmpty;

  ChapterChunk? get currentChunk =>
      (currentChunkIndex >= 0 && currentChunkIndex < chunks.length)
      ? chunks[currentChunkIndex]
      : null;

  bool get hasPreviousChunk => currentChunkIndex > 0;
  bool get hasNextChunk => currentChunkIndex + 1 < chunks.length;

  int get currentChunkDurationMs {
    final chunk = currentChunk;
    if (chunk == null) return 0;
    return (chunk.durationS * 1000).round();
  }

  int get totalDurationMs {
    if (chunks.isNotEmpty) {
      final last = chunks.last;
      if (last.endS > 0) return (last.endS * 1000).round();
      final sum = chunks.fold<double>(0, (acc, c) => acc + c.durationS);
      if (sum > 0) return (sum * 1000).round();
    }
    return ((audiobook?.durationS ?? 0) * 1000).round();
  }

  int get globalPositionMs {
    final chunk = currentChunk;
    if (chunk == null) return positionMs;
    return (chunk.startS * 1000).round() + positionMs;
  }

  SrtCue? get activeCue => (activeCueIndex >= 0 && activeCueIndex < cues.length)
      ? cues[activeCueIndex]
      : null;

  ChunkedPlayerState copyWith({
    AudiobookInfo? audiobook,
    List<ChapterChunk>? chunks,
    int? currentChunkIndex,
    int? positionMs,
    bool? isPlaying,
    bool? isLoading,
    double? speed,
    double? volume,
    List<SrtCue>? cues,
    int? activeCueIndex,
    String? error,
    bool clearError = false,
    DateTime? sleepUntil,
    bool clearSleepUntil = false,
    bool? isSkimming,
  }) {
    return ChunkedPlayerState(
      audiobook: audiobook ?? this.audiobook,
      chunks: chunks ?? this.chunks,
      currentChunkIndex: currentChunkIndex ?? this.currentChunkIndex,
      positionMs: positionMs ?? this.positionMs,
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      speed: speed ?? this.speed,
      volume: volume ?? this.volume,
      cues: cues ?? this.cues,
      activeCueIndex: activeCueIndex ?? this.activeCueIndex,
      error: clearError ? null : (error ?? this.error),
      sleepUntil: clearSleepUntil ? null : (sleepUntil ?? this.sleepUntil),
      isSkimming: isSkimming ?? this.isSkimming,
    );
  }
}

/// 分块播放控制器：
/// - 驱动 `manifest.json` 分章清单（单块 ≤30 分钟，独立音频 + SRT）；
/// - 块播完自动无缝切入下一块；
/// - `±15s` 支持跨分块边界跳转；
/// - 实时计算当前 SRT 跟读高亮句并持久化 `{chapterIndex, chunkN, offsetMs}`。
class ChunkedPlayerController extends StateNotifier<ChunkedPlayerState> {
  ChunkedPlayerController(
    this._api,
    this._engine,
    this._progressStore, {
    this.onProgressSaved,
  }) : super(const ChunkedPlayerState()) {
    _posSub = _engine.positionStream.listen(_onPosition);
    _playSub = _engine.playingStream.listen(_onPlayingChanged);
    _doneSub = _engine.completedStream.listen((_) => _onChunkCompleted());
    // 锁屏/通知栏的"上一首/下一首"映射为章节切换，"快退/快进"映射为 ±15s。
    if (_engine is LockScreenControls) {
      final controls = _engine as LockScreenControls;
      _lockScreenSubs.add(
        controls.skipToNextRequests.listen((_) => unawaited(nextChunk())),
      );
      _lockScreenSubs.add(
        controls.skipToPreviousRequests.listen(
          (_) => unawaited(previousChunk()),
        ),
      );
      _lockScreenSubs.add(
        controls.fastForwardRequests.listen(
          (_) => unawaited(skipBy(const Duration(seconds: 15))),
        ),
      );
      _lockScreenSubs.add(
        controls.rewindRequests.listen(
          (_) => unawaited(skipBy(const Duration(seconds: -15))),
        ),
      );
      _lockScreenSubs.add(
        controls.pauseRequests.listen((_) {
          if (state.hasBook) {
            unawaited(_saveProgress());
          }
        }),
      );
    }
  }

  final EchoApi _api;
  final AudioEngine _engine;
  final ProgressStore _progressStore;
  final ValueChanged<PlaybackProgress>? onProgressSaved;

  /// 当前有声书封面对应的书籍封面地址（用于锁屏/通知栏封面图）。
  String? _coverUrl;

  /// 封面本地缓存：锁屏/通知栏需要的是系统能直接读取的本地图。
  final CoverCache _coverCache = CoverCache();

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<bool>? _playSub;
  StreamSubscription<void>? _doneSub;
  final List<StreamSubscription<void>> _lockScreenSubs =
      <StreamSubscription<void>>[];
  int _lastSavedMs = -1;

  int? _prefetchedChunkIndex;
  List<SrtCue>? _prefetchedCues;
  bool _isPrefetching = false;

  Future<void> _prefetchNextChunk(int nextIndex) async {
    if (nextIndex < 0 || nextIndex >= state.chunks.length) return;
    _isPrefetching = true;
    try {
      final chunk = state.chunks[nextIndex];
      final audiobookId = state.audiobook?.id ?? 0;
      var cues = const <SrtCue>[];
      if (audiobookId > 0) {
        try {
          final localSrt = await OfflineFiles.srtFile(
            audiobookId,
            chunk.n,
          ).timeout(const Duration(milliseconds: 400));
          if (localSrt != null) {
            cues = SrtParser.parse(await localSrt.readAsString());
          }
        } catch (_) {}
      }
      if (cues.isEmpty && chunk.srtUrl.isNotEmpty) {
        try {
          final rawSrt = await _api.fetchText(chunk.srtUrl);
          cues = SrtParser.parse(rawSrt);
        } catch (_) {}
      }
      _prefetchedChunkIndex = nextIndex;
      _prefetchedCues = cues;
    } catch (_) {
      // 预取失败静默忽略
    } finally {
      _isPrefetching = false;
    }
  }

  /// 载入有声书并自动恢复上次断点续听位置。
  Future<void> loadAudiobook(
    AudiobookInfo audiobook, {
    bool autoPlay = true,
    String? coverUrl,
  }) async {
    _coverUrl = (coverUrl != null && coverUrl.isNotEmpty) ? coverUrl : null;
    state = state.copyWith(
      audiobook: audiobook,
      isLoading: true,
      clearError: true,
    );

    List<ChapterChunk> chunks;
    try {
      final manifest = await _api.getAudiobookChapters(audiobook.id);
      chunks = manifest.chunks;
    } on ApiException catch (e) {
      // 离线回退：断网时用本地缓存的章节清单
      final localManifest = await OfflineFiles.readManifest(audiobook.id);
      if (localManifest != null) {
        try {
          final json = jsonDecode(localManifest) as Map<String, dynamic>;
          final burst = ChaptersManifestInfo.fromJson(json);
          if (burst.chunks.isNotEmpty) {
            state = state.copyWith(chunks: burst.chunks);
            final saved = await _progressStore.read(audiobook.id);
            var idx = 0;
            var offset = 0;
            if (saved != null) {
              final found = burst.chunks.indexWhere((c) => c.n == saved.chunkN);
              if (found != -1) {
                final chunkMs = (burst.chunks[found].durationS * 1000).round();
                // 与在线路径一致：已听完（末尾 2s 内）则从头重播
                final listenedToEnd =
                    found == burst.chunks.length - 1 &&
                    chunkMs > 0 &&
                    saved.offsetMs >= chunkMs - 2000;
                if (!listenedToEnd) {
                  idx = found;
                  offset = saved.offsetMs;
                }
              }
            }
            state = state.copyWith(chunks: burst.chunks);
            await _loadChunk(idx, initialOffsetMs: offset, autoPlay: autoPlay);
            return;
          }
        } catch (_) {
          // 本地清单损坏，继续走降级/报错
        }
      }
      // 兼容尚未分块的旧有声书：若存在整本 audioUrl 则构造单块降级播放。
      if (audiobook.audioUrl.isNotEmpty) {
        chunks = <ChapterChunk>[
          ChapterChunk(
            n: 0,
            chapterIndex: 0,
            title: audiobook.bookTitle.isNotEmpty
                ? audiobook.bookTitle
                : '全书音频',
            startS: 0,
            endS: audiobook.durationS,
            durationS: audiobook.durationS,
            audioUrl: audiobook.audioUrl,
            srtUrl: audiobook.srtUrl,
          ),
        ];
      } else {
        state = state.copyWith(isLoading: false, error: e.message);
        return;
      }
    }

    if (chunks.isEmpty) {
      state = state.copyWith(isLoading: false, error: '该有声书暂无可播放章节');
      return;
    }

    // 恢复断点续听记录；若上次已听完（最后一块末尾 ≥2s）则从头重播，
    // 避免"恢复到块尾 → 瞬间 completed → 暂停"的假死循环。
    int targetIndex = 0;
    int initialOffsetMs = 0;
    final saved = await _progressStore.read(audiobook.id);
    if (saved != null) {
      final foundIdx = chunks.indexWhere((c) => c.n == saved.chunkN);
      if (foundIdx != -1) {
        final chunkMs = (chunks[foundIdx].durationS * 1000).round();
        final listenedToEnd =
            foundIdx == chunks.length - 1 &&
            chunkMs > 0 &&
            saved.offsetMs >= chunkMs - 2000;
        if (!listenedToEnd) {
          targetIndex = foundIdx;
          initialOffsetMs = saved.offsetMs;
        }
      }
    }

    state = state.copyWith(chunks: chunks);
    await _loadChunk(
      targetIndex,
      initialOffsetMs: initialOffsetMs,
      autoPlay: autoPlay,
    );
  }

  /// 重新加载当前分块（播放失败/卡住时的重试入口）。
  Future<void> reload() async {
    if (!state.hasBook) return;
    final index = state.currentChunkIndex;
    final offset = state.positionMs;
    state = state.copyWith(clearError: true);
    await _loadChunk(
      index,
      initialOffsetMs: offset > 0 ? offset - 3000 : 0,
      autoPlay: true,
    );
  }

  /// 跳到指定分块内的毫秒位置（进度条跨章拖动）。
  Future<void> selectChunkAt(int index, int offsetMs) async {
    if (index < 0 || index >= state.chunks.length) return;
    await _loadChunk(index, initialOffsetMs: offsetMs, autoPlay: true);
  }

  Future<void> _loadChunk(
    int index, {
    int initialOffsetMs = 0,
    bool autoPlay = true,
    int attempt = 0,
  }) async {
    if (index < 0 || index >= state.chunks.length) return;
    final chunk = state.chunks[index];
    _lastTickedMs = initialOffsetMs;
    state = state.copyWith(
      currentChunkIndex: index,
      positionMs: initialOffsetMs,
      cues: const <SrtCue>[],
      activeCueIndex: -1,
      isLoading: true,
      clearError: true,
    );

    final audiobookId = state.audiobook?.id ?? 0;
    // 优先使用离线下载的本地文件（无网络也能听）；查找失败自动回退网络
    File? localAudio;
    if (audiobookId > 0) {
      try {
        localAudio = await OfflineFiles.audioFile(
          audiobookId,
          chunk.n,
        ).timeout(const Duration(milliseconds: 400));
      } catch (_) {
        localAudio = null;
      }
    }
    final audioUri = localAudio != null
        ? Uri.file(localAudio.path)
        : _api.resolveUri(chunk.audioUrl);
    // 封面预先落到本地缓存，供 MediaSession/通知栏/锁屏使用
    final cachedCover = await _coverCache.resolve(_coverUrl);
    try {
      final headers = localAudio != null
          ? const <String, String>{}
          : await _api.authHeaders();
      final book = state.audiobook;
      final bookTitle = (book?.bookTitle.isNotEmpty ?? false)
          ? book!.bookTitle
          : '有声书 #${book?.id ?? 0}';
      // 音频源加载超时兜底：网络不可达时避免无限"假播放"（停留在 00:00）。
      await _engine
          .setSource(
            audioUri,
            headers: headers,
            initialPosition: Duration(milliseconds: initialOffsetMs),
            // 锁屏/通知栏媒体信息：书名 + 章节名 + 块时长（进度条刻度）。
            mediaTitle: bookTitle,
            mediaArtist: chunk.title.isNotEmpty
                ? chunk.title
                : '第 ${state.currentChunkIndex + 1} 章',
            mediaDuration: Duration(
              milliseconds: (chunk.durationS * 1000).round(),
            ),
            mediaArtUrl: cachedCover ?? _coverUrl,
          )
          .timeout(const Duration(seconds: 30));
      await _engine.setSpeed(state.speed);

      // 异步拉取当前分块 SRT 字幕（失败或无字幕时自动降级为纯封面模式）。
      var parsedCues = const <SrtCue>[];
      // 0) 命中预取字幕缓存
      if (_prefetchedChunkIndex == index && _prefetchedCues != null) {
        parsedCues = _prefetchedCues!;
        _prefetchedChunkIndex = null;
        _prefetchedCues = null;
      }
      // 1) 离线字幕（独立容错）
      if (parsedCues.isEmpty && audiobookId > 0) {
        try {
          final localSrt = await OfflineFiles.srtFile(
            audiobookId,
            chunk.n,
          ).timeout(const Duration(milliseconds: 400));
          if (localSrt != null) {
            parsedCues = SrtParser.parse(await localSrt.readAsString());
          }
        } catch (_) {
          // 忽略，走网络
        }
      }
      // 2) 网络字幕（本地没有时兜底）
      if (parsedCues.isEmpty && chunk.srtUrl.isNotEmpty) {
        try {
          final rawSrt = await _api.fetchText(chunk.srtUrl);
          parsedCues = SrtParser.parse(rawSrt);
        } catch (_) {
          parsedCues = const <SrtCue>[];
        }
      }

      final cueIdx = SrtParser.activeCueIndex(parsedCues, initialOffsetMs);
      state = state.copyWith(
        cues: parsedCues,
        activeCueIndex: cueIdx,
        isLoading: false,
      );

      _lastSavedMs = initialOffsetMs;
      await _saveProgress();

      if (autoPlay) {
        await _engine.play();
      }
    } catch (e) {
      if (attempt == 0 && hasListeners) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (hasListeners) {
          return _loadChunk(
            index,
            initialOffsetMs: initialOffsetMs,
            autoPlay: autoPlay,
            attempt: attempt + 1,
          );
        }
      }
      final raw = e.toString();
      final message = switch (e) {
        TimeoutException() => '音频加载超时：请检查网络或服务地址是否可达',
        ApiException(:final message) => message,
        _ when raw.contains('Source error') =>
          '音频无法加载：服务地址不可达，或被系统拦截明文 HTTP（$audioUri）',
        _ => '音频加载失败：$raw',
      };
      state = state.copyWith(isLoading: false, error: message);
    }
  }

  Future<void> togglePlayPause() async {
    if (!state.hasBook) return;
    if (state.isPlaying) {
      await _engine.pause();
      await _saveProgress();
    } else {
      // 已播到块尾时按播放：先回到开头，避免"点播放没反应"。
      final endMs = state.currentChunkDurationMs;
      if (endMs > 0 && state.positionMs >= endMs - 500) {
        await _engine.seek(Duration.zero);
        final cueIdx = SrtParser.activeCueIndex(state.cues, 0);
        state = state.copyWith(positionMs: 0, activeCueIndex: cueIdx);
      }
      await _engine.play();
    }
  }

  /// 播放 / 暂停切换（别名）。
  Future<void> togglePlay() => togglePlayPause();

  /// 绝对时间跳转（毫秒）。
  Future<void> seekTo(int positionMs) => seekToMs(positionMs);

  /// 相对时间跳转（毫秒偏移量，支持正负）。
  Future<void> seekByRelativeMs(int offsetMs) =>
      skipBy(Duration(milliseconds: offsetMs));

  /// 快进 / 快退（如 ±15s），支持无缝跨越分块边界。
  Future<void> skipBy(Duration delta) async {
    if (!state.hasBook) return;
    final targetMs = state.positionMs + delta.inMilliseconds;
    final chunkDurMs = state.currentChunkDurationMs;

    if (targetMs < 0) {
      if (state.hasPreviousChunk) {
        final prevIndex = state.currentChunkIndex - 1;
        final prevDurMs = (state.chunks[prevIndex].durationS * 1000).round();
        final prevOffset = (prevDurMs + targetMs).clamp(
          0,
          prevDurMs > 0 ? prevDurMs : 0,
        );
        await _loadChunk(
          prevIndex,
          initialOffsetMs: prevOffset,
          autoPlay: state.isPlaying,
        );
      } else {
        await seekToMs(0);
      }
      return;
    }

    if (chunkDurMs > 0 && targetMs > chunkDurMs) {
      if (state.hasNextChunk) {
        final nextIndex = state.currentChunkIndex + 1;
        final nextDurMs = (state.chunks[nextIndex].durationS * 1000).round();
        final overflow = targetMs - chunkDurMs;
        final nextOffset = overflow.clamp(
          0,
          nextDurMs > 0 ? nextDurMs : overflow,
        );
        await _loadChunk(
          nextIndex,
          initialOffsetMs: nextOffset,
          autoPlay: state.isPlaying,
        );
      } else {
        await seekToMs(chunkDurMs);
      }
      return;
    }

    await seekToMs(targetMs);
  }

  /// 块内跳转（毫秒）。
  Future<void> seekToMs(int positionMs) async {
    if (!state.hasBook) return;
    final clamped = positionMs < 0 ? 0 : positionMs;
    await _engine.seek(Duration(milliseconds: clamped));
    final cueIdx = SrtParser.activeCueIndex(state.cues, clamped);
    state = state.copyWith(positionMs: clamped, activeCueIndex: cueIdx);
    await _saveProgress();
  }

  /// 点击跟读字幕句直接跳转到该句起始时间。
  Future<void> seekToCue(SrtCue cue) => seekToMs(cue.startMs);

  /// 切换到指定分块 / 章节。
  Future<void> selectChunk(int index) async {
    if (index < 0 || index >= state.chunks.length) return;
    await _loadChunk(index, initialOffsetMs: 0, autoPlay: true);
  }

  Future<bool> _refreshManifestIfGrowing() async {
    final book = state.audiobook;
    if (book == null || !book.isRunning) return false;
    try {
      final fresh = await _api.getAudiobookChapters(book.id);
      if (fresh.chunks.length > state.chunks.length) {
        state = state.copyWith(chunks: fresh.chunks);
        return true;
      }
    } catch (_) {
      // 刷新失败时静默保持当前清单
    }
    return false;
  }

  Future<void> nextChunk() async {
    if (!state.hasNextChunk) {
      await _refreshManifestIfGrowing();
    }
    if (state.hasNextChunk) {
      await selectChunk(state.currentChunkIndex + 1);
    }
  }

  Future<void> previousChunk() async {
    // 若当前块已播放超过 5 秒，点"上一章"先回到本章开头；否则切到上一块。
    if (state.positionMs > 5000 || !state.hasPreviousChunk) {
      await seekToMs(0);
    } else {
      await selectChunk(state.currentChunkIndex - 1);
    }
  }

  Future<void> setSpeed(double speed) async {
    final clamped = (speed.clamp(0.5, 2.5) * 20).round() / 20.0;
    await _engine.setSpeed(clamped);
    state = state.copyWith(speed: clamped);
  }

  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    await _engine.setVolume(clamped);
    state = state.copyWith(volume: clamped);
  }

  // ---- 睡眠定时 ----

  Timer? _sleepTimer;

  bool get sleepTimerActive => state.sleepUntil != null;

  /// 设置睡眠定时：到点自动暂停并保存进度（播着睡着的场景）。
  Future<void> setSleepTimer(Duration duration) async {
    _sleepTimer?.cancel();
    final until = DateTime.now().add(duration);
    _sleepTimer = Timer(duration, () async {
      await _engine.pause();
      await _saveProgress();
      state = state.copyWith(isPlaying: false, clearSleepUntil: true);
    });
    state = state.copyWith(sleepUntil: until);
  }

  /// 关闭睡眠定时。
  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    state = state.copyWith(clearSleepUntil: true);
  }

  // ---- 跨章略读模式（设计 §5.1：每章预览 30s）----

  Timer? _skimTimer;

  /// 跨章略读：按 [delta]（+1 / -1）切到目标章并开启 30s 预览计时器，
  /// 到点自动按同一方向进入下一章；到达边界或调用 [cancelSkim] 时停止。
  Future<void> skimChapter(
    int delta, {
    Duration previewDuration = const Duration(seconds: 30),
  }) async {
    if (!state.hasBook || delta == 0) return;
    final target = (state.currentChunkIndex + delta).clamp(
      0,
      state.chunks.length - 1,
    );
    if (target == state.currentChunkIndex) {
      cancelSkim();
      return;
    }
    _skimTimer?.cancel();
    state = state.copyWith(isSkimming: true);
    await _loadChunk(target, initialOffsetMs: 0, autoPlay: true);
    _skimTimer = Timer(previewDuration, () {
      if (!state.isSkimming) return;
      final next = state.currentChunkIndex + (delta > 0 ? 1 : -1);
      if (next >= 0 && next < state.chunks.length) {
        unawaited(skimChapter(delta, previewDuration: previewDuration));
      } else {
        cancelSkim();
      }
    });
  }

  /// 退出跨章略读模式。
  void cancelSkim() {
    _skimTimer?.cancel();
    _skimTimer = null;
    if (state.isSkimming) {
      state = state.copyWith(isSkimming: false);
    }
  }

  int _lastTickedMs = 0;

  void _onPosition(Duration pos) {
    final ms = pos.inMilliseconds;
    // 累计实际收听时长（仅统计正常推进，跳过 seek 跳变）
    final delta = ms - _lastTickedMs;
    if (delta > 0 && delta <= 5000) {
      StatsStore.instance.addListenMs(delta);
    }
    _lastTickedMs = ms;
    final cueIdx = SrtParser.activeCueIndex(state.cues, ms);
    if (ms != state.positionMs || cueIdx != state.activeCueIndex) {
      state = state.copyWith(positionMs: ms, activeCueIndex: cueIdx);
    }
    if ((ms - _lastSavedMs).abs() >= 3000) {
      _lastSavedMs = ms;
      unawaited(_saveProgress());
    }
    final chunkDurMs = state.currentChunkDurationMs;
    if (state.hasNextChunk &&
        chunkDurMs > 0 &&
        chunkDurMs - ms <= 25000 &&
        !_isPrefetching &&
        _prefetchedChunkIndex != state.currentChunkIndex + 1) {
      unawaited(_prefetchNextChunk(state.currentChunkIndex + 1));
    }
  }

  void _onPlayingChanged(bool playing) {
    if (state.isPlaying != playing) {
      state = state.copyWith(isPlaying: playing);
    }
  }

  Future<void> _onChunkCompleted() async {
    if (!state.hasNextChunk) {
      await _refreshManifestIfGrowing();
    }
    if (state.hasNextChunk) {
      await _loadChunk(
        state.currentChunkIndex + 1,
        initialOffsetMs: 0,
        autoPlay: true,
      );
    } else {
      await _engine.pause();
      state = state.copyWith(isPlaying: false);
      await _saveProgress();
      // 仅在整本已转换完成且听完最后一块时，计入「已听完本数」
      final audio = state.audiobook;
      if (audio != null && audio.isReady) {
        StatsStore.instance.markFinished(audio.id);
      }
    }
  }

  Future<void> _saveProgress() async {
    final book = state.audiobook;
    final chunk = state.currentChunk;
    if (book == null || chunk == null) return;
    final progress = PlaybackProgress(
      audiobookId: book.id,
      chapterIndex: chunk.chapterIndex,
      chunkN: chunk.n,
      offsetMs: state.positionMs,
      updatedAt: DateTime.now().toUtc(),
    );
    await _progressStore.write(progress);
    onProgressSaved?.call(progress);
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _playSub?.cancel();
    _doneSub?.cancel();
    _sleepTimer?.cancel();
    _skimTimer?.cancel();
    for (final sub in _lockScreenSubs) {
      sub.cancel();
    }
    _engine.dispose();
    super.dispose();
  }
}

/// 生产引擎选择：Android/iOS 已初始化 audio_service（锁屏播控）时用
/// [AudioServiceEngine]，桌面/测试等平台回退 [JustAudioEngine]。
final Provider<AudioEngine> audioEngineProvider = Provider<AudioEngine>(
  (ref) => AudioServiceEngine.initialized
      ? AudioServiceEngine.instance
      : JustAudioEngine(),
);

final StateNotifierProvider<ChunkedPlayerController, ChunkedPlayerState>
chunkedPlayerProvider =
    StateNotifierProvider<ChunkedPlayerController, ChunkedPlayerState>((ref) {
      return ChunkedPlayerController(
        ref.watch(echoApiProvider),
        ref.watch(audioEngineProvider),
        ref.watch(progressStoreProvider),
        onProgressSaved: (p) {
          ref.read(progressSyncServiceProvider.notifier).reportAudioProgress(p);
        },
      );
    });
