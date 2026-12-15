import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:echo/core/api/echo_api.dart';
import 'package:echo/core/api/models.dart';
import 'package:echo/core/auth/token_store.dart';
import 'package:echo/core/books/book_file_hash.dart';
import 'package:echo/core/notes/reading_annotation_store.dart';
import 'package:echo/core/reader/reading_store.dart';
import 'package:echo/core/settings/standalone_config_store.dart';
import 'package:echo/core/tts/tts_model_manager.dart';
import 'package:echo/design/echo_metrics.dart';
import 'package:echo/design/echo_theme.dart';
import 'package:echo/design/echo_tokens.dart';
import 'package:echo/features/auth/auth_controller.dart';
import 'package:echo/features/library/book_detail_page.dart';
import 'package:echo/features/reader/reader_annotation_sheets.dart';
import 'package:echo/features/reader/reader_page.dart';
import 'package:echo/features/reader/reader_selection_geometry.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'tokens_fixtures.dart';

List<Map<String, dynamic>> _stubChapters() => <Map<String, dynamic>>[
  for (var i = 0; i < 3; i++)
    <String, dynamic>{
      'index': i,
      'title': '第 ${i + 1} 章',
      'chars': 300,
      'preview': '第${i + 1}章预览',
      'text': List<String>.generate(
        6,
        (p) => '第${i + 1}章第${p + 1}段：乱哄哄的教室里惟有一个认真诵读课文的女生，故事由此展开。',
      ).join('\n\n'),
    },
];

final String _stubBookHash = BookFileHash.ofBytes(
  utf8.encode('stub-book-77'),
);

