import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../books/book_file_hash.dart';
import '../reader/reading_store.dart'
    show BilingualDisplayRun, BilingualPageBlock, BilingualRunKind, ReaderPage;

/// 阅读器划线与笔记墨色调色板（极简书房 Editorial Ink）。
enum ReadingHighlightColor {
  gold('香槟金', Color(0xFFD4AE74)),
  amber('暖琥珀', Color(0xFFD68A47)),
  sage('青玉绿', Color(0xFF6AA889)),
  rose('胭脂红', Color(0xFFC96F6F)),
  slate('霁青蓝', Color(0xFF6F94C9));

  const ReadingHighlightColor(this.label, this.color);

  final String label;
  final Color color;

  static ReadingHighlightColor fromKey(String? key) {
    if (key == null || key.isEmpty) return ReadingHighlightColor.gold;
    for (final value in ReadingHighlightColor.values) {
      if (value.name == key) return value;
    }
    return ReadingHighlightColor.gold;
  }
}

/// 划线/笔记最初建立时所属的语种目标（双语模式下区分译文与原文，避免回显错位）。
enum ReadingAnnotationTarget {
  auto,
  original,
  translation;

  static ReadingAnnotationTarget fromKey(String? key) {
    if (key == null || key.isEmpty) return ReadingAnnotationTarget.auto;
    for (final value in ReadingAnnotationTarget.values) {
      if (value.name == key) return value;
    }
    return ReadingAnnotationTarget.auto;
  }
}

