import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:echo/core/ai/ai_chat_service.dart';
import 'package:echo/core/ai/ai_models.dart';
import 'package:echo/core/ai/ai_provider_store.dart';
import 'package:echo/core/api/echo_api.dart';
import 'package:echo/core/api/models.dart';
import 'package:echo/core/auth/token_store.dart';
import 'package:echo/core/notes/reading_annotation_store.dart';
import 'package:echo/core/reader/reading_store.dart';
import 'package:echo/design/echo_theme.dart';
import 'package:echo/design/echo_tokens.dart';
import 'package:echo/features/auth/auth_controller.dart';
import 'package:echo/features/reader/reader_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'tokens_fixtures.dart';

class _AiReaderStubAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options, [
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ]) async {
    Map<String, dynamic> body;
    switch (options.uri.path) {
      case '/api/library/88/chapters':
        body = <String, dynamic>{
          'chapters': <Map<String, dynamic>>[
            for (var i = 0; i < 2; i++)
              <String, dynamic>{
                'index': i,
                'title': '第 ${i + 1} 章',
                'chars': 300,
                'preview': '第${i + 1}章预览',
                'text': List<String>.generate(
                  6,
                  (p) => '第${i + 1}章第${p + 1}段：他这人一向锱铢必较，连一分钱也要算清楚。',
                ).join('\n\n'),
              },
          ],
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

class _RecordingAiChatService implements AiChatService {
  final List<List<AiChatMessage>> calls = <List<AiChatMessage>>[];

  @override
  Future<String> chat({
    required AiProviderProfile provider,
    required List<AiChatMessage> messages,
    int maxTokens = 2000,
    double temperature = 0.7,
    CancelToken? cancelToken,
  }) async {
    calls.add(List<AiChatMessage>.of(messages));
    return '这是 AI 的阅读理解。';
  }

  @override
  Future<String> testConnection(AiProviderProfile provider) async => '连接成功';

  @override
  Future<List<String>> listModels(AiProviderProfile provider) async => const [];
}

void main() {
  final darkTokens = EchoTokens.fromColors(darkColors, Brightness.dark);
  const book = LibraryBook(
    id: 88,
    title: '一地鸡毛',
    authors: <String>['刘震云'],
    format: 'epub',
  );
  const profile = AiProviderProfile(
    id: 'ai_reader',
    name: 'DeepSeek',
    baseUrl: 'https://api.deepseek.com/v1',
    apiKey: 'sk-demo',
    model: 'deepseek-chat',
    presetId: 'deepseek',
  );

  Future<void> pumpReader(
    WidgetTester tester,
    _RecordingAiChatService fake,
  ) async {
    final tokenStore = MemoryTokenStore();
    await tokenStore.write('echo_pat_ai_reader');
    final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8090'))
      ..httpClientAdapter = _AiReaderStubAdapter();
    final api = EchoApi(dio: dio, tokenStore: tokenStore);
    final store = MemoryAiProviderStore(
      const AiProviderConfigData(
        profiles: <AiProviderProfile>[profile],
        activeId: 'ai_reader',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          echoApiProvider.overrideWithValue(api),
          readingStoreProvider.overrideWithValue(MemoryReadingStore()),
          readingAnnotationStoreProvider.overrideWithValue(
            MemoryReadingAnnotationStore(),
          ),
          aiProviderStoreProvider.overrideWithValue(store),
          aiChatServiceProvider.overrideWithValue(fake),
        ],
        child: MaterialApp(
          theme: buildEchoTheme(Brightness.dark, darkTokens),
          home: const ReaderPageView(book: book),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> selectText(WidgetTester tester) async {
    final textRect = tester.getRect(
      find.byKey(const Key('reader_page_text_0')),
    );
    await tester.longPressAt(Offset(textRect.left + 56, textRect.top + 18));
    await tester.pumpAndSettle();
  }

  testWidgets('划词工具栏提供释义与问 AI，释义自动携带书籍/章节/原文上下文', (tester) async {
    final fake = _RecordingAiChatService();
    await pumpReader(tester, fake);
    await selectText(tester);

    expect(find.byKey(const Key('selection_action_explain')), findsOneWidget);
    expect(find.byKey(const Key('selection_action_ask_ai')), findsOneWidget);

    await tester.tap(find.byKey(const Key('selection_action_explain')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai_assistant_sheet')), findsOneWidget);
    expect(find.byKey(const Key('ai_assistant_quote_card')), findsOneWidget);
    expect(fake.calls, hasLength(1));
    final joined = fake.calls.single.map((m) => m.content).join('\n');
    expect(joined, contains('一地鸡毛'));
    expect(joined, contains('刘震云'));
    expect(joined, contains('第 1 章'));
    expect(joined, contains('<selected_text>'));
    expect(joined, contains('锱铢必较'));
    expect(joined, contains('请解释'));
    expect(find.byKey(const Key('ai_assistant_answer')), findsOneWidget);
  });

  testWidgets('问 AI 打开后可追问，划词原文始终在上下文中', (tester) async {
    final fake = _RecordingAiChatService();
    await pumpReader(tester, fake);
    await selectText(tester);

    await tester.tap(find.byKey(const Key('selection_action_ask_ai')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai_assistant_sheet')), findsOneWidget);
    expect(fake.calls, isEmpty);

    await tester.enterText(
      find.byKey(const Key('ai_assistant_input')),
      '这个词为什么用在这里？',
    );
    await tester.tap(find.byKey(const Key('ai_assistant_send')));
    await tester.pumpAndSettle();

    expect(fake.calls, hasLength(1));
    final joined = fake.calls.single.map((m) => m.content).join('\n');
    expect(joined, contains('这个词为什么用在这里？'));
    expect(joined, contains('锱铢必较'));
    expect(joined, contains('一地鸡毛'));
    expect(find.byKey(const Key('ai_assistant_user_message')), findsOneWidget);
    expect(find.byKey(const Key('ai_assistant_answer')), findsOneWidget);
  });
}
