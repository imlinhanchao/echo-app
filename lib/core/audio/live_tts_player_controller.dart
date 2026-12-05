import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../api/models.dart';
import '../books/local_library_store.dart';
import '../reader/reading_store.dart';
import '../settings/standalone_config_store.dart';
import '../stats/stats_store.dart';
import '../translation/language_detector.dart';
import '../translation/translation_scheduler.dart';
import '../tts/sentence_splitter.dart';
import '../tts/sherpa_tts_engine.dart';
import '../tts/tts_model_manager.dart';
import '../tts/wav_encoder.dart';
import 'chunked_player_controller.dart';
import 'playback_wake_lock.dart';

/// 实时「边听边生成」朗读器状态。
@immutable
class LiveTtsState {
  const LiveTtsState({
    this.book,
    this.chapters = const <ChapterPreview>[],
    this.chapterIndex = 0,
    this.sentences = const <TextSentence>[],
    this.sentenceIndex = 0,
    this.isPlaying = false,
    this.isSynthesizing = false,
    this.speed = 1.0,
    this.speakerId = 0,
    this.modelId = '',
    this.modelVariantTag = '',
    this.speakTranslated = false,
    this.error,
  });

  final LibraryBook? book;
  final List<ChapterPreview> chapters;
  final int chapterIndex;
  final List<TextSentence> sentences;
  final int sentenceIndex;
  final bool isPlaying;
  final bool isSynthesizing;
  final double speed;
  final int speakerId;
  final String modelId;
  final String modelVariantTag;
  final bool speakTranslated;
  final String? error;

  bool get hasBook => book != null;

  String get chapterTitle {
    if (chapterIndex >= 0 && chapterIndex < chapters.length) {
      return chapters[chapterIndex].title;
    }
    return '';
  }

  TextSentence? get currentSentence {
    if (sentenceIndex >= 0 && sentenceIndex < sentences.length) {
      return sentences[sentenceIndex];
    }
    return null;
  }

  String get currentCueText => currentSentence?.text ?? '';

  double get chapterProgress =>
      sentences.isEmpty ? 0.0 : (sentenceIndex + 1) / sentences.length;

