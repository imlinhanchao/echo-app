import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:echo/core/books/book_file_hash.dart';
import 'package:echo/core/books/local_library_store.dart';
import 'package:echo/core/notes/reading_annotation_store.dart';
import 'package:echo/core/reader/reading_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ReadingAnnotationStore & interval segment builder', () {
    test('ReadingAnnotation JSON round-trip and color fallback', () {
      final now = DateTime.utc(2026, 11, 24, 15, 0, 0);
      final ann = ReadingAnnotation(
        id: 'ann_1',
        bookHash: 'hash-book-7',
        chapterIndex: 2,
        startOffset: 10,
        endOffset: 24,
        quote: '乱哄哄的教室里',
        note: '人物出场环境描写',
        color: ReadingHighlightColor.amber,
        chapterTitle: '第二章',
        target: ReadingAnnotationTarget.translation,
        transStartInFirst: 3,
        transEndInLast: 11,
        alignedOrigStart: 12,
        alignedOrigEnd: 21,
        createdAt: now,
        updatedAt: now,
      );

      final decoded = ReadingAnnotation.fromJson(ann.toJson());
      expect(decoded.id, 'ann_1');
      expect(decoded.bookHash, 'hash-book-7');
      expect(decoded.chapterIndex, 2);
      expect(decoded.startOffset, 10);
      expect(decoded.endOffset, 24);
      expect(decoded.quote, '乱哄哄的教室里');
      expect(decoded.note, '人物出场环境描写');
      expect(decoded.hasNote, isTrue);
      expect(decoded.color, ReadingHighlightColor.amber);
      expect(decoded.chapterTitle, '第二章');
      expect(decoded.target, ReadingAnnotationTarget.translation);
      expect(decoded.transStartInFirst, 3);
      expect(decoded.transEndInLast, 11);
      expect(decoded.hasAlignedOrigRange, isTrue);
      expect(decoded.alignedOrigStart, 12);
      expect(decoded.alignedOrigEnd, 21);

      // 旧版本序列化数据不含 target / trans_* / aligned_orig_* 字段时兼容回退为 auto + null
      final legacyJson = Map<String, dynamic>.from(ann.toJson())
        ..remove('target')
        ..remove('trans_start_in_first')
        ..remove('trans_end_in_last')
        ..remove('aligned_orig_start')
        ..remove('aligned_orig_end');
      final legacyDecoded = ReadingAnnotation.fromJson(legacyJson);
      expect(legacyDecoded.target, ReadingAnnotationTarget.auto);
      expect(legacyDecoded.transStartInFirst, isNull);
      expect(legacyDecoded.transEndInLast, isNull);
      expect(legacyDecoded.hasAlignedOrigRange, isFalse);
      expect(legacyDecoded.alignedOrigStart, isNull);
      expect(legacyDecoded.alignedOrigEnd, isNull);

      expect(ReadingHighlightColor.fromKey('unknown'), ReadingHighlightColor.gold);
      expect(ReadingHighlightColor.fromKey(null), ReadingHighlightColor.gold);
      expect(ReadingHighlightColor.fromKey('rose'), ReadingHighlightColor.rose);
      expect(
        ReadingAnnotationTarget.fromKey('original'),
        ReadingAnnotationTarget.original,
      );
      expect(
        ReadingAnnotationTarget.fromKey('invalid'),
        ReadingAnnotationTarget.auto,
      );
    });

    test('PersistentReadingAnnotationStore persists CRUD across instances', () async {
      final dir = await Directory.systemTemp.createTemp('echo_ann_persist_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final store1 = PersistentReadingAnnotationStore(rootDirOverride: dir);
      final t1 = DateTime.utc(2026, 11, 24, 10, 0);
      final t2 = DateTime.utc(2026, 11, 24, 10, 1);
      final hash = BookFileHash.ofBytes(utf8.encode('book-12'));
      await store1.upsert(
        ReadingAnnotation(
          id: 'a2',
          bookHash: hash,
          chapterIndex: 1,
          startOffset: 30,
          endOffset: 42,
          quote: '第二章摘录',
          color: ReadingHighlightColor.sage,
          createdAt: t2,
          updatedAt: t2,
        ),
      );
      await store1.upsert(
        ReadingAnnotation(
          id: 'a1',
          bookHash: hash,
          chapterIndex: 0,
          startOffset: 5,
          endOffset: 15,
          quote: '第一章摘录',
          note: '关键伏笔',
          color: ReadingHighlightColor.rose,
          createdAt: t1,
          updatedAt: t1,
        ),
      );

      final store2 = PersistentReadingAnnotationStore(rootDirOverride: dir);
      final loaded = await store2.listForBook(hash);
      expect(loaded.length, 2);
      expect(loaded[0].id, 'a1');
      expect(loaded[1].id, 'a2');
      expect(loaded[0].note, '关键伏笔');
      expect(loaded[1].color, ReadingHighlightColor.sage);

      await store2.delete(hash, 'a1');
      final afterDelete = await store2.listForBook(hash);
      expect(afterDelete.map((e) => e.id).toList(), <String>['a2']);

      await store2.deleteAllForBook(hash);
      expect(await store2.listForBook(hash), isEmpty);
    });

    test('BookAnnotationsController normalizes, sorts, updates and removes', () async {
      final store = MemoryReadingAnnotationStore();
      final hash = BookFileHash.ofBytes(utf8.encode('book-99'));
      final ctrl = BookAnnotationsController(store, hash);
      addTearDown(ctrl.dispose);

      await ctrl.add(
        chapterIndex: 2,
        startOffset: 40,
        endOffset: 50,
        quote: '二章句子',
        chapterTitle: '第 3 章',
      );
      final created = await ctrl.add(
        chapterIndex: 0,
        startOffset: 25,
        endOffset: 10,
        quote: '首章划线',
        color: ReadingHighlightColor.slate,
        chapterTitle: '第 1 章',
      );

      expect(ctrl.state.length, 2);
      expect(ctrl.state.first.id, created.id);
      expect(ctrl.state.first.startOffset, 10);
      expect(ctrl.state.first.endOffset, 25);
      expect(ctrl.state.first.hasNote, isFalse);

      final upgraded = await ctrl.update(
        ctrl.state.first.copyWith(
          note: '  补记一条想法  ',
          color: ReadingHighlightColor.amber,
        ),
      );
      expect(upgraded.hasNote, isTrue);
      expect(upgraded.note, '补记一条想法');
      expect(ctrl.state.first.color, ReadingHighlightColor.amber);

      await ctrl.remove(upgraded.id);
      expect(ctrl.state.length, 1);
      expect(ctrl.state.first.chapterIndex, 2);
    });

    test('BookAnnotationsController.setAlignedOriginalRange persists range without mutating updatedAt or deleted notes', () async {
      final store = MemoryReadingAnnotationStore();
      final hash = BookFileHash.ofBytes(utf8.encode('book-101'));
      final ctrl = BookAnnotationsController(store, hash);
      addTearDown(ctrl.dispose);

      final created = await ctrl.add(
        chapterIndex: 0,
        startOffset: 0,
        endOffset: 80,
        quote: '在农场里',
        note: '重要细节',
        color: ReadingHighlightColor.sage,
        target: ReadingAnnotationTarget.translation,
        transStartInFirst: 20,
        transEndInLast: 24,
      );
      final originalUpdatedAt = created.updatedAt;

      // 非法区间（end <= start）直接忽略
      await ctrl.setAlignedOriginalRange(
        annotationId: created.id,
        alignedOrigStart: 40,
        alignedOrigEnd: 40,
      );
      expect(ctrl.state.single.hasAlignedOrigRange, isFalse);

      await ctrl.setAlignedOriginalRange(
        annotationId: created.id,
        alignedOrigStart: 45,
        alignedOrigEnd: 56,
      );
      final updated = ctrl.state.single;
      expect(updated.hasAlignedOrigRange, isTrue);
      expect(updated.alignedOrigStart, 45);
      expect(updated.alignedOrigEnd, 56);
      expect(updated.note, '重要细节');
      expect(updated.color, ReadingHighlightColor.sage);
      expect(updated.updatedAt, originalUpdatedAt);

      // 若批注已被删除，后到的对齐结果不可复活该批注
      await ctrl.remove(created.id);
      expect(ctrl.state, isEmpty);
      await ctrl.setAlignedOriginalRange(
        annotationId: created.id,
        alignedOrigStart: 10,
        alignedOrigEnd: 20,
      );
      expect(ctrl.state, isEmpty);
      expect(await store.listForBook(hash), isEmpty);
    });

    test('buildStyledPageSegments handles clamping, overlaps, notes priority, and active cue', () {
      const page = ReaderPage(
        chapterIndex: 1,
        chapterTitle: '第二章',
        startChar: 100,
        endChar: 120,
        text: '0123456789abcdefghij',
        pageInChapter: 2,
        pageCountInChapter: 3,
      );

      // No highlights
      final plain = buildStyledPageSegments(
        page: page,
        annotations: const <ReadingAnnotation>[],
      );
      expect(plain.length, 1);
      expect(plain.first.text, page.text);
      expect(plain.first.annotation, isNull);
      expect(plain.first.isActiveCue, isFalse);

      final now = DateTime.utc(2026, 11, 24, 12, 0);
      final pureHighlight = ReadingAnnotation(
        id: 'hl',
        bookHash: 'hash-book-1',
        chapterIndex: 1,
        startOffset: 95, // starts on previous page
        endOffset: 110,
        quote: 'overlap hl',
        color: ReadingHighlightColor.gold,
        createdAt: now,
        updatedAt: now.add(const Duration(seconds: 5)),
      );
      final noteHighlight = ReadingAnnotation(
        id: 'nt',
        bookHash: 'hash-book-1',
        chapterIndex: 1,
        startOffset: 105,
        endOffset: 115,
        quote: 'note hl',
        note: 'Note has priority',
        color: ReadingHighlightColor.rose,
        createdAt: now,
        updatedAt: now,
      );
      final otherChapterAnn = ReadingAnnotation(
        id: 'other',
        bookHash: 'hash-book-1',
        chapterIndex: 0,
        startOffset: 100,
        endOffset: 110,
        quote: 'ignored',
        createdAt: now,
        updatedAt: now,
      );

      final segments = buildStyledPageSegments(
        page: page,
        annotations: <ReadingAnnotation>[
          pureHighlight,
          noteHighlight,
          otherChapterAnn,
        ],
        activeCueSpan: (start: 8, end: 18),
      );

      // Verify exact concatenation matches page.text character-for-character.
      expect(segments.map((s) => s.text).join(), page.text);

      // Boundaries: 0, 5, 8, 10, 15, 18, 20
      expect(segments.length, 6);

      // [0, 5): pureHighlight only
      expect(segments[0].start, 0);
      expect(segments[0].end, 5);
      expect(segments[0].annotation?.id, 'hl');
      expect(segments[0].isActiveCue, isFalse);

      // [5, 8): noteHighlight overrides pureHighlight even though pureHighlight has newer updatedAt
      expect(segments[1].start, 5);
      expect(segments[1].end, 8);
      expect(segments[1].annotation?.id, 'nt');
      expect(segments[1].isActiveCue, isFalse);

      // [8, 10): noteHighlight + activeCue
      expect(segments[2].start, 8);
      expect(segments[2].end, 10);
      expect(segments[2].annotation?.id, 'nt');
      expect(segments[2].isActiveCue, isTrue);

      // [10, 15): noteHighlight + activeCue
      expect(segments[3].start, 10);
      expect(segments[3].end, 15);
      expect(segments[3].annotation?.id, 'nt');
      expect(segments[3].isActiveCue, isTrue);

      // [15, 18): activeCue only
      expect(segments[4].start, 15);
      expect(segments[4].end, 18);
      expect(segments[4].annotation, isNull);
      expect(segments[4].isActiveCue, isTrue);

      // [18, 20): plain tail
      expect(segments[5].start, 18);
      expect(segments[5].end, 20);
      expect(segments[5].annotation, isNull);
      expect(segments[5].isActiveCue, isFalse);
    });

    test('expandInitialSelection expands ASCII words, CJK clauses, caps long spans, and skips whitespace', () {
      expect(expandInitialSelection('   ', 0), isNull);

      const enText = 'Hello wonderful world.';
      final enSpan = expandInitialSelection(enText, 9); // inside 'wonderful'
      expect(enSpan, isNotNull);
      expect(enText.substring(enSpan!.start, enSpan.end), 'wonderful');

      const zhText = '第一句内容。  第二分句写得刚好合适，第三句开始。';
      // Click on space before '第'
      final wsSpan = expandInitialSelection(zhText, 6);
      expect(wsSpan, isNotNull);
      expect(zhText.substring(wsSpan!.start, wsSpan.end), '第二分句写得刚好合适');

      const longClause =
          '这是一段非常长而且中间没有任何标点符号隔开的连续中文测试长句内容需要自动截取窗口';
      final capped = expandInitialSelection(longClause, 15);
      expect(capped, isNotNull);
      expect(capped!.end - capped.start, lessThanOrEqualTo(14));
      expect(capped.start, lessThanOrEqualTo(15));
      expect(capped.end, greaterThan(15));
    });

    test('BookFileHash computes SHA-256 for bytes and files and validates format', () async {
      final bytes = utf8.encode('Hello world.\n\nSecond paragraph.');
      final expected = BookFileHash.ofBytes(bytes);
      expect(BookFileHash.isValid(expected), isTrue);
      expect(BookFileHash.ofBytes(const <int>[]), isEmpty);
      expect(BookFileHash.isValid(''), isFalse);
      expect(BookFileHash.isValid('not-a-hash'), isFalse);
      expect(BookFileHash.isValid('../escape'), isFalse);
      expect(BookFileHash.isValid(expected.toUpperCase()), isFalse);

      final dir = await Directory.systemTemp.createTemp('echo_file_hash_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final missing = File('${dir.path}${Platform.pathSeparator}missing.epub');
      expect(await BookFileHash.ofFile(missing), isEmpty);

      final empty = File('${dir.path}${Platform.pathSeparator}empty.epub');
      await empty.writeAsBytes(const <int>[]);
      expect(await BookFileHash.ofFile(empty), isEmpty);

      final file = File('${dir.path}${Platform.pathSeparator}book.txt');
      await file.writeAsBytes(bytes, flush: true);
      expect(await BookFileHash.ofFile(file), expected);
    });

    test('ReadingAnnotationStore rejects invalid/traversal bookHash and serializes concurrent writes', () async {
      final dir = await Directory.systemTemp.createTemp('echo_ann_conc_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final persistent = PersistentReadingAnnotationStore(rootDirOverride: dir);
      final memory = MemoryReadingAnnotationStore();
      final now = DateTime.utc(2026, 11, 24, 12, 0);

      for (final badHash in <String>['', 'not-a-hash', '../escape']) {
        expect(await persistent.listForBook(badHash), isEmpty);
        expect(await memory.listForBook(badHash), isEmpty);
        await expectLater(
          () => persistent.upsert(
            ReadingAnnotation(
              id: 'bad',
              bookHash: badHash,
              chapterIndex: 0,
              startOffset: 0,
              endOffset: 3,
              quote: 'abc',
              createdAt: now,
              updatedAt: now,
            ),
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => memory.upsert(
            ReadingAnnotation(
              id: 'bad',
              bookHash: badHash,
              chapterIndex: 0,
              startOffset: 0,
              endOffset: 3,
              quote: 'abc',
              createdAt: now,
              updatedAt: now,
            ),
          ),
          throwsArgumentError,
        );
      }

      // 并发写入同一本书的 12 条划线，不应丢写，也不应残留 .tmp 文件
      final validHash = BookFileHash.ofBytes(utf8.encode('concurrent-book'));
      await Future.wait(
        List<Future<ReadingAnnotation>>.generate(
          12,
          (i) => persistent.upsert(
            ReadingAnnotation(
              id: 'c_$i',
              bookHash: validHash,
              chapterIndex: 0,
              startOffset: i * 10,
              endOffset: i * 10 + 5,
              quote: '片段$i',
              createdAt: now,
              updatedAt: now,
            ),
          ),
        ),
      );
      final saved = await persistent.listForBook(validHash);
      expect(saved.length, 12);
      final leftovers = dir
          .listSync()
          .where((e) => e.path.endsWith('.tmp'))
          .toList();
      expect(leftovers, isEmpty);
    });

    test('LocalLibraryStore preserves fileHash across reload, re-import, and legacy backfill', () async {
      final libDir = await Directory.systemTemp.createTemp('echo_lib_hash_');
      final annDir = await Directory.systemTemp.createTemp('echo_ann_reimport_');
      addTearDown(() async {
        if (await libDir.exists()) await libDir.delete(recursive: true);
        if (await annDir.exists()) await annDir.delete(recursive: true);
      });

      final rawBytes = Uint8List.fromList(
        utf8.encode('第一章 初见\n\n同一份源文件字节在删书重导后应继续对应同一份划线。'),
      );
      final expectedHash = BookFileHash.ofBytes(rawBytes);

      final store = LocalLibraryStore(rootDir: libDir);
      final imported1 = await store.importBytes(rawBytes, filename: 'novel.txt');
      expect(imported1.fileHash, expectedHash);

      // 重载后保留 fileHash
      final reloaded = LocalLibraryStore(rootDir: libDir);
      final list1 = await reloaded.listBooks();
      expect(list1.single.fileHash, expectedHash);

      // 在该 fileHash 下保存划线
      final annStore = PersistentReadingAnnotationStore(rootDirOverride: annDir);
      final container1 = ProviderContainer(
        overrides: [
          readingAnnotationStoreProvider.overrideWithValue(annStore),
        ],
      );
      addTearDown(container1.dispose);
      final created = await container1
          .read(bookAnnotationsProvider(imported1.fileHash).notifier)
          .add(
            chapterIndex: 0,
            startOffset: 0,
            endOffset: 4,
            quote: '同一份源',
          );

      // 删书后用相同字节重新导入（新 bookId != 旧 bookId，但 fileHash 一致）
      await reloaded.deleteBook(imported1.id);
      final imported2 = await reloaded.importBytes(rawBytes, filename: 'novel.txt');
      expect(imported2.id, isNot(imported1.id));
      expect(imported2.fileHash, expectedHash);

      final container2 = ProviderContainer(
        overrides: [
          readingAnnotationStoreProvider.overrideWithValue(annStore),
        ],
      );
      addTearDown(container2.dispose);
      container2.read(bookAnnotationsProvider(imported2.fileHash));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final loadedAfterReimport = container2.read(
        bookAnnotationsProvider(imported2.fileHash),
      );
      expect(loadedAfterReimport.map((a) => a.id), <String>[created.id]);

      // 模拟缺少 file_hash 的老 index.json：reload/ensureLoaded 应自动从 source.<ext> 补算回写
      final indexFile = File('${libDir.path}${Platform.pathSeparator}index.json');
      final indexJson = jsonDecode(await indexFile.readAsString()) as Map<String, dynamic>;
      final booksJson = indexJson['books'] as List<dynamic>;
      (booksJson.single as Map<String, dynamic>).remove('file_hash');
      await indexFile.writeAsString(jsonEncode(indexJson), flush: true);

      final backfillStore = LocalLibraryStore(rootDir: libDir);
      final backfilled = await backfillStore.listBooks();
      expect(backfilled.single.fileHash, expectedHash);

      // 已持久化到磁盘
      final diskJson = jsonDecode(await indexFile.readAsString()) as Map<String, dynamic>;
      expect(
        ((diskJson['books'] as List<dynamic>).single as Map<String, dynamic>)['file_hash'],
        expectedHash,
      );
    });
  });
}
