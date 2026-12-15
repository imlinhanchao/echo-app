import 'package:dio/dio.dart';
import 'package:echo/core/ai/ai_chat_service.dart';
import 'package:echo/core/ai/ai_models.dart';
import 'package:echo/core/ai/ai_provider_store.dart';
import 'package:echo/design/echo_theme.dart';
import 'package:echo/design/echo_tokens.dart';
import 'package:echo/features/ai/ai_provider_settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'tokens_fixtures.dart';

class _FakeAiChatService implements AiChatService {
  int testCalls = 0;
  int chatCalls = 0;
  int listCalls = 0;
  List<String> modelIds = const <String>['deepseek-chat', 'deepseek-reasoner'];

  @override
  Future<String> chat({
    required AiProviderProfile provider,
    required List<AiChatMessage> messages,
    int maxTokens = 2000,
    double temperature = 0.7,
    CancelToken? cancelToken,
  }) async {
    chatCalls++;
    return 'AI 回答';
  }

  @override
  Future<String> testConnection(AiProviderProfile provider) async {
    testCalls++;
    return '连接成功';
  }

  @override
  Future<List<String>> listModels(AiProviderProfile provider) async {
    listCalls++;
    return modelIds;
  }
}

void main() {
  final darkTokens = EchoTokens.fromColors(darkColors, Brightness.dark);
  const profile = AiProviderProfile(
    id: 'ai_demo',
    name: 'DeepSeek',
    baseUrl: 'https://api.deepseek.com/v1',
    apiKey: 'sk-demo',
    model: 'deepseek-chat',
    presetId: 'deepseek',
  );

  Widget buildPage({
    required AiProviderStore store,
    required AiChatService ai,
  }) {
    return ProviderScope(
      overrides: <Override>[
        aiProviderStoreProvider.overrideWithValue(store),
        aiChatServiceProvider.overrideWithValue(ai),
      ],
      child: MaterialApp(
        theme: buildEchoTheme(Brightness.dark, darkTokens),
        home: const AiProviderSettingsPage(),
      ),
    );
  }

  testWidgets('AI 供应商设置页展示配置、测试连接并编辑保存', (tester) async {
    final store = MemoryAiProviderStore(
      const AiProviderConfigData(
        profiles: <AiProviderProfile>[profile],
        activeId: 'ai_demo',
      ),
    );
    final fake = _FakeAiChatService();

    await tester.pumpWidget(buildPage(store: store, ai: fake));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai_provider_settings_page')), findsOneWidget);
    expect(find.byKey(const Key('ai_provider_card_ai_demo')), findsOneWidget);
    expect(find.text('默认'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai_provider_test_ai_demo')));
    await tester.pumpAndSettle();
    expect(fake.testCalls, 1);
    expect(find.textContaining('连接成功'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai_provider_edit_ai_demo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai_provider_model_input')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('ai_provider_model_input')),
      'deepseek-reasoner',
    );
    await tester.ensureVisible(
      find.byKey(const Key('ai_provider_save_button')),
    );
    await tester.tap(find.byKey(const Key('ai_provider_save_button')));
    await tester.pumpAndSettle();

    expect(store.value.profiles, hasLength(1));
    expect(store.value.profiles.first.model, 'deepseek-reasoner');
  });

  testWidgets('从 API 读取模型列表并通过下拉框选择', (tester) async {
    final store = MemoryAiProviderStore(
      const AiProviderConfigData(
        profiles: <AiProviderProfile>[profile],
        activeId: 'ai_demo',
      ),
    );
    final fake = _FakeAiChatService()
      ..modelIds = const <String>[
        'deepseek-chat',
        'deepseek-reasoner',
        'deepseek-v3',
      ];

    await tester.pumpWidget(buildPage(store: store, ai: fake));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('ai_provider_edit_ai_demo')));
    await tester.pumpAndSettle();
    expect(fake.listCalls, greaterThanOrEqualTo(1));
    expect(
      find.byKey(const Key('ai_provider_fetch_models_button')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('ai_provider_model_dropdown')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai_provider_model_dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('deepseek-reasoner').last);
    await tester.pumpAndSettle();

    final modelField = tester.widget<TextField>(
      find.byKey(const Key('ai_provider_model_input')),
    );
    expect(modelField.controller?.text, 'deepseek-reasoner');

    await tester.ensureVisible(
      find.byKey(const Key('ai_provider_save_button')),
    );
    await tester.tap(find.byKey(const Key('ai_provider_save_button')));
    await tester.pumpAndSettle();
    expect(store.value.profiles.first.model, 'deepseek-reasoner');
  });

  testWidgets('空列表时可通过预设添加供应商', (tester) async {
    final store = MemoryAiProviderStore();
    final fake = _FakeAiChatService();

    await tester.pumpWidget(buildPage(store: store, ai: fake));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai_provider_empty')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ai_provider_empty_add')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('ai_provider_preset_dropdown')),
      findsOneWidget,
    );
    final modelField = tester.widget<TextField>(
      find.byKey(const Key('ai_provider_model_input')),
    );
    expect(modelField.controller?.text, 'deepseek-chat');

    await tester.enterText(
      find.byKey(const Key('ai_provider_api_key_input')),
      'sk-new',
    );
    await tester.ensureVisible(
      find.byKey(const Key('ai_provider_save_button')),
    );
    await tester.tap(find.byKey(const Key('ai_provider_save_button')));
    await tester.pumpAndSettle();

    expect(store.value.profiles, hasLength(1));
    final saved = store.value.profiles.first;
    expect(saved.presetId, 'deepseek');
    expect(saved.model, 'deepseek-chat');
    expect(saved.apiKey, 'sk-new');
    expect(store.value.activeId, saved.id);
  });
}