/// 一条阅读划线 / 读书笔记记录（按源文件 SHA-256 + 章节号 + 章内字符偏移精确定位，
/// 双语下附加译文句内偏移）。
///
/// [bookHash] 是书籍源文件的 SHA-256，而不是本地书 ID —— 同一本书在换设备、
/// 重新导入后仍能对回自己的划线（划线数据本身仍通过备份/同步迁移）。
@immutable
class ReadingAnnotation {
  const ReadingAnnotation({
    required this.id,
    required this.bookHash,
    required this.chapterIndex,
    required this.startOffset,
    required this.endOffset,
    required this.quote,
    this.note = '',
    this.color = ReadingHighlightColor.gold,
    this.chapterTitle = '',
    this.target = ReadingAnnotationTarget.auto,
    this.transStartInFirst,
    this.transEndInLast,
    this.alignedOrigStart,
    this.alignedOrigEnd,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ReadingAnnotation.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now().toUtc();
    final created =
        DateTime.tryParse(json['created_at'] as String? ?? '') ?? now;
    final updated =
        DateTime.tryParse(json['updated_at'] as String? ?? '') ?? created;
    final rawStart = (json['start_offset'] as num?)?.toInt() ?? 0;
    final rawEnd = (json['end_offset'] as num?)?.toInt() ?? rawStart;
    final rawAlignedStart = (json['aligned_orig_start'] as num?)?.toInt();
    final rawAlignedEnd = (json['aligned_orig_end'] as num?)?.toInt();
    final hasValidAligned =
        rawAlignedStart != null &&
        rawAlignedEnd != null &&
        rawAlignedEnd > rawAlignedStart;
    return ReadingAnnotation(
      id: json['id'] as String? ?? '',
      bookHash: json['book_hash'] as String? ?? '',
      chapterIndex: (json['chapter_index'] as num?)?.toInt() ?? 0,
      startOffset: math.min(rawStart, rawEnd),
      endOffset: math.max(rawStart, rawEnd),
      quote: json['quote'] as String? ?? '',
      note: json['note'] as String? ?? '',
      color: ReadingHighlightColor.fromKey(json['color'] as String?),
      chapterTitle: json['chapter_title'] as String? ?? '',
      target: ReadingAnnotationTarget.fromKey(json['target'] as String?),
      transStartInFirst: (json['trans_start_in_first'] as num?)?.toInt(),
      transEndInLast: (json['trans_end_in_last'] as num?)?.toInt(),
      alignedOrigStart: hasValidAligned ? rawAlignedStart : null,
      alignedOrigEnd: hasValidAligned ? rawAlignedEnd : null,
      createdAt: created,
      updatedAt: updated,
    );
  }

  final String id;
  final String bookHash;
  final int chapterIndex;
  final int startOffset;
  final int endOffset;
  final String quote;
  final String note;
  final ReadingHighlightColor color;
  final String chapterTitle;
  final ReadingAnnotationTarget target;
  final int? transStartInFirst;
  final int? transEndInLast;
  final int? alignedOrigStart;
  final int? alignedOrigEnd;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get hasNote => note.trim().isNotEmpty;

  bool get hasAlignedOrigRange =>
      alignedOrigStart != null &&
      alignedOrigEnd != null &&
      alignedOrigEnd! > alignedOrigStart!;

  ReadingAnnotation copyWith({
    String? id,
    String? bookHash,
    int? chapterIndex,
    int? startOffset,
    int? endOffset,
    String? quote,
    String? note,
    ReadingHighlightColor? color,
    String? chapterTitle,
    ReadingAnnotationTarget? target,
    int? transStartInFirst,
    int? transEndInLast,
    int? alignedOrigStart,
    int? alignedOrigEnd,
    bool clearAlignedOrigRange = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ReadingAnnotation(
      id: id ?? this.id,
      bookHash: bookHash ?? this.bookHash,
      chapterIndex: chapterIndex ?? this.chapterIndex,
      startOffset: startOffset ?? this.startOffset,
      endOffset: endOffset ?? this.endOffset,
      quote: quote ?? this.quote,
      note: note ?? this.note,
      color: color ?? this.color,
      chapterTitle: chapterTitle ?? this.chapterTitle,
      target: target ?? this.target,
      transStartInFirst: transStartInFirst ?? this.transStartInFirst,
      transEndInLast: transEndInLast ?? this.transEndInLast,
      alignedOrigStart: clearAlignedOrigRange
          ? null
          : (alignedOrigStart ?? this.alignedOrigStart),
      alignedOrigEnd: clearAlignedOrigRange
          ? null
          : (alignedOrigEnd ?? this.alignedOrigEnd),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'book_hash': bookHash,
    'chapter_index': chapterIndex,
    'start_offset': startOffset,
    'end_offset': endOffset,
    'quote': quote,
    'note': note,
    'color': color.name,
    'chapter_title': chapterTitle,
    'target': target.name,
    if (transStartInFirst != null) 'trans_start_in_first': transStartInFirst,
    if (transEndInLast != null) 'trans_end_in_last': transEndInLast,
    if (hasAlignedOrigRange) 'aligned_orig_start': alignedOrigStart,
    if (hasAlignedOrigRange) 'aligned_orig_end': alignedOrigEnd,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };
}

int _compareAnnotations(ReadingAnnotation a, ReadingAnnotation b) {
  final ch = a.chapterIndex.compareTo(b.chapterIndex);
  if (ch != 0) return ch;
  final start = a.startOffset.compareTo(b.startOffset);
  if (start != 0) return start;
  return a.createdAt.compareTo(b.createdAt);
}

/// 书籍划线与笔记持久化接口（按书籍源文件 SHA-256 分片）。
abstract class ReadingAnnotationStore {
  Future<List<ReadingAnnotation>> listForBook(String bookHash);
  Future<Map<String, List<ReadingAnnotation>>> exportAll();
  Future<ReadingAnnotation> upsert(ReadingAnnotation annotation);
  Future<void> delete(String bookHash, String annotationId);
  Future<void> deleteAllForBook(String bookHash);
}

/// 基于本地 JSON 文件的按书分片划线/笔记存储。
///
/// 文件名使用书籍源文件哈希（`book_<sha256>.json`），不再依赖本地书 ID。
/// 写操作串行排队并通过临时文件原子替换落盘，避免并发丢写与半截 JSON。
/// 无平台文档目录权限（如纯 Widget 单元测试环境）时自动退回内存存储。
class PersistentReadingAnnotationStore implements ReadingAnnotationStore {
  PersistentReadingAnnotationStore({Directory? rootDirOverride})
    : _rootDirOverride = rootDirOverride;

  final Directory? _rootDirOverride;
  final Map<String, List<ReadingAnnotation>> _memoryFallback =
      <String, List<ReadingAnnotation>>{};
  Directory? _cachedRoot;
  bool _useMemoryFallback = false;
  Future<void> _opChain = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _opChain = _opChain.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<Directory?> _ensureRoot() async {
    if (_useMemoryFallback) return null;
    if (_cachedRoot != null) return _cachedRoot;
    try {
      final base = _rootDirOverride ?? await getApplicationDocumentsDirectory();
      final dir = _rootDirOverride != null
          ? base
          : Directory(p.join(base.path, 'echo_reading_annotations'));
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cachedRoot = dir;
      return dir;
    } catch (_) {
      _useMemoryFallback = true;
      return null;
    }
  }

  File _bookFile(Directory root, String bookHash) =>
      File(p.join(root.path, 'book_$bookHash.json'));

  List<ReadingAnnotation> _sortedCopy(Iterable<ReadingAnnotation> items) {
    final list = items.toList()..sort(_compareAnnotations);
    return List<ReadingAnnotation>.unmodifiable(list);
  }

  Future<List<ReadingAnnotation>> _readAnnotationsFile(File file) async {
    if (!await file.exists()) return const <ReadingAnnotation>[];
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return const <ReadingAnnotation>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <ReadingAnnotation>[];
      return _sortedCopy(
        decoded.whereType<Map<String, dynamic>>().map(
          ReadingAnnotation.fromJson,
        ),
      );
    } catch (_) {
      return const <ReadingAnnotation>[];
    }
  }

  Future<List<ReadingAnnotation>> _readFile(Directory root, String bookHash) =>
      _readAnnotationsFile(_bookFile(root, bookHash));

  Future<void> _writeFile(
    Directory root,
    String bookHash,
    List<ReadingAnnotation> items,
  ) async {
    final file = _bookFile(root, bookHash);
    final tmpFile = File('${file.path}.tmp');
    final payload = jsonEncode(items.map((e) => e.toJson()).toList());
    await tmpFile.writeAsString(payload, flush: true);
    try {
      await tmpFile.rename(file.path);
    } on FileSystemException {
      if (await file.exists()) {
        await file.delete();
      }
      await tmpFile.rename(file.path);
    }
  }

  @override
  Future<List<ReadingAnnotation>> listForBook(String bookHash) {
    if (!BookFileHash.isValid(bookHash)) {
      return Future<List<ReadingAnnotation>>.value(const <ReadingAnnotation>[]);
    }
    return _serialized(() async {
      final root = await _ensureRoot();
      if (root == null) {
        return _sortedCopy(
          _memoryFallback[bookHash] ?? const <ReadingAnnotation>[],
        );
      }
      return _readFile(root, bookHash);
    });
  }

  static final RegExp _bookFilePattern = RegExp(
    r'^book_([0-9a-f]{64})\.json$',
  );

  @override
  Future<Map<String, List<ReadingAnnotation>>> exportAll() {
    return _serialized(() async {
      final root = await _ensureRoot();
      if (root == null) {
        final out = <String, List<ReadingAnnotation>>{};
        for (final entry in _memoryFallback.entries) {
          if (BookFileHash.isValid(entry.key) && entry.value.isNotEmpty) {
            out[entry.key] = _sortedCopy(entry.value);
          }
        }
        return Map<String, List<ReadingAnnotation>>.unmodifiable(out);
      }
      if (!await root.exists()) {
        return const <String, List<ReadingAnnotation>>{};
      }
      final out = <String, List<ReadingAnnotation>>{};
      await for (final entity in root.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        final match = _bookFilePattern.firstMatch(name);
        if (match == null) continue;
        final hash = match.group(1)!;
        final items = await _readAnnotationsFile(entity);
        if (items.isNotEmpty) {
          out[hash] = items;
        }
      }
      return Map<String, List<ReadingAnnotation>>.unmodifiable(out);
    });
  }

  @override
  Future<ReadingAnnotation> upsert(ReadingAnnotation annotation) {
    final bookHash = annotation.bookHash;
    if (!BookFileHash.isValid(bookHash)) {
      throw ArgumentError.value(
        bookHash,
        'bookHash',
        'book_hash 必须是 64 位小写十六进制 SHA-256',
      );
    }
    return _serialized(() async {
      final root = await _ensureRoot();
      if (root == null) {
        final list = List<ReadingAnnotation>.from(
          _memoryFallback[bookHash] ?? const <ReadingAnnotation>[],
        );
        list.removeWhere((a) => a.id == annotation.id);
        list.add(annotation);
        _memoryFallback[bookHash] = _sortedCopy(list);
        return annotation;
      }
      final list = List<ReadingAnnotation>.from(await _readFile(root, bookHash));
      list.removeWhere((a) => a.id == annotation.id);
      list.add(annotation);
      await _writeFile(root, bookHash, _sortedCopy(list));
      return annotation;
    });
  }

  @override
  Future<void> delete(String bookHash, String annotationId) {
    if (!BookFileHash.isValid(bookHash)) {
      return Future<void>.value();
    }
    return _serialized(() async {
      final root = await _ensureRoot();
      if (root == null) {
        final list = _memoryFallback[bookHash];
        if (list == null) return;
        final next = list.where((a) => a.id != annotationId).toList();
        if (next.isEmpty) {
          _memoryFallback.remove(bookHash);
        } else {
          _memoryFallback[bookHash] = _sortedCopy(next);
        }
        return;
      }
      final list = await _readFile(root, bookHash);
      final next = list.where((a) => a.id != annotationId).toList();
      if (next.isEmpty) {
        final file = _bookFile(root, bookHash);
        if (await file.exists()) {
          await file.delete();
        }
      } else {
        await _writeFile(root, bookHash, _sortedCopy(next));
      }
    });
  }

  @override
  Future<void> deleteAllForBook(String bookHash) {
    if (!BookFileHash.isValid(bookHash)) {
      return Future<void>.value();
    }
    return _serialized(() async {
      final root = await _ensureRoot();
      if (root == null) {
        _memoryFallback.remove(bookHash);
        return;
      }
      final file = _bookFile(root, bookHash);
      if (await file.exists()) {
        await file.delete();
      }
    });
  }
}

/// 纯内存划线/笔记存储（单元测试与 Widget 测试用）。
class MemoryReadingAnnotationStore implements ReadingAnnotationStore {
  final Map<String, List<ReadingAnnotation>> _items =
      <String, List<ReadingAnnotation>>{};

  @override
  Future<List<ReadingAnnotation>> listForBook(String bookHash) async {
    if (!BookFileHash.isValid(bookHash)) return const <ReadingAnnotation>[];
    final list = List<ReadingAnnotation>.from(
      _items[bookHash] ?? const <ReadingAnnotation>[],
    )..sort(_compareAnnotations);
    return List<ReadingAnnotation>.unmodifiable(list);
  }

  @override
  Future<Map<String, List<ReadingAnnotation>>> exportAll() async {
    final out = <String, List<ReadingAnnotation>>{};
    for (final entry in _items.entries) {
      if (!BookFileHash.isValid(entry.key) || entry.value.isEmpty) continue;
      final list = List<ReadingAnnotation>.from(entry.value)
        ..sort(_compareAnnotations);
      out[entry.key] = List<ReadingAnnotation>.unmodifiable(list);
    }
    return Map<String, List<ReadingAnnotation>>.unmodifiable(out);
  }

  @override
  Future<ReadingAnnotation> upsert(ReadingAnnotation annotation) async {
    if (!BookFileHash.isValid(annotation.bookHash)) {
      throw ArgumentError.value(
        annotation.bookHash,
        'bookHash',
        'book_hash 必须是 64 位小写十六进制 SHA-256',
      );
    }
    final list = List<ReadingAnnotation>.from(
      _items[annotation.bookHash] ?? const <ReadingAnnotation>[],
    );
    list.removeWhere((a) => a.id == annotation.id);
    list.add(annotation);
    list.sort(_compareAnnotations);
    _items[annotation.bookHash] = list;
    return annotation;
  }

  @override
  Future<void> delete(String bookHash, String annotationId) async {
    if (!BookFileHash.isValid(bookHash)) return;
    final list = _items[bookHash];
    if (list == null) return;
    list.removeWhere((a) => a.id == annotationId);
    if (list.isEmpty) {
      _items.remove(bookHash);
    }
  }

  @override
  Future<void> deleteAllForBook(String bookHash) async {
    if (!BookFileHash.isValid(bookHash)) return;
    _items.remove(bookHash);
  }
}

/// 单本书的划线与笔记状态控制器。
class BookAnnotationsController extends StateNotifier<List<ReadingAnnotation>> {
  BookAnnotationsController(this._store, this.bookHash)
    : super(const <ReadingAnnotation>[]) {
    _ready = load();
  }

  final ReadingAnnotationStore _store;
  final String bookHash;
  late final Future<void> _ready;
  int _idSeq = 0;

  Future<void> load() async {
    if (!BookFileHash.isValid(bookHash)) return;
    final list = await _store.listForBook(bookHash);
    if (!mounted) return;
    state = list;
  }

  Future<ReadingAnnotation> add({
    required int chapterIndex,
    required int startOffset,
    required int endOffset,
    required String quote,
    String note = '',
    ReadingHighlightColor color = ReadingHighlightColor.gold,
    String chapterTitle = '',
    ReadingAnnotationTarget target = ReadingAnnotationTarget.auto,
    int? transStartInFirst,
    int? transEndInLast,
    int? alignedOrigStart,
    int? alignedOrigEnd,
  }) async {
    await _ready;
    if (!BookFileHash.isValid(bookHash)) {
      throw StateError('书籍哈希无效，无法保存划线');
    }
    final start = math.min(startOffset, endOffset);
    final end = math.max(startOffset, endOffset);
    final hasValidAligned =
        alignedOrigStart != null &&
        alignedOrigEnd != null &&
        alignedOrigEnd > alignedOrigStart;
    final now = DateTime.now().toUtc();
    final ann = ReadingAnnotation(
      id: '${now.microsecondsSinceEpoch}_${_idSeq++}',
      bookHash: bookHash,
      chapterIndex: chapterIndex,
      startOffset: start,
      endOffset: end,
      quote: quote,
      note: note.trim(),
      color: color,
      chapterTitle: chapterTitle,
      target: target,
      transStartInFirst: transStartInFirst,
      transEndInLast: transEndInLast,
      alignedOrigStart: hasValidAligned ? alignedOrigStart : null,
      alignedOrigEnd: hasValidAligned ? alignedOrigEnd : null,
      createdAt: now,
      updatedAt: now,
    );
    await _store.upsert(ann);
    final refreshed = await _store.listForBook(bookHash);
    if (mounted) {
      state = refreshed;
    }
    return ann;
  }

  /// 缓存中英对照的短语级原文对齐区间（保留原有笔记与 updatedAt，若批注已被删除则忽略）。
  Future<void> setAlignedOriginalRange({
    required String annotationId,
    required int alignedOrigStart,
    required int alignedOrigEnd,
  }) async {
    await _ready;
    if (alignedOrigEnd <= alignedOrigStart) return;
    ReadingAnnotation? current;
    for (final item in state) {
      if (item.id == annotationId) {
        current = item;
        break;
      }
    }
    if (current == null) return;
    if (current.alignedOrigStart == alignedOrigStart &&
        current.alignedOrigEnd == alignedOrigEnd) {
      return;
    }
    final next = current.copyWith(
      alignedOrigStart: alignedOrigStart,
      alignedOrigEnd: alignedOrigEnd,
    );
    await _store.upsert(next);
    final refreshed = await _store.listForBook(bookHash);
    if (mounted) {
      state = refreshed;
    }
  }

  Future<ReadingAnnotation> update(ReadingAnnotation updated) async {
    await _ready;
    final next = updated.copyWith(
      note: updated.note.trim(),
      updatedAt: DateTime.now().toUtc(),
    );
    await _store.upsert(next);
    final refreshed = await _store.listForBook(bookHash);
    if (mounted) {
      state = refreshed;
    }
    return next;
  }

  Future<void> remove(String annotationId) async {
    await _ready;
    await _store.delete(bookHash, annotationId);
    final refreshed = await _store.listForBook(bookHash);
    if (!mounted) return;
    state = refreshed;
  }
}

final Provider<ReadingAnnotationStore> readingAnnotationStoreProvider =
    Provider<ReadingAnnotationStore>(
      (ref) => PersistentReadingAnnotationStore(),
    );

/// 单本书划线与笔记的 Provider family（按书籍源文件 SHA-256 索引）。
final StateNotifierProviderFamily<
  BookAnnotationsController,
  List<ReadingAnnotation>,
  String
>
bookAnnotationsProvider =
    StateNotifierProvider.family<
      BookAnnotationsController,
      List<ReadingAnnotation>,
      String
    >((ref, bookHash) {
      return BookAnnotationsController(
        ref.watch(readingAnnotationStoreProvider),
        bookHash,
      );
    });

/// 单页正文切割后的互不重叠样式片段（保证拼接后与原正文完全一致，不改变排版高度）。
@immutable
class StyledPageSegment {
  const StyledPageSegment({
    required this.start,
    required this.end,
    required this.text,
    this.annotation,
    this.isActiveCue = false,
  });

  final int start;
  final int end;
  final String text;
  final ReadingAnnotation? annotation;
  final bool isActiveCue;
}

typedef _ProjectedAnnotation = ({
  int start,
  int end,
  ReadingAnnotation annotation,
});

/// 将当前页内所有划线与当前听书高亮句按区间端点拆分为互不重叠的顺序片段。
List<StyledPageSegment> buildStyledPageSegments({
  required ReaderPage page,
  required List<ReadingAnnotation> annotations,
  ({int start, int end})? activeCueSpan,
}) {
  final textLen = page.text.length;
  if (textLen == 0) return const <StyledPageSegment>[];

  final points = <int>{0, textLen};
  final projected = <_ProjectedAnnotation>[];

  for (final ann in annotations) {
    if (ann.chapterIndex != page.chapterIndex) continue;
    final s = (ann.startOffset - page.startChar).clamp(0, textLen);
    final e = (ann.endOffset - page.startChar).clamp(0, textLen);
    if (s >= e) continue;
    points.add(s);
    points.add(e);
    projected.add((start: s, end: e, annotation: ann));
  }

  int? cueStart;
  int? cueEnd;
  if (activeCueSpan != null) {
    final s = activeCueSpan.start.clamp(0, textLen);
    final e = activeCueSpan.end.clamp(0, textLen);
    if (s < e) {
      cueStart = s;
      cueEnd = e;
      points.add(s);
      points.add(e);
    }
  }

  final sortedPoints = points.toList()..sort();
  final segments = <StyledPageSegment>[];

  for (var i = 0; i + 1 < sortedPoints.length; i++) {
    final segStart = sortedPoints[i];
    final segEnd = sortedPoints[i + 1];
    if (segStart >= segEnd) continue;

    final isCue =
        cueStart != null &&
        cueEnd != null &&
        segStart >= cueStart &&
        segEnd <= cueEnd;

    ReadingAnnotation? bestAnn;
    for (final item in projected) {
      if (item.start <= segStart && item.end >= segEnd) {
        if (bestAnn == null) {
          bestAnn = item.annotation;
        } else {
          final currentNoteRank = bestAnn.hasNote ? 1 : 0;
          final nextNoteRank = item.annotation.hasNote ? 1 : 0;
          if (nextNoteRank > currentNoteRank ||
              (nextNoteRank == currentNoteRank &&
                  item.annotation.updatedAt.isAfter(bestAnn.updatedAt))) {
            bestAnn = item.annotation;
          }
        }
      }
    }

    segments.add(
      StyledPageSegment(
        start: segStart,
        end: segEnd,
        text: page.text.substring(segStart, segEnd),
        annotation: bestAnn,
        isActiveCue: isCue,
      ),
    );
  }

  return segments;
}

/// 将 [annotations] 精确投影到双语/仅译文页面展示坐标：
/// - 译文划线严格按句内偏移 `transStartInFirst`/`transEndInLast`（或引用串兜底）落到选中的译文片段（`isCompanion: false`）；
/// - 译文划线在双语模式下同时投影到对应英文副标（`isCompanion: true`，优先使用对齐缓存 `[alignedOrigStart, alignedOrigEnd)`，否则兜底整句原文）；
/// - 原文划线严格投影到英文副标/未译原文字符区间，仅在「仅译文」模式隐藏了全部原文时回退高亮对应译文句。
List<({int start, int end, ReadingAnnotation annotation, bool isCompanion})>
projectBilingualAnnotationsForPage({
  required ReaderPage page,
  required List<ReadingAnnotation> annotations,
}) {
  final pageText = page.text;
  if (pageText.isEmpty || annotations.isEmpty) {
    return const <({
      int start,
      int end,
      ReadingAnnotation annotation,
      bool isCompanion,
    })>[];
  }
  final out =
      <({int start, int end, ReadingAnnotation annotation, bool isCompanion})>[];
  final runs = page.displayRuns;

  if (runs != null && runs.isNotEmpty) {
    List<({BilingualDisplayRun run, int concatStart, int concatEnd})>
    overlappingTransRuns(ReadingAnnotation ann) {
      final list = <({BilingualDisplayRun run, int concatStart, int concatEnd})>[];
      var cursor = 0;
      for (final r in runs) {
        if (r.kind != BilingualRunKind.transPrimary ||
            r.origStartChar < 0 ||
            r.origEndChar <= r.origStartChar) {
          continue;
        }
        if (ann.startOffset >= r.origEndChar || ann.endOffset <= r.origStartChar) {
          continue;
        }
        final ds = r.displayStart.clamp(0, pageText.length);
        final de = r.displayEnd.clamp(ds, pageText.length);
        if (ds >= de) continue;
        final cs = cursor;
        cursor += de - ds;
        list.add((run: r, concatStart: cs, concatEnd: cursor));
      }
      return list;
    }

    bool projectTransByOffsets(ReadingAnnotation ann) {
      var emitted = false;
      for (final r in runs) {
        if (r.kind != BilingualRunKind.transPrimary ||
            r.origStartChar < 0 ||
            r.origEndChar <= r.origStartChar) {
          continue;
        }
        if (ann.startOffset >= r.origEndChar || ann.endOffset <= r.origStartChar) {
          continue;
        }
        if (r.transStartChar >= 0 && r.transEndChar > r.transStartChar) {
          final isFirstSentence =
              r.origStartChar <= ann.startOffset &&
              ann.startOffset < r.origEndChar;
          final isLastSentence =
              r.origStartChar < ann.endOffset &&
              ann.endOffset <= r.origEndChar;
          final sentStart =
              (isFirstSentence && ann.transStartInFirst != null)
                  ? ann.transStartInFirst!
                  : 0;
          final sentEnd =
              (isLastSentence && ann.transEndInLast != null)
                  ? ann.transEndInLast!
                  : r.transEndChar;
          final ovTS = math.max(sentStart, r.transStartChar);
          final ovTE = math.min(sentEnd, r.transEndChar);
          if (ovTS < ovTE) {
            final ds = (r.displayStart + (ovTS - r.transStartChar)).clamp(
              r.displayStart,
              r.displayEnd,
            );
            final de = (r.displayStart + (ovTE - r.transStartChar)).clamp(
              ds,
              r.displayEnd,
            );
            if (ds < de) {
              out.add((
                start: ds,
                end: de,
                annotation: ann,
                isCompanion: false,
              ));
              emitted = true;
            }
          }
        } else if (ann.startOffset < r.origStartChar &&
            ann.endOffset > r.origEndChar) {
          final ds = r.displayStart.clamp(0, pageText.length);
          final de = r.displayEnd.clamp(ds, pageText.length);
          if (ds < de) {
            out.add((
              start: ds,
              end: de,
              annotation: ann,
              isCompanion: false,
            ));
            emitted = true;
          }
        }
      }
      return emitted;
    }

    bool projectTransByQuote(ReadingAnnotation ann) {
      final cleanQuote = ann.quote.replaceAll(RegExp(r'\s+'), '');
      if (cleanQuote.isEmpty) return false;
      final transSegs = overlappingTransRuns(ann);
      if (transSegs.isEmpty) return false;

      final concatBuf = StringBuffer();
      for (final seg in transSegs) {
        concatBuf.write(pageText.substring(seg.run.displayStart, seg.run.displayEnd));
      }
      final concat = concatBuf.toString();

      int? hitStart;
      int? hitEnd;
      final rawQuery = ann.quote.replaceAll('\n', '').trim();
      final directIdx = rawQuery.isNotEmpty ? concat.indexOf(rawQuery) : -1;
      if (directIdx >= 0) {
        hitStart = directIdx;
        hitEnd = directIdx + rawQuery.length;
      } else {
        final normBuf = StringBuffer();
        final idxMap = <int>[];
        for (var i = 0; i < concat.length; i++) {
          final ch = concat[i];
          if (ch.trim().isNotEmpty) {
            normBuf.write(ch);
            idxMap.add(i);
          }
        }
        final normIdx = normBuf.toString().indexOf(cleanQuote);
        if (normIdx >= 0 && normIdx + cleanQuote.length <= idxMap.length) {
          hitStart = idxMap[normIdx];
          hitEnd = idxMap[normIdx + cleanQuote.length - 1] + 1;
        }
      }
      if (hitStart == null || hitEnd == null || hitStart >= hitEnd) {
        return false;
      }

      var emitted = false;
      for (final seg in transSegs) {
        final ovS = math.max(hitStart, seg.concatStart);
        final ovE = math.min(hitEnd, seg.concatEnd);
        if (ovS < ovE) {
          final ds = (seg.run.displayStart + (ovS - seg.concatStart)).clamp(
            seg.run.displayStart,
            seg.run.displayEnd,
          );
          final de = (seg.run.displayStart + (ovE - seg.concatStart)).clamp(
            ds,
            seg.run.displayEnd,
          );
          if (ds < de) {
            out.add((
              start: ds,
              end: de,
              annotation: ann,
              isCompanion: false,
            ));
            emitted = true;
          }
        }
      }
      return emitted;
    }

    bool projectFullTransRuns(ReadingAnnotation ann) {
      var emitted = false;
      for (final seg in overlappingTransRuns(ann)) {
        final ds = seg.run.displayStart.clamp(0, pageText.length);
        final de = seg.run.displayEnd.clamp(ds, pageText.length);
        if (ds < de) {
          out.add((
            start: ds,
            end: de,
            annotation: ann,
            isCompanion: false,
          ));
          emitted = true;
        }
      }
      return emitted;
    }

    bool projectOrigExact(ReadingAnnotation ann) {
      var emitted = false;
      for (final r in runs) {
        if ((r.kind != BilingualRunKind.origSubtitle &&
                r.kind != BilingualRunKind.untranslatedOrig) ||
            r.origStartChar < 0 ||
            r.origEndChar <= r.origStartChar) {
          continue;
        }
        final ovS = math.max(ann.startOffset, r.origStartChar);
        final ovE = math.min(ann.endOffset, r.origEndChar);
        if (ovS >= ovE) continue;
        if (r.exactOrigMapping) {
          final ds = (r.displayStart + (ovS - r.origStartChar)).clamp(
            r.displayStart,
            r.displayEnd,
          );
          final de = (r.displayStart + (ovE - r.origStartChar)).clamp(
            ds,
            r.displayEnd,
          );
          if (ds < de) {
            out.add((
              start: ds,
              end: de,
              annotation: ann,
              isCompanion: false,
            ));
            emitted = true;
          }
        } else if (ann.startOffset <= r.origStartChar &&
            ann.endOffset >= r.origEndChar) {
          final ds = r.displayStart.clamp(0, pageText.length);
          final de = r.displayEnd.clamp(ds, pageText.length);
          if (ds < de) {
            out.add((
              start: ds,
              end: de,
              annotation: ann,
              isCompanion: false,
            ));
            emitted = true;
          }
        }
      }
      return emitted;
    }

    void projectUntranslatedOnly(ReadingAnnotation ann) {
      for (final r in runs) {
        if (r.kind != BilingualRunKind.untranslatedOrig ||
            r.origStartChar < 0 ||
            r.origEndChar <= r.origStartChar) {
          continue;
        }
        final ovS = math.max(ann.startOffset, r.origStartChar);
        final ovE = math.min(ann.endOffset, r.origEndChar);
        if (ovS >= ovE) continue;
        final ds = (r.displayStart + (ovS - r.origStartChar)).clamp(
          r.displayStart,
          r.displayEnd,
        );
        final de = (r.displayStart + (ovE - r.origStartChar)).clamp(
          ds,
          r.displayEnd,
        );
        if (ds < de) {
          out.add((
            start: ds,
            end: de,
            annotation: ann,
            isCompanion: false,
          ));
        }
      }
    }

    void projectCompanionOrigSubtitle(ReadingAnnotation ann) {
      final compStart = ann.hasAlignedOrigRange
          ? ann.alignedOrigStart!
          : ann.startOffset;
      final compEnd = ann.hasAlignedOrigRange
          ? ann.alignedOrigEnd!
          : ann.endOffset;
      if (compStart >= compEnd) return;
      for (final r in runs) {
        if (r.kind != BilingualRunKind.origSubtitle ||
            r.origStartChar < 0 ||
            r.origEndChar <= r.origStartChar) {
          continue;
        }
        final ovS = math.max(compStart, r.origStartChar);
        final ovE = math.min(compEnd, r.origEndChar);
        if (ovS >= ovE) continue;
        if (r.exactOrigMapping) {
          final ds = (r.displayStart + (ovS - r.origStartChar)).clamp(
            r.displayStart,
            r.displayEnd,
          );
          final de = (r.displayStart + (ovE - r.origStartChar)).clamp(
            ds,
            r.displayEnd,
          );
          if (ds < de) {
            out.add((
              start: ds,
              end: de,
              annotation: ann,
              isCompanion: true,
            ));
          }
        } else if (compStart <= r.origStartChar && compEnd >= r.origEndChar) {
          final ds = r.displayStart.clamp(0, pageText.length);
          final de = r.displayEnd.clamp(ds, pageText.length);
          if (ds < de) {
            out.add((
              start: ds,
              end: de,
              annotation: ann,
              isCompanion: true,
            ));
          }
        }
      }
    }

    for (final ann in annotations) {
      if (ann.chapterIndex != page.chapterIndex) continue;
      switch (ann.target) {
        case ReadingAnnotationTarget.translation:
          final hasTransOffset =
              ann.transStartInFirst != null || ann.transEndInLast != null;
          final okTrans = hasTransOffset
              ? projectTransByOffsets(ann)
              : (projectTransByQuote(ann) || projectFullTransRuns(ann));
          if (!okTrans && hasTransOffset) {
            if (!projectTransByQuote(ann)) {
              projectFullTransRuns(ann);
            }
          }
          projectUntranslatedOnly(ann);
          projectCompanionOrigSubtitle(ann);
        case ReadingAnnotationTarget.original:
          if (!projectOrigExact(ann)) {
            projectFullTransRuns(ann);
          }
        case ReadingAnnotationTarget.auto:
          if (projectTransByQuote(ann)) {
            projectCompanionOrigSubtitle(ann);
          } else if (!projectOrigExact(ann)) {
            if (projectFullTransRuns(ann)) {
              projectCompanionOrigSubtitle(ann);
            }
          }
      }
    }
    return out;
  }

  final blocks = page.blocks ?? const <BilingualPageBlock>[];
  for (final ann in annotations) {
    if (ann.chapterIndex != page.chapterIndex) continue;
    final compStart = ann.hasAlignedOrigRange
        ? ann.alignedOrigStart!
        : ann.startOffset;
    final compEnd = ann.hasAlignedOrigRange
        ? ann.alignedOrigEnd!
        : ann.endOffset;
    for (final b in blocks) {
      final ovS = math.max(ann.startOffset, b.origStartChar);
      final ovE = math.min(ann.endOffset, b.origEndChar);
      if (ovS >= ovE) continue;
      if (ann.target != ReadingAnnotationTarget.original &&
          b.transDisplayEnd > b.transDisplayStart) {
        out.add((
          start: b.transDisplayStart,
          end: b.transDisplayEnd,
          annotation: ann,
          isCompanion: false,
        ));
        if (b.origDisplayEnd > b.origDisplayStart && compStart < compEnd) {
          final compOvS = math.max(compStart, b.origStartChar);
          final compOvE = math.min(compEnd, b.origEndChar);
          if (compOvS < compOvE) {
            final ds = (b.origDisplayStart + (compOvS - b.origStartChar)).clamp(
              b.origDisplayStart,
              b.origDisplayEnd,
            );
            final de = (b.origDisplayStart + (compOvE - b.origStartChar)).clamp(
              ds,
              b.origDisplayEnd,
            );
            if (ds < de) {
              out.add((
                start: ds,
                end: de,
                annotation: ann,
                isCompanion: true,
              ));
            }
          }
        }
      } else if (b.origDisplayEnd > b.origDisplayStart) {
        final ds = b.origDisplayStart + (ovS - b.origStartChar);
        final de = b.origDisplayStart + (ovE - b.origStartChar);
        if (ds < de) {
          out.add((
            start: ds,
            end: de,
            annotation: ann,
            isCompanion: false,
          ));
        }
      } else if (b.transDisplayEnd > b.transDisplayStart) {
        out.add((
          start: b.transDisplayStart,
          end: b.transDisplayEnd,
          annotation: ann,
          isCompanion: false,
        ));
      }
    }
  }
  return out;
}

/// 根据长按命中的字符偏移自动扩展为语义词句选区（英文扩至完整单词，中文扩至分句且过长截窗）。
({int start, int end})? expandInitialSelection(String text, int rawOffset) {
  if (text.trim().isEmpty) return null;
  var offset = rawOffset.clamp(0, text.length - 1);
  const separators = '\n。！？；，、：“”「」（）()';

  bool isWordContent(String ch) => ch.trim().isNotEmpty && !separators.contains(ch);

  if (text[offset].trim().isEmpty) {
    int? nearestContent;
    int? nearestNonWs;
    for (var delta = 1; delta <= 8; delta++) {
      final fwd = offset + delta;
      if (fwd < text.length) {
        if (isWordContent(text[fwd])) {
          nearestContent = fwd;
          break;
        }
        nearestNonWs ??= text[fwd].trim().isNotEmpty ? fwd : null;
      }
      final bwd = offset - delta;
      if (bwd >= 0) {
        if (isWordContent(text[bwd])) {
          nearestContent = bwd;
          break;
        }
        nearestNonWs ??= text[bwd].trim().isNotEmpty ? bwd : null;
      }
    }
    final resolved = nearestContent ?? nearestNonWs;
    if (resolved == null) return null;
    offset = resolved;
  }

  final asciiWordChar = RegExp(r"[A-Za-z0-9_'-]");
  var start = offset;
  var end = offset + 1;

  if (asciiWordChar.hasMatch(text[offset])) {
    while (start > 0 && asciiWordChar.hasMatch(text[start - 1])) {
      start--;
    }
    while (end < text.length && asciiWordChar.hasMatch(text[end])) {
      end++;
    }
  } else {
    if (separators.contains(text[offset])) {
      var steps = 0;
      while (steps < 3 &&
          end < text.length &&
          !separators.contains(text[end])) {
        if (text[end].trim().isNotEmpty) steps++;
        end++;
      }
      if (steps == 0) {
        while (steps < 3 &&
            start > 0 &&
            !separators.contains(text[start - 1])) {
          if (text[start - 1].trim().isNotEmpty) steps++;
          start--;
        }
      }
    } else {
      while (start > 0 && !separators.contains(text[start - 1])) {
        start--;
      }
      while (end < text.length && !separators.contains(text[end])) {
        end++;
      }
      while (start < end && text[start].trim().isEmpty) {
        start++;
      }
      while (end > start && text[end - 1].trim().isEmpty) {
        end--;
      }
      if (end - start > 24) {
        start = (offset - 7).clamp(start, text.length - 1);
        end = math.min(text.length, start + 14);
      }
    }
  }

  while (start < end && text[start].trim().isEmpty) {
    start++;
  }
  while (end > start && text[end - 1].trim().isEmpty) {
    end--;
  }
  if (start >= end) return null;
  return (start: start, end: end);
}