  LiveTtsState copyWith({
    LibraryBook? book,
    bool clearBook = false,
    List<ChapterPreview>? chapters,
    int? chapterIndex,
    List<TextSentence>? sentences,
    int? sentenceIndex,
    bool? isPlaying,
    bool? isSynthesizing,
    double? speed,
    int? speakerId,
    String? modelId,
    String? modelVariantTag,
    bool? speakTranslated,
    String? error,
    bool clearError = false,
  }) {
    return LiveTtsState(
      book: clearBook ? null : (book ?? this.book),
      chapters: chapters ?? this.chapters,
      chapterIndex: chapterIndex ?? this.chapterIndex,
      sentences: sentences ?? this.sentences,
      sentenceIndex: sentenceIndex ?? this.sentenceIndex,
      isPlaying: isPlaying ?? this.isPlaying,
      isSynthesizing: isSynthesizing ?? this.isSynthesizing,
      speed: speed ?? this.speed,
      speakerId: speakerId ?? this.speakerId,
      modelId: modelId ?? this.modelId,
      modelVariantTag: modelVariantTag ?? this.modelVariantTag,
      speakTranslated: speakTranslated ?? this.speakTranslated,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class _QueuedSentence {
  const _QueuedSentence({
    required this.chapterIndex,
    required this.chapterTitle,
    required this.chapterSentences,
    required this.sentenceIndex,
    required this.file,
  });

  final int chapterIndex;
  final String chapterTitle;
  final List<TextSentence> chapterSentences;
  final int sentenceIndex;
  final File file;
}

/// 端侧「边听边生成」实时流式朗读控制器。
///
/// 核心能力：
/// - 打开任意本地书章节立即分句起播，通过原生队列（[QueueAudioEngine]）无缝衔接后续句与下一章，
///   锁屏状态下不反复停播/重建播放器，持续维持 4 句向前预合成水位；
/// - 朗读期间自动持有 CPU `PARTIAL_WAKE_LOCK`（[PlaybackWakeLockService]），暂停/停止必释放；
/// - 临时 WAV 写入应用缓存目录并按 LRU 容量上限（默认 100MB）自动清理，同时保护在队列内未播文件；
/// - 复用 [AudioEngine] / [AudioServiceEngine] 对接系统锁屏与通知栏播控；
/// - 实时暴露 [LiveTtsState.currentCueText]，与阅读器正文高亮/自动翻页无缝联动。
class LiveTtsPlayerController extends StateNotifier<LiveTtsState> {
  LiveTtsPlayerController({
    required LocalLibraryStore libraryStore,
    required OnDeviceTtsEngine ttsEngine,
    required AudioEngine audioEngine,
    required ResolvedTtsModelPaths? Function() resolveActiveModel,
    required StandaloneConfig Function() readConfig,
    ReadingStore? readingStore,
    PlaybackWakeLockService? wakeLockService,
    Future<void> Function(double speed)? onSpeedChanged,
    Future<Map<String, String>> Function(int bookId, int chapterIndex)?
    loadChapterTranslations,
    Directory? cacheDirOverride,
    int maxCacheBytes = 100 * 1024 * 1024,
    SentenceSplitter? splitter,
  }) : _libraryStore = libraryStore,
       _ttsEngine = ttsEngine,
       _audioEngine = audioEngine,
       _resolveActiveModel = resolveActiveModel,
       _readConfig = readConfig,
       _readingStore = readingStore,
       _wakeLock = wakeLockService ?? const NoopPlaybackWakeLockService(),
       _onSpeedChanged = onSpeedChanged,
       _loadChapterTranslations = loadChapterTranslations,
       _cacheDirOverride = cacheDirOverride,
       _maxCacheBytes = maxCacheBytes,
       _splitter = splitter ?? const SentenceSplitter(),
       super(const LiveTtsState()) {
    _completedSub = _audioEngine.completedStream.listen((_) {
      _onPlaybackCompleted();
    });
    _playingSub = _audioEngine.playingStream.listen((playing) {
      if (!mounted || !state.hasBook) return;
      if (!playing &&
          (_transitioningSentence ||
              state.isSynthesizing ||
              _waitingForNextSentence)) {
        return;
      }
      if (playing) {
        if (_sentenceAudioReady) {
          _sentenceStartAt ??= DateTime.now();
          unawaited(_wakeLock.acquire());
        }
      } else {
        _recordListeningDelta();
        unawaited(_wakeLock.release());
      }
      if (state.isPlaying != playing) {
        state = state.copyWith(isPlaying: playing);
      }
    });
    if (_audioEngine is QueueAudioEngine) {
      _queueIndexSub = (_audioEngine as QueueAudioEngine).queueIndexStream
          .listen(_onQueueIndexChanged);
    }
    if (_audioEngine is LockScreenControls) {
      final controls = _audioEngine as LockScreenControls;
      _nextSub = controls.skipToNextRequests.listen((_) => nextChapter());
      _prevSub = controls.skipToPreviousRequests.listen((_) => prevChapter());
      _ffSub = controls.fastForwardRequests.listen((_) => nextSentence());
      _rwSub = controls.rewindRequests.listen((_) => prevSentence());
      _playReqSub = controls.playRequests.listen((_) => _onExternalPlayRequest());
      _pauseReqSub = controls.pauseRequests.listen(
        (_) => _onExternalPauseRequest(),
      );
    }
  }

  final LocalLibraryStore _libraryStore;
  final OnDeviceTtsEngine _ttsEngine;
  final AudioEngine _audioEngine;
  final ResolvedTtsModelPaths? Function() _resolveActiveModel;
  final StandaloneConfig Function() _readConfig;
  final ReadingStore? _readingStore;
  final PlaybackWakeLockService _wakeLock;
  final Future<void> Function(double speed)? _onSpeedChanged;
  final Future<Map<String, String>> Function(int bookId, int chapterIndex)?
  _loadChapterTranslations;
  final Directory? _cacheDirOverride;
  final int _maxCacheBytes;
  final SentenceSplitter _splitter;

  static const int _prefetchAhead = 4;
  static const int _maxConsecutiveSynthFailures = 3;
  static final RegExp _speakableRegExp = RegExp(r'[\p{L}\p{N}]', unicode: true);

  StreamSubscription<void>? _completedSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<int?>? _queueIndexSub;
  StreamSubscription<void>? _nextSub;
  StreamSubscription<void>? _prevSub;
  StreamSubscription<void>? _ffSub;
  StreamSubscription<void>? _rwSub;
  StreamSubscription<void>? _playReqSub;
  StreamSubscription<void>? _pauseReqSub;

  int _generation = 0;
  bool _transitioningSentence = false;
  bool _sentenceAudioReady = false;
  final Map<String, Future<File>> _sentenceCache = <String, Future<File>>{};
  DateTime? _sentenceStartAt;

  // 原生队列模式状态
  bool _queueModeActive = false;
  final List<_QueuedSentence> _queueEntries = <_QueuedSentence>[];
  int _activeQueueIndex = 0;
  bool _waitingForNextSentence = false;
  bool _reachedBookEnd = false;
  bool _pumpRunning = false;
  bool _pumpNeedsRecheck = false;
  int _prefetchChapterIdx = 0;
  List<TextSentence> _prefetchChapterSentences = const <TextSentence>[];
  int _prefetchNextSentenceIdx = 0;

  bool _isSpeakable(String text) => _speakableRegExp.hasMatch(text);

  String _cacheKey(int chapterIndex, int sentenceIndex) =>
      '${chapterIndex}_$sentenceIndex';

  Future<Directory> _ensureCacheDir() async {
    if (_cacheDirOverride != null) {
      await _cacheDirOverride.create(recursive: true);
      return _cacheDirOverride;
    }
    final tmp = await getTemporaryDirectory();
    final dir = Directory(p.join(tmp.path, 'echo_live_tts_cache'));
    await dir.create(recursive: true);
    return dir;
  }

  /// 清空全部临时朗读 WAV 缓存并返还释放的字节数。
  Future<int> clearTempCache() async {
    _sentenceCache.clear();
    final dir = await _ensureCacheDir();
    var freed = 0;
    if (await dir.exists()) {
      for (final entity in dir.listSync()) {
        if (entity is File) {
          freed += entity.lengthSync();
          try {
            entity.deleteSync();
          } catch (_) {}
        }
      }
    }
    return freed;
  }

  /// 计算当前临时朗读缓存体积。
  Future<int> tempCacheBytes() async {
    final dir = await _ensureCacheDir();
    var total = 0;
    if (await dir.exists()) {
      for (final entity in dir.listSync()) {
        if (entity is File) total += entity.lengthSync();
      }
    }
    return total;
  }

  /// 按译文缓存逐段拆句，未命中译文的段落回退朗读原文，并统一锚定原文偏移区间。
  List<TextSentence> _buildTranslatedSentences(
    String chapterText,
    Map<String, String> translations,
  ) {
    final segments = splitChapterSentences(chapterText);
    if (segments.isEmpty) return _splitter.split(chapterText);
    final result = <TextSentence>[];
    var seq = 0;
    for (final seg in segments) {
      final trans = translations[seg.hash]?.trim();
      if (trans != null && trans.isNotEmpty) {
        final subSentences = _splitter.split(trans);
        if (subSentences.isEmpty) {
          result.add(
            TextSentence(
              index: seq++,
              text: trans,
              startOffset: seg.startChar,
              endOffset: seg.endChar,
            ),
          );
        } else {
          for (final sub in subSentences) {
            result.add(
              TextSentence(
                index: seq++,
                text: sub.text,
                startOffset: seg.startChar,
                endOffset: seg.endChar,
              ),
            );
          }
        }
      } else {
        final origSub = _splitter.split(seg.text);
        if (origSub.isEmpty) {
          result.add(
            TextSentence(
              index: seq++,
              text: seg.text,
              startOffset: seg.startChar,
              endOffset: seg.endChar,
            ),
          );
        } else {
          for (final sub in origSub) {
            result.add(
              TextSentence(
                index: seq++,
                text: sub.text,
                startOffset: seg.startChar + sub.startOffset,
                endOffset: seg.startChar + sub.endOffset,
              ),
            );
          }
        }
      }
    }
    return result;
  }

  Future<List<TextSentence>> _loadSentencesForChapter(
    LibraryBook book,
    ChapterPreview chapter,
    bool speakTranslated,
  ) async {
    if (speakTranslated && _loadChapterTranslations != null) {
      final translations = await _loadChapterTranslations(
        book.id,
        chapter.index,
      );
      return _buildTranslatedSentences(chapter.text, translations);
    }
    return _splitter.split(chapter.text);
  }

  /// 开始实时朗读指定书籍的指定章节（可按字符偏移精确定位到对应句子，并可选朗读译文）。
  Future<void> playBookChapter(
    LibraryBook book, {
    int chapterIndex = 0,
    int startCharOffset = 0,
    bool? speakTranslated,
  }) async {
    final resolvedModel = _resolveActiveModel();
    if (resolvedModel == null) {
      state = state.copyWith(
        error: '尚未安装离线语音模型，请先前往「我的 → 语音模型管理」下载',
        isSynthesizing: false,
        isPlaying: false,
      );
      return;
    }

    final chapters = await _libraryStore.listChapters(book.id);
    if (chapters.isEmpty) {
      state = state.copyWith(error: '该书暂无可朗读章节');
      return;
    }

    final safeChapterIdx = chapterIndex.clamp(0, chapters.length - 1);
    final chapter = chapters[safeChapterIdx];
    final effectiveSpeakTranslated =
        speakTranslated ??
        (state.hasBook && state.book?.id == book.id && state.speakTranslated);

    final sentences = await _loadSentencesForChapter(
      book,
      chapter,
      effectiveSpeakTranslated,
    );
    if (sentences.isEmpty) {
      state = state.copyWith(error: '当前章节没有可朗读文本');
      return;
    }

    var startSentenceIdx = 0;
    if (startCharOffset > 0) {
      startSentenceIdx = sentences.length - 1;
      for (var i = 0; i < sentences.length; i++) {
        final s = sentences[i];
        if (s.startOffset >= startCharOffset) {
          startSentenceIdx = i;
          break;
        }
        // 若上一句跨页延伸进当前页且在本页内至少占该句一半以上（或无下一句），则从该句开始；
        // 严格要求 endOffset > startCharOffset，避免 endOffset == startCharOffset 时误中前一页最后一句。
        if (s.endOffset > startCharOffset) {
          final spanLen = s.endOffset - s.startOffset;
          final remainingInPage = s.endOffset - startCharOffset;
          if (remainingInPage * 2 >= spanLen || i == sentences.length - 1) {
            startSentenceIdx = i;
          } else {
            startSentenceIdx = i + 1;
          }
          break;
        }
      }
    }

    final cfg = _readConfig();
    final speakerId = resolvedModel.spec.speakers.any(
      (s) => s.id == cfg.activeTtsSpeakerId,
    )
        ? cfg.activeTtsSpeakerId
        : resolvedModel.spec.speakers.first.id;

    _generation++;
    final callGen = _generation;
    _transitioningSentence = true;
    _sentenceAudioReady = false;
    _waitingForNextSentence = false;
    _reachedBookEnd = false;
    _queueModeActive = _audioEngine is QueueAudioEngine;
    _queueEntries.clear();
    _activeQueueIndex = 0;
    _sentenceCache.clear();
    final rawSpeed = state.hasBook ? state.speed : cfg.defaultTtsSpeed;
    final activeSpeed = (rawSpeed.clamp(0.5, 2.5) * 20).round() / 20.0;

    state = LiveTtsState(
      book: book,
      chapters: chapters,
      chapterIndex: safeChapterIdx,
      sentences: sentences,
      sentenceIndex: startSentenceIdx,
      isPlaying: true,
      isSynthesizing: true,
      speed: activeSpeed,
      speakerId: speakerId,
      modelId: resolvedModel.spec.id,
      modelVariantTag: _fnv1aHex(resolvedModel.cacheKey),
      speakTranslated: effectiveSpeakTranslated,
    );

    unawaited(_wakeLock.acquire());

    try {
      await _ttsEngine.loadModel(resolvedModel);
    } catch (e) {
      if (!mounted || callGen != _generation) return;
      _transitioningSentence = false;
      unawaited(_wakeLock.release());
      state = state.copyWith(
        isPlaying: false,
        isSynthesizing: false,
        error: '加载语音模型失败：$e',
      );
      return;
    }

    if (_audioEngine is QueueAudioEngine) {
      await _startQueueFrom(
        chapterIndex: safeChapterIdx,
        chapterSentences: sentences,
        startSentenceIdx: startSentenceIdx,
        expectedGen: callGen,
      );
    } else {
      await _playSentenceSingleSource(
        startSentenceIdx,
        expectedGen: callGen,
      );
    }
  }

  void _persistReadingPosition(int chapterIndex, TextSentence sentence) {
    final book = state.book;
    if (book == null || _readingStore == null) return;
    unawaited(
      _readingStore.write(
        ReadingPosition(
          bookId: book.id,
          chapterIndex: chapterIndex,
          charOffset: sentence.startOffset,
        ),
      ),
    );
  }

  Future<void> _startQueueFrom({
    required int chapterIndex,
    required List<TextSentence> chapterSentences,
    required int startSentenceIdx,
    required int expectedGen,
  }) async {
    if (!mounted || expectedGen != _generation) return;
    final book = state.book;
    if (book == null) return;

    _queueModeActive = true;
    _transitioningSentence = true;
    _sentenceAudioReady = false;
    _waitingForNextSentence = false;
    _reachedBookEnd = false;
    _queueEntries.clear();
    _activeQueueIndex = 0;

    final safeStartIdx = startSentenceIdx.clamp(0, chapterSentences.length - 1);
    state = state.copyWith(
      chapterIndex: chapterIndex,
      sentences: chapterSentences,
      sentenceIndex: safeStartIdx,
      isPlaying: true,
      isSynthesizing: true,
      clearError: true,
    );
    _persistReadingPosition(chapterIndex, chapterSentences[safeStartIdx]);

    try {
      var curChapIdx = chapterIndex;
      var curSentences = chapterSentences;
      var curSentIdx = safeStartIdx;
      var consecutiveFailures = 0;
      Object? lastError;
      _QueuedSentence? firstEntry;

      while (mounted && expectedGen == _generation) {
        if (curSentIdx >= curSentences.length) {
          final nextChapIdx = curChapIdx + 1;
          if (nextChapIdx >= state.chapters.length) {
            break;
          }
          curChapIdx = nextChapIdx;
          curSentences = await _loadSentencesForChapter(
            book,
            state.chapters[curChapIdx],
            state.speakTranslated,
          );
          if (!mounted || expectedGen != _generation) return;
          curSentIdx = 0;
          continue;
        }

        final candidate = curSentences[curSentIdx];
        if (!_isSpeakable(candidate.text)) {
          curSentIdx++;
          continue;
        }

        try {
          final wavFile = await _ensureSentenceWav(
            chapterIndex: curChapIdx,
            sentenceIndex: curSentIdx,
            text: candidate.text,
            expectedGen: expectedGen,
          );
          if (!mounted || expectedGen != _generation) return;
          if (!wavFile.existsSync()) {
            throw StateError('音频文件未生成');
          }
          firstEntry = _QueuedSentence(
            chapterIndex: curChapIdx,
            chapterTitle: state.chapters[curChapIdx].title,
            chapterSentences: curSentences,
            sentenceIndex: curSentIdx,
            file: wavFile,
          );
          break;
        } catch (e) {
          lastError = e;
          consecutiveFailures++;
          curSentIdx++;
          if (consecutiveFailures >= _maxConsecutiveSynthFailures) {
            break;
          }
        }
      }

      if (!mounted || expectedGen != _generation) return;
      if (firstEntry == null) {
        unawaited(_wakeLock.release());
        state = state.copyWith(
          isSynthesizing: false,
          isPlaying: false,
          error: lastError != null ? '朗读合成失败：$lastError' : null,
        );
        return;
      }

      _queueEntries.add(firstEntry);
      _activeQueueIndex = 0;
      _prefetchChapterIdx = firstEntry.chapterIndex;
      _prefetchChapterSentences = firstEntry.chapterSentences;
      _prefetchNextSentenceIdx = firstEntry.sentenceIndex + 1;

      _persistReadingPosition(
        firstEntry.chapterIndex,
        firstEntry.chapterSentences[firstEntry.sentenceIndex],
      );

      final queueEngine = _audioEngine as QueueAudioEngine;
      await queueEngine.setQueueSource(
        <Uri>[firstEntry.file.uri],
        initialIndex: 0,
        mediaTitle: book.title,
        mediaArtist: firstEntry.chapterTitle.isNotEmpty
            ? firstEntry.chapterTitle
            : null,
        mediaArtUrl: book.coverUrl.isNotEmpty ? book.coverUrl : null,
      );
      if (!mounted || expectedGen != _generation) return;
      await _audioEngine.setSpeed(state.speed);
      if (!mounted || expectedGen != _generation) return;

      _sentenceAudioReady = true;
      _sentenceStartAt = DateTime.now();
      state = state.copyWith(
        chapterIndex: firstEntry.chapterIndex,
        sentences: firstEntry.chapterSentences,
        sentenceIndex: firstEntry.sentenceIndex,
        isSynthesizing: false,
        isPlaying: true,
        clearError: true,
      );
      await _audioEngine.play();
      if (!mounted || expectedGen != _generation) return;

      unawaited(_pumpPrefetchQueue(expectedGen));
    } catch (e) {
      if (!mounted || expectedGen != _generation) return;
      unawaited(_wakeLock.release());
      state = state.copyWith(
        isSynthesizing: false,
        isPlaying: false,
        error: '朗读合成失败：$e',
      );
    } finally {
      if (expectedGen == _generation) {
        _transitioningSentence = false;
      }
    }
  }

  Future<void> _pumpPrefetchQueue(int expectedGen) async {
    if (_pumpRunning) {
      _pumpNeedsRecheck = true;
      return;
    }
    if (!mounted || expectedGen != _generation || !_queueModeActive) return;
    if (_audioEngine is! QueueAudioEngine) return;

    _pumpRunning = true;
    try {
      while (true) {
        if (!mounted) break;
        _pumpNeedsRecheck = false;
        final activeGen = _generation;
        final book = state.book;
        if (book == null ||
            !_queueModeActive ||
            !(state.isPlaying || _waitingForNextSentence) ||
            _reachedBookEnd) {
          break;
        }

        var consecutiveFailures = 0;

        while (mounted &&
            activeGen == _generation &&
            _queueModeActive &&
            (state.isPlaying || _waitingForNextSentence) &&
            !_reachedBookEnd) {
          final bufferedAhead = _queueEntries.length - 1 - _activeQueueIndex;
          if (bufferedAhead >= _prefetchAhead) {
            break;
          }

          if (_prefetchNextSentenceIdx >= _prefetchChapterSentences.length) {
            final nextChapIdx = _prefetchChapterIdx + 1;
            if (nextChapIdx >= state.chapters.length) {
              _reachedBookEnd = true;
              if (_waitingForNextSentence &&
                  _activeQueueIndex >= _queueEntries.length - 1) {
                _waitingForNextSentence = false;
                _recordListeningDelta();
                unawaited(_wakeLock.release());
                state = state.copyWith(
                  isPlaying: false,
                  isSynthesizing: false,
                );
              }
              break;
            }
            final nextSentences = await _loadSentencesForChapter(
              book,
              state.chapters[nextChapIdx],
              state.speakTranslated,
            );
            if (!mounted || activeGen != _generation || !_queueModeActive) {
              break;
            }
            _prefetchChapterIdx = nextChapIdx;
            _prefetchChapterSentences = nextSentences;
            _prefetchNextSentenceIdx = 0;
            continue;
          }

          final targetChapIdx = _prefetchChapterIdx;
          final targetSentences = _prefetchChapterSentences;
          final targetSentIdx = _prefetchNextSentenceIdx;
          final sentence = targetSentences[targetSentIdx];
          if (!_isSpeakable(sentence.text)) {
            _prefetchNextSentenceIdx++;
            continue;
          }

          try {
            final wavFile = await _ensureSentenceWav(
              chapterIndex: targetChapIdx,
              sentenceIndex: targetSentIdx,
              text: sentence.text,
              expectedGen: activeGen,
            );
            if (!mounted || activeGen != _generation || !_queueModeActive) {
              break;
            }
            if (!wavFile.existsSync()) {
              throw StateError('预合成音频文件不存在');
            }
            consecutiveFailures = 0;
            _prefetchNextSentenceIdx = targetSentIdx + 1;
            final entry = _QueuedSentence(
              chapterIndex: targetChapIdx,
              chapterTitle: state.chapters[targetChapIdx].title,
              chapterSentences: targetSentences,
              sentenceIndex: targetSentIdx,
              file: wavFile,
            );
            _queueEntries.add(entry);
            await (_audioEngine as QueueAudioEngine).appendQueueSource(
              wavFile.uri,
            );
          } catch (e) {
            if (!mounted || activeGen != _generation || !_queueModeActive) {
              break;
            }
            consecutiveFailures++;
            _prefetchNextSentenceIdx = targetSentIdx + 1;
            if (consecutiveFailures >= _maxConsecutiveSynthFailures) {
              if (_waitingForNextSentence) {
                _waitingForNextSentence = false;
                _recordListeningDelta();
                unawaited(_wakeLock.release());
                state = state.copyWith(
                  isPlaying: false,
                  isSynthesizing: false,
                  error: '朗读合成失败：$e',
                );
              }
              break;
            }
          }
        }

        if (!_pumpNeedsRecheck) {
          break;
        }
      }
    } finally {
      _pumpRunning = false;
    }
  }

  void _onQueueIndexChanged(int? queueIdx) {
    if (!mounted || !state.hasBook || !_queueModeActive || queueIdx == null) {
      return;
    }
    if (queueIdx < 0 || queueIdx >= _queueEntries.length) return;

    final entry = _queueEntries[queueIdx];
    if (queueIdx == _activeQueueIndex &&
        !_waitingForNextSentence &&
        state.chapterIndex == entry.chapterIndex &&
        state.sentenceIndex == entry.sentenceIndex) {
      return;
    }

    _recordListeningDelta();
    _sentenceStartAt = DateTime.now();
    _activeQueueIndex = queueIdx;
    _waitingForNextSentence = false;
    unawaited(_wakeLock.acquire());

    _persistReadingPosition(
      entry.chapterIndex,
      entry.chapterSentences[entry.sentenceIndex],
    );

    if (entry.chapterIndex != state.chapterIndex) {
      state = state.copyWith(
        chapterIndex: entry.chapterIndex,
        sentences: entry.chapterSentences,
        sentenceIndex: entry.sentenceIndex,
        isSynthesizing: false,
        isPlaying: true,
        clearError: true,
      );
      final book = state.book;
      unawaited(
        (_audioEngine as QueueAudioEngine).updateQueueMetadata(
          mediaTitle: book?.title ?? '回声朗读',
          mediaArtist: entry.chapterTitle.isNotEmpty
              ? entry.chapterTitle
              : null,
          mediaArtUrl: (book?.coverUrl.isNotEmpty ?? false)
              ? book!.coverUrl
              : null,
        ),
      );
    } else {
      state = state.copyWith(
        sentenceIndex: entry.sentenceIndex,
        isSynthesizing: false,
        clearError: true,
      );
    }

    unawaited(_pumpPrefetchQueue(_generation));
  }

  /// 降级路径：当底层引擎未实现 [QueueAudioEngine] 时退回逐句切换单源模式。
  Future<void> _playSentenceSingleSource(
    int index, {
    required int expectedGen,
  }) async {
    if (!mounted || expectedGen != _generation) return;
    if (index < 0 || index >= state.sentences.length) return;

    _transitioningSentence = true;
    _sentenceAudioReady = false;
    state = state.copyWith(
      sentenceIndex: index,
      isPlaying: true,
      isSynthesizing: true,
      clearError: true,
    );

    final book = state.book;
    final sentence = state.sentences[index];
    _persistReadingPosition(state.chapterIndex, sentence);

    final currentFuture = _ensureSentenceWav(
      chapterIndex: state.chapterIndex,
      sentenceIndex: index,
      text: sentence.text,
      expectedGen: expectedGen,
    );
    for (var ahead = 1; ahead <= _prefetchAhead; ahead++) {
      final nextIdx = index + ahead;
      if (nextIdx < state.sentences.length &&
          _isSpeakable(state.sentences[nextIdx].text)) {
        unawaited(
          _ensureSentenceWav(
            chapterIndex: state.chapterIndex,
            sentenceIndex: nextIdx,
            text: state.sentences[nextIdx].text,
            expectedGen: expectedGen,
          ).catchError((_) => File('')),
        );
      }
    }

    try {
      final wavFile = await currentFuture;
      if (!mounted || expectedGen != _generation) return;
      if (!wavFile.existsSync()) {
        unawaited(_wakeLock.release());
        state = state.copyWith(isSynthesizing: false, isPlaying: false);
        return;
      }

      await _audioEngine.setSource(
        wavFile.uri,
        mediaTitle: book?.title ?? '回声朗读',
        mediaArtist: state.chapterTitle.isNotEmpty ? state.chapterTitle : null,
        mediaArtUrl: (book?.coverUrl.isNotEmpty ?? false)
            ? book!.coverUrl
            : null,
      );
      if (!mounted || expectedGen != _generation) return;
      await _audioEngine.setSpeed(state.speed);
      if (!mounted || expectedGen != _generation) return;
      _sentenceAudioReady = true;
      _sentenceStartAt = DateTime.now();
      unawaited(_wakeLock.acquire());
      state = state.copyWith(isSynthesizing: false, isPlaying: true);
      await _audioEngine.play();
    } catch (e) {
      if (!mounted || expectedGen != _generation) return;
      unawaited(_wakeLock.release());
      state = state.copyWith(
        isSynthesizing: false,
        isPlaying: false,
        error: '朗读合成失败：$e',
      );
    } finally {
      if (expectedGen == _generation) {
        _transitioningSentence = false;
      }
    }
  }

  Future<File> _ensureSentenceWav({
    required int chapterIndex,
    required int sentenceIndex,
    required String text,
    required int expectedGen,
  }) {
    final key = _cacheKey(chapterIndex, sentenceIndex);
    final existing = _sentenceCache[key];
    if (existing != null) {
      return existing.then(
        (file) {
          if (file.existsSync() && file.lengthSync() > 44) {
            return file;
          }
          if (identical(_sentenceCache[key], existing)) {
            _sentenceCache.remove(key);
          }
          return _startAndCacheSentenceWav(
            key: key,
            chapterIndex: chapterIndex,
            sentenceIndex: sentenceIndex,
            text: text,
            expectedGen: expectedGen,
          );
        },
        onError: (Object _) {
          if (identical(_sentenceCache[key], existing)) {
            _sentenceCache.remove(key);
          }
          return _startAndCacheSentenceWav(
            key: key,
            chapterIndex: chapterIndex,
            sentenceIndex: sentenceIndex,
            text: text,
            expectedGen: expectedGen,
          );
        },
      );
    }

    return _startAndCacheSentenceWav(
      key: key,
      chapterIndex: chapterIndex,
      sentenceIndex: sentenceIndex,
      text: text,
      expectedGen: expectedGen,
    );
  }

  Future<File> _startAndCacheSentenceWav({
    required String key,
    required int chapterIndex,
    required int sentenceIndex,
    required String text,
    required int expectedGen,
  }) {
    late final Future<File> future;
    future = _synthesizeSentenceToFileWithRetry(
      chapterIndex: chapterIndex,
      sentenceIndex: sentenceIndex,
      text: text,
      expectedGen: expectedGen,
    ).then(
      (file) => file,
      onError: (Object e, StackTrace st) {
        if (identical(_sentenceCache[key], future)) {
          _sentenceCache.remove(key);
        }
        Error.throwWithStackTrace(e, st);
      },
    );
    _sentenceCache[key] = future;
    return future;
  }

  Future<File> _synthesizeSentenceToFileWithRetry({
    required int chapterIndex,
    required int sentenceIndex,
    required String text,
    required int expectedGen,
  }) async {
    Object? lastErr;
    for (var attempt = 0; attempt < 2; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        if (!mounted || expectedGen != _generation) {
          throw StateError('朗读任务已取消');
        }
      }
      try {
        return await _synthesizeSentenceToFile(
          chapterIndex: chapterIndex,
          sentenceIndex: sentenceIndex,
          text: text,
          expectedGen: expectedGen,
        );
      } catch (e) {
        lastErr = e;
        if (!mounted || expectedGen != _generation) rethrow;
      }
    }
    throw lastErr!;
  }

  Future<File> _synthesizeSentenceToFile({
    required int chapterIndex,
    required int sentenceIndex,
    required String text,
    required int expectedGen,
  }) async {
    final bookId = state.book?.id ?? 0;
    final cacheDir = await _ensureCacheDir();
    final variant = state.modelVariantTag.isNotEmpty
        ? '_${state.modelVariantTag}'
        : '';
    final key =
        'b${bookId}_c${chapterIndex}_s${sentenceIndex}_${state.modelId}${variant}_sp${state.speakerId}_v100.wav';
    final outFile = File(p.join(cacheDir.path, key));
    if (await outFile.exists() && await outFile.length() > 44) {
      // 刷新 mtime 用于 LRU
      try {
        await outFile.setLastModified(DateTime.now());
      } catch (_) {}
      return outFile;
    }

    // 统一按 1.0x 合成标准音频，播放倍速实时交由底层 AudioEngine.setSpeed 变速不变调处理。
    final result = await _ttsEngine.synthesize(
      text,
      speakerId: state.speakerId,
      speed: 1.0,
    );
    if (expectedGen != _generation) return outFile;
    if (result.samples.isEmpty || result.sampleRate <= 0) {
      throw StateError('语音合成未生成有效音频');
    }

    final wavBytes = encodeFloat32ToWav(
      result.samples,
      sampleRate: result.sampleRate,
    );
    await outFile.writeAsBytes(wavBytes, flush: true);
    final protectedPaths = <String>{
      for (var i = _activeQueueIndex; i < _queueEntries.length; i++)
        _queueEntries[i].file.path,
    };
    unawaited(_pruneCacheIfNeeded(cacheDir, protectedPaths: protectedPaths));
    return outFile;
  }

  Future<void> _pruneCacheIfNeeded(
    Directory cacheDir, {
    Set<String> protectedPaths = const <String>{},
  }) async {
    try {
      final files = cacheDir
          .listSync()
          .whereType<File>()
          .map((f) => (file: f, stat: f.statSync()))
          .toList();
      var total = files.fold<int>(0, (acc, e) => acc + e.stat.size);
      if (total <= _maxCacheBytes) return;
      // 按最久未访问排序删除（LRU），跳过正在队列内待播/正在播放的 WAV
      files.sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
      final target = (_maxCacheBytes * 0.75).round();
      for (final item in files) {
        if (total <= target) break;
        if (protectedPaths.contains(item.file.path)) continue;
        try {
          item.file.deleteSync();
          total -= item.stat.size;
        } catch (_) {}
      }
    } catch (_) {}
  }

  void _recordListeningDelta() {
    final started = _sentenceStartAt;
    if (started == null) return;
    _sentenceStartAt = null;
    final ms = DateTime.now().difference(started).inMilliseconds;
    if (ms > 0) {
      StatsStore.instance.addListenMs(ms);
    }
  }

  Future<void> _onPlaybackCompleted() async {
    if (!mounted || !state.hasBook) return;
    if (_queueModeActive) {
      if (_reachedBookEnd && _activeQueueIndex >= _queueEntries.length - 1) {
        _waitingForNextSentence = false;
        _recordListeningDelta();
        unawaited(_wakeLock.release());
        state = state.copyWith(isPlaying: false, isSynthesizing: false);
      } else {
        // 慢速 TTS 尚未追上播完速度：保持播放态与唤醒锁，等待预取泵追加下一句后继续推进。
        _waitingForNextSentence = true;
        unawaited(_wakeLock.acquire());
        state = state.copyWith(isSynthesizing: true, isPlaying: true);
        unawaited(_pumpPrefetchQueue(_generation));
      }
      return;
    }

    _recordListeningDelta();
    final nextIdx = state.sentenceIndex + 1;
    if (nextIdx < state.sentences.length) {
      await _playSentenceSingleSource(nextIdx, expectedGen: _generation);
    } else if (state.chapterIndex + 1 < state.chapters.length) {
      await playBookChapter(state.book!, chapterIndex: state.chapterIndex + 1);
    } else {
      unawaited(_wakeLock.release());
      state = state.copyWith(isPlaying: false, isSynthesizing: false);
    }
  }

  void _cancelPendingAndMarkPaused() {
    if (_transitioningSentence ||
        state.isSynthesizing ||
        _waitingForNextSentence) {
      _generation++;
      _transitioningSentence = false;
      _waitingForNextSentence = false;
      _sentenceCache.clear();
    }
    _recordListeningDelta();
    unawaited(_wakeLock.release());
    if (state.isPlaying || state.isSynthesizing) {
      state = state.copyWith(isPlaying: false, isSynthesizing: false);
    }
  }

  void _onExternalPauseRequest() {
    if (!mounted || !state.hasBook) return;
    _cancelPendingAndMarkPaused();
  }

  Future<void> _resumeFromExternalPlay() async {
    await _audioEngine.pause().catchError((Object _) {});
    if (!mounted || !state.hasBook) return;
    unawaited(_wakeLock.acquire());
    if (_audioEngine is QueueAudioEngine) {
      await _startQueueFrom(
        chapterIndex: state.chapterIndex,
        chapterSentences: state.sentences,
        startSentenceIdx: state.sentenceIndex,
        expectedGen: ++_generation,
      );
    } else {
      await _playSentenceSingleSource(
        state.sentenceIndex,
        expectedGen: ++_generation,
      );
    }
  }

  void _onExternalPlayRequest() {
    if (!mounted || !state.hasBook || state.isPlaying || state.isSynthesizing) {
      return;
    }
    if (!_sentenceAudioReady) {
      // 暂停前底层播放器可能仍停在上一句（如 completed），先暂停旧源再重新合成当前句，
      // 防止旧源播完再次触发 completedStream 意外跳过当前句。
      unawaited(_resumeFromExternalPlay());
    } else {
      unawaited(_wakeLock.acquire());
      _sentenceStartAt ??= DateTime.now();
      state = state.copyWith(isPlaying: true);
      if (_queueModeActive) {
        unawaited(_pumpPrefetchQueue(_generation));
      }
    }
  }

  Future<void> togglePlayPause() async {
    if (!state.hasBook) return;
    if (state.isPlaying || state.isSynthesizing) {
      _cancelPendingAndMarkPaused();
      await _audioEngine.pause();
    } else {
      unawaited(_wakeLock.acquire());
      if (_sentenceAudioReady) {
        _sentenceStartAt = DateTime.now();
        state = state.copyWith(isPlaying: true);
        await _audioEngine.play();
        if (_queueModeActive) {
          unawaited(_pumpPrefetchQueue(_generation));
        }
      } else if (_audioEngine is QueueAudioEngine) {
        await _startQueueFrom(
          chapterIndex: state.chapterIndex,
          chapterSentences: state.sentences,
          startSentenceIdx: state.sentenceIndex,
          expectedGen: ++_generation,
        );
      } else {
        await _playSentenceSingleSource(
          state.sentenceIndex,
          expectedGen: ++_generation,
        );
      }
    }
  }

  Future<void> nextSentence() async {
    if (!state.hasBook) return;
    if (_queueModeActive && _audioEngine is QueueAudioEngine) {
      final targetQueueIdx = _activeQueueIndex + 1;
      if (targetQueueIdx < _queueEntries.length) {
        _recordListeningDelta();
        unawaited(_wakeLock.acquire());
        await (_audioEngine as QueueAudioEngine).seekToQueueIndex(
          targetQueueIdx,
        );
        if (!state.isPlaying) {
          _sentenceStartAt = DateTime.now();
          state = state.copyWith(isPlaying: true);
          await _audioEngine.play();
        }
        return;
      }
      final nextIdx = state.sentenceIndex + 1;
      if (nextIdx < state.sentences.length) {
        _recordListeningDelta();
        unawaited(_wakeLock.acquire());
        await _startQueueFrom(
          chapterIndex: state.chapterIndex,
          chapterSentences: state.sentences,
          startSentenceIdx: nextIdx,
          expectedGen: ++_generation,
        );
      } else {
        await nextChapter();
      }
      return;
    }

    final nextIdx = state.sentenceIndex + 1;
    if (nextIdx < state.sentences.length) {
      _recordListeningDelta();
      await _playSentenceSingleSource(nextIdx, expectedGen: _generation);
    } else {
      await nextChapter();
    }
  }

  Future<void> prevSentence() async {
    if (!state.hasBook) return;
    if (_queueModeActive && _audioEngine is QueueAudioEngine) {
      final targetQueueIdx = _activeQueueIndex - 1;
      if (targetQueueIdx >= 0) {
        _recordListeningDelta();
        unawaited(_wakeLock.acquire());
        await (_audioEngine as QueueAudioEngine).seekToQueueIndex(
          targetQueueIdx,
        );
        if (!state.isPlaying) {
          _sentenceStartAt = DateTime.now();
          state = state.copyWith(isPlaying: true);
          await _audioEngine.play();
        }
        return;
      }
      final prevIdx = state.sentenceIndex - 1;
      if (prevIdx >= 0) {
        _recordListeningDelta();
        unawaited(_wakeLock.acquire());
        await _startQueueFrom(
          chapterIndex: state.chapterIndex,
          chapterSentences: state.sentences,
          startSentenceIdx: prevIdx,
          expectedGen: ++_generation,
        );
      } else {
        await prevChapter();
      }
      return;
    }

    final prevIdx = state.sentenceIndex - 1;
    if (prevIdx >= 0) {
      _recordListeningDelta();
      await _playSentenceSingleSource(prevIdx, expectedGen: _generation);
    } else {
      await prevChapter();
    }
  }

  Future<void> nextChapter() async {
    final book = state.book;
    if (book == null) return;
    if (state.chapterIndex + 1 < state.chapters.length) {
      _recordListeningDelta();
      await playBookChapter(book, chapterIndex: state.chapterIndex + 1);
    }
  }

  Future<void> prevChapter() async {
    final book = state.book;
    if (book == null) return;
    if (state.chapterIndex > 0) {
      _recordListeningDelta();
      await playBookChapter(book, chapterIndex: state.chapterIndex - 1);
    }
  }

  Future<void> setSpeed(double speed) async {
    final clamped = (speed.clamp(0.5, 2.5) * 20).round() / 20.0;
    if ((clamped - state.speed).abs() < 0.01) return;
    state = state.copyWith(speed: clamped);
    if (state.hasBook) {
      await _audioEngine.setSpeed(clamped);
    }
    if (_onSpeedChanged != null) {
      unawaited(_onSpeedChanged(clamped).catchError((Object _) {}));
    }
  }

  Future<void> setSpeaker(int speakerId) async {
    if (speakerId == state.speakerId) return;
    _generation++;
    _sentenceAudioReady = false;
    _waitingForNextSentence = false;
    _reachedBookEnd = false;
    _queueEntries.clear();
    _activeQueueIndex = 0;
    _sentenceCache.clear();
    state = state.copyWith(speakerId: speakerId);
    if (state.hasBook && state.isPlaying) {
      if (_audioEngine is QueueAudioEngine) {
        await _startQueueFrom(
          chapterIndex: state.chapterIndex,
          chapterSentences: state.sentences,
          startSentenceIdx: state.sentenceIndex,
          expectedGen: _generation,
        );
      } else {
        await _playSentenceSingleSource(
          state.sentenceIndex,
          expectedGen: _generation,
        );
      }
    }
  }

  /// 在「听译文」与「听原文」间实时切换（保持当前章节与大致位置）。
  Future<void> setSpeakTranslated(bool enabled) async {
    if (enabled == state.speakTranslated) return;
    final book = state.book;
    final currentOffset = state.currentSentence?.startOffset ?? 0;
    final chIdx = state.chapterIndex;
    state = state.copyWith(speakTranslated: enabled);
    if (state.hasBook && book != null) {
      await playBookChapter(
        book,
        chapterIndex: chIdx,
        startCharOffset: currentOffset,
        speakTranslated: enabled,
      );
    }
  }

  Future<void> stop() async {
    _generation++;
    _transitioningSentence = false;
    _sentenceAudioReady = false;
    _queueModeActive = false;
    _waitingForNextSentence = false;
    _reachedBookEnd = false;
    _queueEntries.clear();
    _activeQueueIndex = 0;
    _recordListeningDelta();
    _sentenceCache.clear();
    unawaited(_wakeLock.release());
    state = const LiveTtsState();
    await _audioEngine.stop();
  }

  @override
  void dispose() {
    _generation++;
    _queueModeActive = false;
    _waitingForNextSentence = false;
    _completedSub?.cancel();
    _playingSub?.cancel();
    _queueIndexSub?.cancel();
    _nextSub?.cancel();
    _prevSub?.cancel();
    _ffSub?.cancel();
    _rwSub?.cancel();
    _playReqSub?.cancel();
    _pauseReqSub?.cancel();
    unawaited(_wakeLock.release());
    super.dispose();
  }

  static String _fnv1aHex(String input) {
    var hash = 0x811c9dc5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}

final StateNotifierProvider<LiveTtsPlayerController, LiveTtsState>
liveTtsPlayerProvider =
    StateNotifierProvider<LiveTtsPlayerController, LiveTtsState>((ref) {
      final AudioEngine engine = ref.watch(audioEngineProvider);
      return LiveTtsPlayerController(
        libraryStore: ref.watch(localLibraryStoreProvider),
        ttsEngine: ref.watch(onDeviceTtsEngineProvider),
        audioEngine: engine,
        readingStore: ref.watch(readingStoreProvider),
        wakeLockService: ref.watch(playbackWakeLockServiceProvider),
        onSpeedChanged: (speed) => ref
            .read(standaloneConfigProvider.notifier)
            .setDefaultTtsSpeed(speed),
        loadChapterTranslations: (bookId, chapterIndex) => ref
            .read(translationSchedulerProvider.notifier)
            .ensureChapterLoaded(bookId: bookId, chapterIndex: chapterIndex),
        resolveActiveModel: () =>
            ref.read(ttsModelManagerProvider.notifier).activeModelPaths,
        readConfig: () => ref.read(standaloneConfigProvider),
      );
    });