class _AnnotationReaderStubAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options, [
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ]) async {
    Map<String, dynamic> body;
    switch (options.uri.path) {
      case '/api/library/77/chapters':
        body = <String, dynamic>{
          'chapters': _stubChapters(),
        };
      case '/api/audiobooks':
        body = <String, dynamic>{'audiobooks': <dynamic>[]};
      case '/api/library':
        body = <String, dynamic>{'books': <dynamic>[]};
      default:
        body = <String, dynamic>{};
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

bool _containsUnderlineSpan(InlineSpan span) {
  if (span is TextSpan) {
    if (span.style?.decoration == TextDecoration.underline) {
      return true;
    }
    final children = span.children;
    if (children != null) {
      for (final child in children) {
        if (_containsUnderlineSpan(child)) return true;
      }
    }
  }
  return false;
}

void main() {
  final darkTokens = EchoTokens.fromColors(darkColors, Brightness.dark);
  final book = LibraryBook(
    id: 77,
    title: '一地鸡毛',
    format: 'epub',
    fileHash: _stubBookHash,
  );

  Future<EchoApi> makeApi() async {
    final tokenStore = MemoryTokenStore();
    await tokenStore.write('echo_pat_annotation_test');
    final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8090'))
      ..httpClientAdapter = _AnnotationReaderStubAdapter();
    return EchoApi(dio: dio, tokenStore: tokenStore);
  }

  Widget buildReaderApp({
    required EchoApi api,
    required MemoryReadingStore readingStore,
    required MemoryReadingAnnotationStore annotationStore,
  }) {
    return ProviderScope(
      overrides: <Override>[
        echoApiProvider.overrideWithValue(api),
        readingStoreProvider.overrideWithValue(readingStore),
        readingAnnotationStoreProvider.overrideWithValue(annotationStore),
      ],
      child: MaterialApp(
        theme: buildEchoTheme(Brightness.dark, darkTokens),
        home: ReaderPageView(book: book),
      ),
    );
  }

  group('Reader text selection, highlighting, and notes', () {
    testWidgets('long press opens selection toolbar and quick underline persists', (
      WidgetTester tester,
    ) async {
      ChapterPaginationCache.instance.clear();
      final api = await makeApi();
      final readingStore = MemoryReadingStore();
      final annotationStore = MemoryReadingAnnotationStore();

      await tester.pumpWidget(
        buildReaderApp(
          api: api,
          readingStore: readingStore,
          annotationStore: annotationStore,
        ),
      );
      await tester.pumpAndSettle();

      final textFinder = find.byKey(const Key('reader_page_text_0'));
      expect(textFinder, findsOneWidget);
      final textRect = tester.getRect(textFinder);

      await tester.longPressAt(Offset(textRect.left + 48, textRect.top + 18));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reader_selection_toolbar')), findsOneWidget);
      expect(
        find.byKey(const Key('selection_action_highlight')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('selection_action_note')), findsOneWidget);
      expect(find.byKey(const Key('selection_action_copy')), findsOneWidget);

      await tester.tap(find.byKey(const Key('selection_action_highlight')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reader_selection_toolbar')), findsNothing);
      final saved = await annotationStore.listForBook(_stubBookHash);
      expect(saved.length, 1);
      expect(saved.first.chapterIndex, 0);
      expect(saved.first.quote, isNotEmpty);

      final richText = tester.widget<Text>(textFinder);
      expect(richText.textSpan, isNotNull);
      expect(_containsUnderlineSpan(richText.textSpan!), isTrue);
    });

    testWidgets('writing note, filtering notes sheet, and deleting annotation work cleanly', (
      WidgetTester tester,
    ) async {
      ChapterPaginationCache.instance.clear();
      final api = await makeApi();
      final readingStore = MemoryReadingStore();
      final annotationStore = MemoryReadingAnnotationStore();
      final now = DateTime.utc(2026, 11, 24, 12, 0);
      await annotationStore.upsert(
        ReadingAnnotation(
          id: 'pure_hl',
          bookHash: _stubBookHash,
          chapterIndex: 0,
          startOffset: 0,
          endOffset: 7,
          quote: '第1章第1段',
          chapterTitle: '第 1 章',
          createdAt: now,
          updatedAt: now,
        ),
      );

      await tester.pumpWidget(
        buildReaderApp(
          api: api,
          readingStore: readingStore,
          annotationStore: annotationStore,
        ),
      );
      await tester.pumpAndSettle();

      final textRect = tester.getRect(
        find.byKey(const Key('reader_page_text_0')),
      );
      await tester.longPressAt(Offset(textRect.left + 90, textRect.top + 54));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reader_selection_toolbar')), findsOneWidget);
      await tester.tap(find.byKey(const Key('selection_action_note')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('annotation_note_input')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('annotation_note_input')),
        '精彩细节',
      );
      await tester.tap(find.byKey(const Key('annotation_save_button')));
      await tester.pumpAndSettle();

      final afterSave = await annotationStore.listForBook(_stubBookHash);
      expect(afterSave.length, 2);
      final noteItem = afterSave.firstWhere((a) => a.hasNote);
      expect(noteItem.note, '精彩细节');

      await tester.tap(find.byKey(const Key('reader_pageview')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reader_notes_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reader_notes_sheet')), findsOneWidget);
      expect(find.byKey(const Key('annotation_item_pure_hl')), findsOneWidget);
      expect(
        find.byKey(Key('annotation_item_${noteItem.id}')),
        findsOneWidget,
      );

      // Filter: notes only
      await tester.tap(find.byKey(const Key('notes_filter_notes')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('annotation_item_pure_hl')), findsNothing);
      expect(
        find.byKey(Key('annotation_item_${noteItem.id}')),
        findsOneWidget,
      );

      // Filter: highlights only
      await tester.tap(find.byKey(const Key('notes_filter_highlights')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('annotation_item_pure_hl')), findsOneWidget);
      expect(find.byKey(Key('annotation_item_${noteItem.id}')), findsNothing);

      // Back to all & delete note
      await tester.tap(find.byKey(const Key('notes_filter_all')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('annotation_delete_${noteItem.id}')));
      await tester.pumpAndSettle();

      expect(find.byKey(Key('annotation_item_${noteItem.id}')), findsNothing);
      expect((await annotationStore.listForBook(_stubBookHash)).length, 1);
    });

    testWidgets('jumping to chapter annotation and keeping TextPainter layout height bounds', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      ChapterPaginationCache.instance.clear();

      final api = await makeApi();
      final readingStore = MemoryReadingStore();
      final annotationStore = MemoryReadingAnnotationStore();
      final now = DateTime.utc(2026, 11, 24, 12, 0);
      await annotationStore.upsert(
        ReadingAnnotation(
          id: 'ann_ch0',
          bookHash: _stubBookHash,
          chapterIndex: 0,
          startOffset: 0,
          endOffset: 10,
          quote: '第1章第1段：乱哄',
          note: '开篇点题',
          color: ReadingHighlightColor.sage,
          chapterTitle: '第 1 章',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await annotationStore.upsert(
        ReadingAnnotation(
          id: 'ann_ch2',
          bookHash: _stubBookHash,
          chapterIndex: 2,
          startOffset: 0,
          endOffset: 10,
          quote: '第3章第1段：乱哄',
          chapterTitle: '第 3 章',
          createdAt: now,
          updatedAt: now,
        ),
      );

      await tester.pumpWidget(
        buildReaderApp(
          api: api,
          readingStore: readingStore,
          annotationStore: annotationStore,
        ),
      );
      await tester.pumpAndSettle();

      // Verify annotated Text.rich keeps TextPainter height within available layout height
      final pageViewSize = tester.getSize(
        find.byKey(const Key('reader_pageview')),
      );
      final pageTextWidget = tester.widget<Text>(
        find.byKey(const Key('reader_page_text_0')),
      );
      expect(pageTextWidget.textSpan, isNotNull);
      final maxTextWidth = pageViewSize.width - EchoMetrics.space3 * 2;
      final maxTextHeight = pageViewSize.height - EchoMetrics.space2 * 2;
      final measured = TextPainter(
        text: pageTextWidget.textSpan!,
        textDirection: TextDirection.ltr,
        textHeightBehavior: pageTextWidget.textHeightBehavior,
      )..layout(maxWidth: maxTextWidth);
      expect(measured.height, lessThanOrEqualTo(maxTextHeight));

      // Open notes sheet and tap chapter 3 annotation to jump there
      await tester.tap(find.byKey(const Key('reader_pageview')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reader_notes_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('annotation_item_ann_ch2')), findsOneWidget);

      await tester.tap(find.byKey(const Key('annotation_item_ann_ch2')));
      await tester.pumpAndSettle();

      expect(find.textContaining('第3章第1段'), findsOneWidget);
    });

    testWidgets(
      'BookDetailPage displays detail_annotations_card immediately when annotations exist for book fileHash',
      (WidgetTester tester) async {
        final api = await makeApi();
        final annotationStore = MemoryReadingAnnotationStore();
        final now = DateTime.utc(2026, 11, 24, 12, 0);
        await annotationStore.upsert(
          ReadingAnnotation(
            id: 'detail_hl_1',
            bookHash: _stubBookHash,
            chapterIndex: 0,
            startOffset: 0,
            endOffset: 7,
            quote: '第1章第1段',
            note: '迁移过来的笔记',
            chapterTitle: '第 1 章',
            createdAt: now,
            updatedAt: now,
          ),
        );

        final cfgStorage = MemoryStandaloneConfigStorage(
          const StandaloneConfig(onboardingCompleted: true),
        );
        final cfgCtrl = StandaloneConfigController(
          cfgStorage,
          const StandaloneConfig(onboardingCompleted: true),
        );
        final ttsMgr = TtsModelManager(cfgCtrl);

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              echoApiProvider.overrideWithValue(api),
              standaloneConfigStorageProvider.overrideWithValue(cfgStorage),
              standaloneConfigProvider.overrideWith((_) => cfgCtrl),
              ttsModelManagerProvider.overrideWith((_) => ttsMgr),
              readingStoreProvider.overrideWithValue(MemoryReadingStore()),
              readingAnnotationStoreProvider.overrideWithValue(annotationStore),
            ],
            child: MaterialApp(
              theme: buildEchoTheme(Brightness.dark, darkTokens),
              home: BookDetailPage(book: book),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('detail_annotations_card')), findsOneWidget);
      },
    );

    testWidgets(
      'selection toolbar never overlaps selected text or handles with status bar padding',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 720);
        tester.view.devicePixelRatio = 1.0;
        tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
        tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 24);
        addTearDown(tester.view.reset);
        ChapterPaginationCache.instance.clear();

        final api = await makeApi();
        final readingStore = MemoryReadingStore();
        final annotationStore = MemoryReadingAnnotationStore();

        await tester.pumpWidget(
          buildReaderApp(
            api: api,
            readingStore: readingStore,
            annotationStore: annotationStore,
          ),
        );
        await tester.pumpAndSettle();

        final textFinder = find.byKey(const Key('reader_page_text_0'));
        final textRect = tester.getRect(textFinder);
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: textFinder, matching: find.byType(RichText)),
        );

        Rect lineRectAt(Offset globalHit) {
          final pos = paragraph.getPositionForOffset(
            paragraph.globalToLocal(globalHit),
          );
          final nextOffset = (pos.offset + 1).clamp(
            0,
            paragraph.text.toPlainText().length,
          );
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: pos.offset, extentOffset: nextOffset),
          );
          expect(boxes, isNotEmpty);
          final box = boxes.first;
          return Rect.fromPoints(
            paragraph.localToGlobal(Offset(box.left, box.top)),
            paragraph.localToGlobal(Offset(box.right, box.bottom)),
          );
        }

        // 1. Top-line selection: too close to AppBar above -> must place below text & handles.
        final topHit = Offset(textRect.left + 48, textRect.top + 18);
        final topLineRect = lineRectAt(topHit);
        await tester.longPressAt(topHit);
        await tester.pumpAndSettle();

        final toolbarFinder = find.byKey(const Key('reader_selection_toolbar'));
        expect(toolbarFinder, findsOneWidget);
        final topToolbarRect = tester.getRect(toolbarFinder);
        final topProtectedArea = Rect.fromLTRB(
          0,
          topLineRect.top,
          360,
          topLineRect.bottom + 32,
        );
        expect(topToolbarRect.overlaps(topProtectedArea), isFalse);
        expect(topToolbarRect.top, greaterThanOrEqualTo(topLineRect.bottom + 32));
        expect(topToolbarRect.left, greaterThanOrEqualTo(12.0));
        expect(topToolbarRect.right, lessThanOrEqualTo(348.0));
        expect(topToolbarRect.bottom, lessThanOrEqualTo(720.0 - 28.0));

        // Clear selection cleanly via highlight action.
        await tester.tap(find.byKey(const Key('selection_action_highlight')));
        await tester.pumpAndSettle();
        expect(toolbarFinder, findsNothing);

        // 2. Lower/middle-line selection: plenty of room above -> must place above text.
        final midHit = Offset(textRect.left + 80, textRect.top + 220);
        final midLineRect = lineRectAt(midHit);
        await tester.longPressAt(midHit);
        await tester.pumpAndSettle();

        expect(toolbarFinder, findsOneWidget);
        final midToolbarRect = tester.getRect(toolbarFinder);
        final midProtectedArea = Rect.fromLTRB(
          0,
          midLineRect.top,
          360,
          midLineRect.bottom + 32,
        );
        expect(midToolbarRect.overlaps(midProtectedArea), isFalse);
        expect(midToolbarRect.bottom, lessThanOrEqualTo(midLineRect.top - 8));
        expect(midToolbarRect.top, greaterThanOrEqualTo(48.0));
        expect(midToolbarRect.left, greaterThanOrEqualTo(12.0));
        expect(midToolbarRect.right, lessThanOrEqualTo(348.0));
      },
    );
  });

  group('computeSelectionToolbarOffset', () {
    const overlaySize = Size(360, 720);
    const childSize = Size(272, 82);
    const safeTop = 48.0; // 44dp status bar + 4dp safety margin
    const safeBottom = 28.0; // 24dp nav inset + 4dp safety margin
    const contentTop = 104.0; // 44dp status bar + 56dp AppBar + 4dp gap
    const contentBottom = 76.0; // 24dp nav inset + 52dp bottom bar

    test('places toolbar above middle selection inside content bounds', () {
      const sel = Rect.fromLTRB(40, 260, 320, 340);
      final offset = computeSelectionToolbarOffset(
        overlaySize: overlaySize,
        childSize: childSize,
        selectionRect: sel,
        safeTop: safeTop,
        safeBottom: safeBottom,
        contentTop: contentTop,
        contentBottom: contentBottom,
      );
      final rect = offset & childSize;
      expect(rect.overlaps(sel), isFalse);
      expect(rect.bottom, closeTo(sel.top - 12.0, 0.01));
      expect(rect.top, greaterThanOrEqualTo(contentTop));
    });

    test('places toolbar below top-line selection clearing handles', () {
      const sel = Rect.fromLTRB(40, 120, 320, 170);
      final offset = computeSelectionToolbarOffset(
        overlaySize: overlaySize,
        childSize: childSize,
        selectionRect: sel,
        safeTop: safeTop,
        safeBottom: safeBottom,
        contentTop: contentTop,
        contentBottom: contentBottom,
      );
      final rect = offset & childSize;
      expect(rect.overlaps(sel), isFalse);
      expect(rect.top, closeTo(sel.bottom + 38.0, 0.01));
      expect(rect.bottom, lessThanOrEqualTo(overlaySize.height - contentBottom));
    });

    test('borrows AppBar area before overlapping tall selection when bottom is tight', () {
      const sel = Rect.fromLTRB(40, 145, 320, 580);
      final offset = computeSelectionToolbarOffset(
        overlaySize: overlaySize,
        childSize: childSize,
        selectionRect: sel,
        safeTop: safeTop,
        safeBottom: safeBottom,
        contentTop: contentTop,
        contentBottom: contentBottom,
      );
      final rect = offset & childSize;
      expect(rect.overlaps(sel), isFalse);
      expect(rect.top, greaterThanOrEqualTo(safeTop));
      expect(rect.bottom, lessThan(sel.top));
    });

    test('borrows bottom-bar area when tall selection reaches near AppBar', () {
      const sel = Rect.fromLTRB(40, 120, 320, 565);
      final offset = computeSelectionToolbarOffset(
        overlaySize: overlaySize,
        childSize: childSize,
        selectionRect: sel,
        safeTop: safeTop,
        safeBottom: safeBottom,
        contentTop: contentTop,
        contentBottom: contentBottom,
      );
      final rect = offset & childSize;
      expect(rect.overlaps(sel), isFalse);
      expect(rect.top, greaterThan(sel.bottom));
      expect(rect.bottom, lessThanOrEqualTo(overlaySize.height - safeBottom));
    });

    test('falls back safely inside safe area when selection spans whole viewport', () {
      const sel = Rect.fromLTRB(20, 108, 340, 635);
      final offset = computeSelectionToolbarOffset(
        overlaySize: overlaySize,
        childSize: childSize,
        selectionRect: sel,
        safeTop: safeTop,
        safeBottom: safeBottom,
        contentTop: contentTop,
        contentBottom: contentBottom,
      );
      expect(offset.dy, closeTo(safeTop, 0.01));
      expect(
        offset.dy + childSize.height,
        lessThanOrEqualTo(overlaySize.height - safeBottom),
      );
    });

    test('clamps horizontal coordinates within 12dp screen margins', () {
      const leftSel = Rect.fromLTRB(16, 260, 48, 284);
      final leftOffset = computeSelectionToolbarOffset(
        overlaySize: overlaySize,
        childSize: childSize,
        selectionRect: leftSel,
        safeTop: safeTop,
        safeBottom: safeBottom,
        contentTop: contentTop,
        contentBottom: contentBottom,
      );
      expect(leftOffset.dx, closeTo(12.0, 0.01));

      const rightSel = Rect.fromLTRB(310, 260, 344, 284);
      final rightOffset = computeSelectionToolbarOffset(
        overlaySize: overlaySize,
        childSize: childSize,
        selectionRect: rightSel,
        safeTop: safeTop,
        safeBottom: safeBottom,
        contentTop: contentTop,
        contentBottom: contentBottom,
      );
      expect(rightOffset.dx + childSize.width, closeTo(348.0, 0.01));
    });
  });

  group('reader_selection_geometry', () {
    test('normalizeSelectionBoxes filters degenerate boxes and falls back safely', () {
      const zeroWidth = TextBox.fromLTRBD(10, 20, 10, 42, TextDirection.ltr);
      const zeroHeight = TextBox.fromLTRBD(10, 20, 30, 20, TextDirection.ltr);
      const valid = TextBox.fromLTRBD(10, 20, 40, 42, TextDirection.ltr);

      final filtered = normalizeSelectionBoxes([zeroWidth, valid, zeroHeight]);
      expect(filtered, hasLength(1));
      expect(filtered.single.left, 10);
      expect(filtered.single.right, 40);

      final fallback = normalizeSelectionBoxes([zeroWidth, zeroHeight]);
      expect(fallback, hasLength(2));
    });

    test('computeSelectionHandleLayout avoids single-char touch overlap and clamps edges', () {
      const overlaySize = Size(360, 720);
      final start = computeSelectionHandleLayout(
        anchor: const Offset(100, 200),
        isStart: true,
        overlaySize: overlaySize,
      );
      final end = computeSelectionHandleLayout(
        anchor: const Offset(118, 200),
        isStart: false,
        overlaySize: overlaySize,
      );

      final startRect = Rect.fromLTWH(
        start.touchLeft,
        start.touchTop,
        start.touchSize,
        start.touchSize,
      );
      final endRect = Rect.fromLTWH(
        end.touchLeft,
        end.touchTop,
        end.touchSize,
        end.touchSize,
      );
      expect(startRect.overlaps(endRect), isFalse);
      // Visual teardrop tips align cleanly at the boundaries.
      expect(
        start.touchLeft + start.visualLeftInTouch + start.visualSize,
        closeTo(100, 0.01),
      );
      expect(
        end.touchLeft + end.visualLeftInTouch,
        closeTo(118, 0.01),
      );

      // Left, right, and bottom edge clamping.
      final leftEdge = computeSelectionHandleLayout(
        anchor: const Offset(4, 712),
        isStart: true,
        overlaySize: overlaySize,
      );
      expect(leftEdge.touchLeft, greaterThanOrEqualTo(0));
      expect(leftEdge.touchTop + leftEdge.touchSize, lessThanOrEqualTo(720));
      expect(
        leftEdge.touchLeft + leftEdge.visualLeftInTouch,
        greaterThanOrEqualTo(2),
      );
      expect(
        leftEdge.touchTop + leftEdge.visualTopInTouch + leftEdge.visualSize,
        lessThanOrEqualTo(718),
      );

      final rightEdge = computeSelectionHandleLayout(
        anchor: const Offset(356, 200),
        isStart: false,
        overlaySize: overlaySize,
      );
      expect(rightEdge.touchLeft + rightEdge.touchSize, lessThanOrEqualTo(360));
      expect(
        rightEdge.touchLeft + rightEdge.visualLeftInTouch + rightEdge.visualSize,
        lessThanOrEqualTo(358),
      );
    });

    test('computeDraggedSelectionRange handles expand, shrink, cross-over, equal anchor, and newlines', () {
      const text = '第一行文字\n第二行测试内容';

      // Drag end forward & shrink backward.
      final forward = computeDraggedSelectionRange(
        anchor: 1,
        currentOffset: 4,
        textLength: text.length,
        preferForwardOnEqual: true,
        text: text,
      )!;
      expect((forward.start, forward.end, forward.movingIsStart), (1, 4, false));

      // Drag end across anchor to the left -> flips smoothly.
      final crossedLeft = computeDraggedSelectionRange(
        anchor: 8,
        currentOffset: 2,
        textLength: text.length,
        preferForwardOnEqual: true,
        text: text,
      )!;
      expect(
        (crossedLeft.start, crossedLeft.end, crossedLeft.movingIsStart),
        (2, 8, true),
      );

      // Drag start across anchor to the right -> flips smoothly.
      final crossedRight = computeDraggedSelectionRange(
        anchor: 3,
        currentOffset: 9,
        textLength: text.length,
        preferForwardOnEqual: false,
        text: text,
      )!;
      expect(
        (crossedRight.start, crossedRight.end, crossedRight.movingIsStart),
        (3, 9, false),
      );

      // Equal offset never collapses to empty.
      final equalForward = computeDraggedSelectionRange(
        anchor: 3,
        currentOffset: 3,
        textLength: text.length,
        preferForwardOnEqual: true,
        text: text,
      )!;
      expect(equalForward.end - equalForward.start, 1);
      expect(equalForward.start, 3);

      final equalBackward = computeDraggedSelectionRange(
        anchor: 3,
        currentOffset: 3,
        textLength: text.length,
        preferForwardOnEqual: false,
        text: text,
      )!;
      expect(equalBackward.end - equalBackward.start, 1);
      expect(equalBackward.end, 3);

      // Leading/trailing newline stripped when multi-char.
      final trimmed = computeDraggedSelectionRange(
        anchor: 5,
        currentOffset: 9,
        textLength: text.length,
        preferForwardOnEqual: true,
        text: text,
      )!;
      expect(text.substring(trimmed.start, trimmed.end), '第二行');
    });

    test('computeLongPressSweepRange includes hit character in both directions', () {
      const text = '乱哄哄的教室里\n认真诵读';
      final rightSweep = computeLongPressSweepRange(
        hitOffset: 2,
        currentOffset: 5,
        textLength: text.length,
        text: text,
      )!;
      expect((rightSweep.start, rightSweep.end, rightSweep.movingIsStart), (2, 5, false));

      final leftSweep = computeLongPressSweepRange(
        hitOffset: 4,
        currentOffset: 1,
        textLength: text.length,
        text: text,
      )!;
      expect((leftSweep.start, leftSweep.end, leftSweep.movingIsStart), (1, 5, true));
    });

    test('computeMagnifierRect floats above middle text, flips below near top, and clamps horizontally', () {
      const overlaySize = Size(360, 720);
      final midRect = computeMagnifierRect(
        overlaySize: overlaySize,
        focalPoint: const Offset(180, 320),
        fingerPoint: const Offset(180, 345),
        safeTop: 44,
        safeBottom: 24,
      );
      expect(midRect.bottom, lessThan(320));
      expect(midRect.top, greaterThanOrEqualTo(48));

      final topRect = computeMagnifierRect(
        overlaySize: overlaySize,
        focalPoint: const Offset(18, 70),
        fingerPoint: const Offset(18, 95),
        safeTop: 44,
        safeBottom: 24,
      );
      expect(topRect.top, greaterThan(95));
      expect(topRect.left, closeTo(12, 0.01));

      final rightRect = computeMagnifierRect(
        overlaySize: overlaySize,
        focalPoint: const Offset(352, 320),
        fingerPoint: const Offset(352, 345),
        safeTop: 44,
        safeBottom: 24,
      );
      expect(rightRect.right, closeTo(348, 0.01));
    });
  });

  group('Reader selection handle & sweep interactions', () {
    testWidgets(
      'handle horizontal drag adjusts selection accurately without jumping lines and toggles magnifier',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        ChapterPaginationCache.instance.clear();

        final api = await makeApi();
        final readingStore = MemoryReadingStore();
        final annotationStore = MemoryReadingAnnotationStore();

        await tester.pumpWidget(
          buildReaderApp(
            api: api,
            readingStore: readingStore,
            annotationStore: annotationStore,
          ),
        );
        await tester.pumpAndSettle();

        final textRect = tester.getRect(
          find.byKey(const Key('reader_page_text_0')),
        );
        await tester.longPressAt(Offset(textRect.left + 140, textRect.top + 18));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('reader_selection_toolbar')), findsOneWidget);
        final endHandle = find.byKey(const Key('reader_selection_handle_end'));
        expect(endHandle, findsOneWidget);

        final dragGesture = await tester.startGesture(tester.getCenter(endHandle));
        await tester.pump();
        await dragGesture.moveBy(const Offset(-25, 0));
        await tester.pump();
        await dragGesture.moveBy(const Offset(-35, 0));
        await tester.pump(const Duration(milliseconds: 200));

        // During handle drag: toolbar hides and magnifier is visible.
        expect(find.byKey(const Key('reader_selection_toolbar')), findsNothing);
        expect(find.byKey(const Key('reader_selection_magnifier')), findsOneWidget);

        await dragGesture.up();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('reader_selection_magnifier')), findsNothing);
        expect(find.byKey(const Key('reader_selection_toolbar')), findsOneWidget);

        await tester.tap(find.byKey(const Key('selection_action_highlight')));
        await tester.pumpAndSettle();

        final saved = await annotationStore.listForBook(_stubBookHash);
        expect(saved, hasLength(1));
        final quote = saved.single.quote;
        expect(quote, isNotEmpty);
        // Must remain on first paragraph without jumping into paragraph 2.
        expect(quote, isNot(contains('第1章第2段')));
        expect(quote, isNot(contains('\n')));
        // Should be shorter than the full clause before shrinking.
        expect(quote.length, lessThan('乱哄哄的教室里惟有一个认真诵读课文的女生'.length));
      },
    );

    testWidgets(
      'start handle crossing past selection end flips smoothly without collapsing selection',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        ChapterPaginationCache.instance.clear();

        final api = await makeApi();
        final readingStore = MemoryReadingStore();
        final annotationStore = MemoryReadingAnnotationStore();

        await tester.pumpWidget(
          buildReaderApp(
            api: api,
            readingStore: readingStore,
            annotationStore: annotationStore,
          ),
        );
        await tester.pumpAndSettle();

        final textRect = tester.getRect(
          find.byKey(const Key('reader_page_text_0')),
        );
        await tester.longPressAt(Offset(textRect.left + 48, textRect.top + 18));
        await tester.pumpAndSettle();

        final startHandle = find.byKey(const Key('reader_selection_handle_start'));
        final endHandle = find.byKey(const Key('reader_selection_handle_end'));
        final startCenter = tester.getCenter(startHandle);
        final endCenter = tester.getCenter(endHandle);
        final crossDelta = (endCenter.dx - startCenter.dx).abs() + 80.0;

        final gesture = await tester.startGesture(startCenter);
        await tester.pump();
        await gesture.moveBy(Offset(crossDelta / 2, 0));
        await tester.pump();
        await gesture.moveBy(Offset(crossDelta / 2, 0));
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byKey(const Key('reader_selection_magnifier')), findsOneWidget);
        await gesture.up();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('reader_selection_toolbar')), findsOneWidget);
        await tester.tap(find.byKey(const Key('selection_action_highlight')));
        await tester.pumpAndSettle();

        final saved = await annotationStore.listForBook(_stubBookHash);
        expect(saved, hasLength(1));
        expect(saved.single.quote, isNotEmpty);
      },
    );

    testWidgets(
      'tapping a selection handle preserves selection and toolbar',
      (WidgetTester tester) async {
        ChapterPaginationCache.instance.clear();
        final api = await makeApi();
        final readingStore = MemoryReadingStore();
        final annotationStore = MemoryReadingAnnotationStore();

        await tester.pumpWidget(
          buildReaderApp(
            api: api,
            readingStore: readingStore,
            annotationStore: annotationStore,
          ),
        );
        await tester.pumpAndSettle();

        final textRect = tester.getRect(
          find.byKey(const Key('reader_page_text_0')),
        );
        await tester.longPressAt(Offset(textRect.left + 80, textRect.top + 18));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('reader_selection_toolbar')), findsOneWidget);
        await tester.tap(find.byKey(const Key('reader_selection_handle_start')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('reader_selection_toolbar')), findsOneWidget);
        expect(find.byKey(const Key('reader_selection_handle_start')), findsOneWidget);
        expect(find.byKey(const Key('reader_selection_handle_end')), findsOneWidget);
      },
    );

    testWidgets(
      'long press respects move dead-zone and sweeps accurately from hit character',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        ChapterPaginationCache.instance.clear();

        final api = await makeApi();
        final readingStore = MemoryReadingStore();
        final annotationStore = MemoryReadingAnnotationStore();

        await tester.pumpWidget(
          buildReaderApp(
            api: api,
            readingStore: readingStore,
            annotationStore: annotationStore,
          ),
        );
        await tester.pumpAndSettle();

        final textRect = tester.getRect(
          find.byKey(const Key('reader_page_text_0')),
        );
        final hit = Offset(textRect.left + 180, textRect.top + 18);

        // 1. Small jitter (< 10dp) keeps the full smart initial clause selection.
        final jitterGesture = await tester.startGesture(hit);
        await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
        await jitterGesture.moveBy(const Offset(4, 0));
        await tester.pump();
        expect(find.byKey(const Key('reader_selection_magnifier')), findsNothing);
        await jitterGesture.up();
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('selection_action_highlight')));
        await tester.pumpAndSettle();

        var saved = await annotationStore.listForBook(_stubBookHash);
        expect(saved, hasLength(1));
        expect(saved.single.quote, '乱哄哄的教室里惟有一个认真诵读课文的女生');

        // 2. Large sweep (> 10dp) sweeps from the pressed character instead of clause start.
        final sweepHit = Offset(textRect.left + 165, textRect.top + 42);
        final sweepGesture = await tester.startGesture(sweepHit);
        await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
        await sweepGesture.moveBy(const Offset(60, 0));
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byKey(const Key('reader_selection_magnifier')), findsOneWidget);
        expect(find.byKey(const Key('reader_selection_toolbar')), findsNothing);

        await sweepGesture.up();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('reader_selection_toolbar')), findsOneWidget);

        await tester.tap(find.byKey(const Key('selection_action_highlight')));
        await tester.pumpAndSettle();

        saved = await annotationStore.listForBook(_stubBookHash);
        expect(saved, hasLength(2));
        final sweptQuote = saved.last.quote;
        expect(sweptQuote, isNotEmpty);
        expect(sweptQuote.startsWith('乱哄哄'), isFalse);
      },
    );
  });
}
