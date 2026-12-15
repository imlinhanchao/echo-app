import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:echo/core/ai/ai_chat_service.dart';
import 'package:echo/core/ai/ai_models.dart';
import 'package:echo/core/ai/ai_prompts.dart';
import 'package:echo/core/ai/ai_provider_store.dart';
import 'package:echo/features/ai/ai_providers_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this.responder);

  final Future<ResponseBody> Function(RequestOptions options) responder;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options, [
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ]) async {
    requests.add(options);
    return responder(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>['application/json'],
    },
  );
}

void main() {
  group('AI Base URL 规范化', () {
    test('补协议、去尾斜杠，本地地址使用 http', () {
      expect(
        normalizeAiBaseUrl('api.deepseek.com/v1/'),
        'https://api.deepseek.com/v1',
      );
      expect(
        normalizeAiBaseUrl('192.168.1.8:8080/v1/'),
        'http://192.168.1.8:8080/v1',
      );
      expect(
        normalizeAiBaseUrl('https://api.moonshot.cn/v1'),
        'https://api.moonshot.cn/v1',
      );
      expect(normalizeAiBaseUrl('   '), '');
    });

    test('校验非法地址', () {
      expect(validateAiBaseUrl(''), isNotNull);
      expect(validateAiBaseUrl('ftp://example.com'), isNotNull);
      expect(validateAiBaseUrl('api.deepseek.com/v1'), isNull);
    });

    test('解析为 /chat/completions 端点', () {
      expect(
        resolveAiChatCompletionsUri('https://api.deepseek.com/v1').toString(),
        'https://api.deepseek.com/v1/chat/completions',
      );
      expect(
        resolveAiChatCompletionsUri('https://api.openai.com').toString(),
        'https://api.openai.com/v1/chat/completions',
      );
      expect(
        resolveAiChatCompletionsUri(
          'https://open.bigmodel.cn/api/paas/v4/',
        ).toString(),
        'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      );
      expect(
        resolveAiChatCompletionsUri(
          'https://proxy.example.com/v1/chat/completions',
        ).toString(),
        'https://proxy.example.com/v1/chat/completions',
      );
      expect(
        resolveAiEndpointUri(
          'https://opencode.ai/inference/openai/v1',
          AiApiProtocol.responses,
        ).toString(),
        'https://opencode.ai/inference/openai/v1/responses',
      );
      expect(
        resolveAiEndpointUri(
          'https://opencode.ai/inference/anthropic/v1',
          AiApiProtocol.anthropicMessages,
        ).toString(),
        'https://opencode.ai/inference/anthropic/v1/messages',
      );
      expect(
        resolveAiEndpointUri(
          'https://opencode.ai/inference/go',
          AiApiProtocol.chatCompletions,
        ).toString(),
        'https://opencode.ai/inference/go/openai/v1/chat/completions',
      );
      expect(
        resolveAiEndpointUri(
          'https://opencode.ai/inference/go',
          AiApiProtocol.responses,
        ).toString(),
        'https://opencode.ai/inference/go/openai/v1/responses',
      );
      expect(
        resolveAiEndpointUri(
          'https://opencode.ai/inference/go',
          AiApiProtocol.anthropicMessages,
        ).toString(),
        'https://opencode.ai/inference/go/anthropic/v1/messages',
      );
      expect(
        resolveAiEndpointUri(
          'https://opencode.ai/zen/go/v1',
          AiApiProtocol.chatCompletions,
        ).toString(),
        'https://opencode.ai/zen/go/v1/chat/completions',
      );
      expect(
        resolveAiEndpointUri(
          'https://api.x.ai/v1',
          AiApiProtocol.chatCompletions,
        ).toString(),
        'https://api.x.ai/v1/chat/completions',
      );
      expect(isOpenCodeGoBaseUrl('https://opencode.ai/inference/go'), isTrue);
      expect(isOpenCodeGoBaseUrl('https://opencode.ai/inference'), isFalse);
    });

    test('解析模型列表 API 地址', () {
      expect(
        resolveAiModelsUri('https://opencode.ai/inference/go').toString(),
        'https://opencode.ai/inference/go/v1/models',
      );
      expect(
        resolveAiModelsUri('https://opencode.ai/inference').toString(),
        'https://opencode.ai/inference/v1/models',
      );
      expect(
        resolveAiModelsUri('https://opencode.ai/inference/go/v1').toString(),
        'https://opencode.ai/inference/go/v1/models',
      );
      expect(
        resolveAiModelsUri('https://api.x.ai/v1').toString(),
        'https://api.x.ai/v1/models',
      );
      expect(
        resolveAiModelsUri('https://api.openai.com/v1').toString(),
        'https://api.openai.com/v1/models',
      );
      expect(
        resolveAiModelsUri(
          'https://api.deepseek.com/v1/chat/completions',
        ).toString(),
        'https://api.deepseek.com/v1/models',
      );
    });

    test('内置 OpenCode Go、OpenCode Zen 与 xAI 预设', () {
      final zenPreset = AiProviderPresets.byId('opencode');
      expect(zenPreset.label, 'OpenCode Zen');
      expect(zenPreset.baseUrl, 'https://opencode.ai/inference');
      expect(zenPreset.defaultModel, isNotEmpty);
      expect(zenPreset.protocol, AiApiProtocol.chatCompletions);
      expect(zenPreset.models, contains('deepseek-v4.1-flash'));

      final goPreset = AiProviderPresets.byId('opencode_go');
      expect(goPreset.baseUrl, 'https://opencode.ai/inference/go');
      expect(goPreset.defaultModel, 'kimi-k3');
      expect(goPreset.protocol, AiApiProtocol.chatCompletions);

      final xaiPreset = AiProviderPresets.byId('xai');
      expect(xaiPreset.label, 'xAI (Grok)');
      expect(xaiPreset.baseUrl, 'https://api.x.ai/v1');
      expect(xaiPreset.defaultModel, 'grok-4.7');
      expect(xaiPreset.protocol, AiApiProtocol.chatCompletions);
      expect(xaiPreset.models, contains('grok-4.7'));
    });
  });

  group('阅读助手提示词', () {
    const context = ReaderAiContext(
      excerpt: '锱铢必较',
      bookTitle: '一地鸡毛',
      author: '刘震云',
      chapterTitle: '第一章',
      pageContext: '他这人一向锱铢必较，连一分钱也要算清楚。',
    );

    test('上下文包含书名、章节、划选原文与所在页', () {
      final messages = AiReaderPrompts.buildMessages(
        context: context,
        initialExplain: true,
      );
      expect(messages.first.role, AiChatRole.system);
      final joined = messages.map((m) => m.content).join('\n');
      expect(joined, contains('一地鸡毛'));
      expect(joined, contains('刘震云'));
      expect(joined, contains('第一章'));
      expect(joined, contains('<selected_text>'));
      expect(joined, contains('锱铢必较'));
      expect(joined, contains('<page_context>'));
      expect(joined, contains('连一分钱也要算清楚'));

      final last = messages.last;
      expect(last.role, AiChatRole.user);
      expect(last.content, contains('请解释'));
      expect(last.content, contains('锱铢必较'));
    });

    test('对话历史追加在上下文之后且不丢失划选内容', () {
      final messages = AiReaderPrompts.buildMessages(
        context: context,
        history: const <AiChatMessage>[
          AiChatMessage.user('这里为什么用这个词？'),
          AiChatMessage.assistant('因为它体现了人物的性格。'),
        ],
      );
      expect(messages.length, 4);
      expect(messages[0].role, AiChatRole.system);
      expect(messages[1].role, AiChatRole.system);
      expect(messages[2].content, '这里为什么用这个词？');
      expect(messages[3].content, '因为它体现了人物的性格。');
      expect(messages[1].content, contains('锱铢必较'));
    });
  });

  group('AI 供应商存储与控制器', () {
    const profile = AiProviderProfile(
      id: 'ai_demo',
      name: 'DeepSeek',
      baseUrl: 'https://api.deepseek.com/v1',
      apiKey: 'sk-demo',
      model: 'deepseek-chat',
      presetId: 'deepseek',
    );

    test('保存、设为默认、重载与删除', () async {
      final store = MemoryAiProviderStore();
      final controller = AiProvidersController(store);
      await controller.ensureLoaded();
      expect(controller.state.profiles, isEmpty);
      expect(controller.state.activeProfile, isNull);

      expect(await controller.save(profile), isNull);
      expect(controller.state.profiles, hasLength(1));
      expect(controller.state.activeProfile?.name, 'DeepSeek');

      const second = AiProviderProfile(
        id: 'ai_second',
        name: 'Kimi',
        baseUrl: 'https://api.moonshot.cn/v1',
        apiKey: 'sk-kimi',
        model: 'kimi-latest',
        presetId: 'moonshot',
      );
      expect(await controller.save(second), isNull);
      expect(controller.state.profiles, hasLength(2));
      expect(controller.state.activeProfile?.id, 'ai_demo');

      expect(await controller.setActive('ai_second'), isNull);
      expect(controller.state.activeProfile?.id, 'ai_second');

      final reloaded = AiProvidersController(store);
      await reloaded.ensureLoaded();
      expect(reloaded.state.profiles, hasLength(2));
      expect(reloaded.state.activeProfile?.id, 'ai_second');
      expect(store.value.activeId, 'ai_second');

      expect(await reloaded.remove('ai_second'), isNull);
      expect(reloaded.state.profiles, hasLength(1));
      expect(reloaded.state.activeProfile?.id, 'ai_demo');
    });

    test('protocol 字段可序列化并在旧配置中回退为 Chat Completions', () {
      const profileWithResponses = AiProviderProfile(
        id: 'ai_open_code',
        name: 'OpenCode',
        baseUrl: 'https://opencode.ai/inference',
        apiKey: 'sk-open',
        model: 'gpt-6.1-sol',
        presetId: 'opencode',
        protocol: AiApiProtocol.responses,
      );
      final json = profileWithResponses.toJson();
      final restored = AiProviderProfile.fromJson(json);
      expect(restored.protocol, AiApiProtocol.responses);
      expect(restored.presetId, 'opencode');

      final legacy = AiProviderProfile.fromJson(<String, dynamic>{
        'id': 'legacy',
        'name': 'Legacy',
        'base_url': 'https://api.example.com/v1',
        'model': 'm',
        'preset_id': 'custom',
      });
      expect(legacy.protocol, AiApiProtocol.chatCompletions);
    });

    test('保存时规范化 Base URL 并校验必填字段', () async {
      final store = MemoryAiProviderStore();
      final controller = AiProvidersController(store);
      await controller.ensureLoaded();

      const draft = AiProviderProfile(
        id: 'ai_draft',
        name: '',
        baseUrl: 'api.example.com/v1/',
        apiKey: '  key  ',
        model: 'model-a',
        presetId: 'custom',
      );
      expect(await controller.save(draft), isNull);
      final saved = controller.state.activeProfile!;
      expect(saved.baseUrl, 'https://api.example.com/v1');
      expect(saved.apiKey, 'key');
      expect(saved.name, '');

      expect(
        await controller.save(
          const AiProviderProfile(
            id: 'ai_bad',
            name: 'Bad',
            baseUrl: 'https://example.com/v1',
            model: '',
          ),
        ),
        isNotNull,
      );
    });
  });

  group('OpenAI 兼容请求', () {
    test('请求头、端点、消息体与回复解析正确', () async {
      late RequestOptions captured;
      final adapter = _RecordingAdapter((options) async {
        captured = options;
        return _jsonResponse(<String, dynamic>{
          'choices': <dynamic>[
            <String, dynamic>{
              'message': <String, dynamic>{
                'role': 'assistant',
                'content': '这是 AI 的回答。',
              },
            },
          ],
        });
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final service = HttpAiChatService(dio: dio);

      final reply = await service.chat(
        provider: const AiProviderProfile(
          id: 'p',
          name: 'Demo',
          baseUrl: 'https://api.example.com/v1/',
          apiKey: 'sk-test',
          model: 'demo-model',
        ),
        messages: const <AiChatMessage>[
          AiChatMessage.system('你是助手'),
          AiChatMessage.user('你好'),
        ],
        maxTokens: 321,
        temperature: 0.2,
      );

      expect(reply, '这是 AI 的回答。');
      expect(
        captured.uri.toString(),
        'https://api.example.com/v1/chat/completions',
      );
      expect(captured.headers['Authorization'], 'Bearer sk-test');
      final body = captured.data as Map<String, dynamic>;
      expect(body['model'], 'demo-model');
      expect(body['stream'], isFalse);
      expect(body['max_tokens'], 321);
      expect(body['temperature'], 0.2);
      final messages = body['messages'] as List<dynamic>;
      expect((messages.first as Map<String, dynamic>)['role'], 'system');
      expect((messages.last as Map<String, dynamic>)['content'], '你好');
    });

    test('无 API Key 时不发送 Authorization（本地 Ollama 场景）', () async {
      late RequestOptions captured;
      final adapter = _RecordingAdapter((options) async {
        captured = options;
        return _jsonResponse(<String, dynamic>{
          'choices': <dynamic>[
            <String, dynamic>{
              'message': <String, dynamic>{'content': 'ok'},
            },
          ],
        });
      });
      final service = HttpAiChatService(
        dio: Dio()..httpClientAdapter = adapter,
      );
      await service.chat(
        provider: const AiProviderProfile(
          id: 'local',
          name: 'Ollama',
          baseUrl: 'http://127.0.0.1:11434/v1',
          model: 'qwen2.5:7b',
        ),
        messages: const <AiChatMessage>[AiChatMessage.user('hi')],
      );
      expect(captured.headers.containsKey('Authorization'), isFalse);
      expect(
        captured.uri.toString(),
        'http://127.0.0.1:11434/v1/chat/completions',
      );
    });

    test('reasoning_content 可作为回复兜底', () async {
      final adapter = _RecordingAdapter(
        (options) async => _jsonResponse(<String, dynamic>{
          'choices': <dynamic>[
            <String, dynamic>{
              'message': <String, dynamic>{
                'content': '',
                'reasoning_content': '先想一想。',
              },
            },
          ],
        }),
      );
      final service = HttpAiChatService(
        dio: Dio()..httpClientAdapter = adapter,
      );
      final reply = await service.chat(
        provider: const AiProviderProfile(
          id: 'p',
          name: 'Demo',
          baseUrl: 'https://api.example.com/v1',
          model: 'reasoner',
        ),
        messages: const <AiChatMessage>[AiChatMessage.user('hi')],
      );
      expect(reply, '先想一想。');
    });

    test('OpenCode Responses 协议请求与回复解析', () async {
      late RequestOptions captured;
      final adapter = _RecordingAdapter((options) async {
        captured = options;
        return _jsonResponse(<String, dynamic>{
          'output': <dynamic>[
            <String, dynamic>{
              'type': 'message',
              'role': 'assistant',
              'content': <dynamic>[
                <String, dynamic>{
                  'type': 'output_text',
                  'text': '来自 OpenCode 的回答。',
                },
              ],
            },
          ],
        });
      });
      final service = HttpAiChatService(
        dio: Dio()..httpClientAdapter = adapter,
      );

      final reply = await service.chat(
        provider: const AiProviderProfile(
          id: 'oc',
          name: 'OpenCode Zen',
          baseUrl: 'https://opencode.ai/inference',
          apiKey: 'sk-open',
          model: 'gpt-6.1-sol',
          presetId: 'opencode',
          protocol: AiApiProtocol.responses,
        ),
        messages: const <AiChatMessage>[
          AiChatMessage.system('你是阅读助手。'),
          AiChatMessage.user('解释这个词。'),
        ],
        maxTokens: 200,
      );

      expect(reply, '来自 OpenCode 的回答。');
      expect(
        captured.uri.toString(),
        'https://opencode.ai/inference/openai/v1/responses',
      );
      expect(captured.headers['Authorization'], 'Bearer sk-open');
      final body = captured.data as Map<String, dynamic>;
      expect(body['model'], 'gpt-6.1-sol');
      expect(body['instructions'], contains('你是阅读助手。'));
      expect(body['max_output_tokens'], 200);
      expect(body.containsKey('temperature'), isFalse);
      final input = body['input'] as List<dynamic>;
      expect((input.single as Map<String, dynamic>)['role'], 'user');
      expect((input.single as Map<String, dynamic>)['content'], '解释这个词。');
    });

    test('OpenCode Anthropic Messages 协议请求与回复解析', () async {
      late RequestOptions captured;
      final adapter = _RecordingAdapter((options) async {
        captured = options;
        return _jsonResponse(<String, dynamic>{
          'type': 'message',
          'role': 'assistant',
          'content': <dynamic>[
            <String, dynamic>{'type': 'text', 'text': '来自 Claude 的回答。'},
          ],
        });
      });
      final service = HttpAiChatService(
        dio: Dio()..httpClientAdapter = adapter,
      );

      final reply = await service.chat(
        provider: const AiProviderProfile(
          id: 'oc-claude',
          name: 'OpenCode Zen',
          baseUrl: 'https://opencode.ai/inference',
          apiKey: 'sk-claude',
          model: 'claude-sonnet-4-6',
          presetId: 'opencode',
          protocol: AiApiProtocol.anthropicMessages,
        ),
        messages: const <AiChatMessage>[
          AiChatMessage.system('你是阅读助手。'),
          AiChatMessage.user('解释这个词。'),
        ],
        maxTokens: 300,
      );

      expect(reply, '来自 Claude 的回答。');
      expect(
        captured.uri.toString(),
        'https://opencode.ai/inference/anthropic/v1/messages',
      );
      expect(captured.headers['x-api-key'], 'sk-claude');
      expect(captured.headers['anthropic-version'], '2023-06-01');
      final body = captured.data as Map<String, dynamic>;
      expect(body['model'], 'claude-sonnet-4-6');
      expect(body['system'], contains('你是阅读助手。'));
      expect(body['max_tokens'], 300);
      expect(body.containsKey('temperature'), isFalse);
      final messages = body['messages'] as List<dynamic>;
      expect((messages.single as Map<String, dynamic>)['role'], 'user');
      expect((messages.single as Map<String, dynamic>)['content'], '解释这个词。');
    });

    test('从 API 读取模型列表并按 id 解析排序', () async {
      final adapter = _RecordingAdapter((options) async {
        return _jsonResponse(<String, dynamic>{
          'data': <dynamic>[
            <String, dynamic>{'id': 'z-model'},
            <String, dynamic>{'id': 'a-model'},
            <String, dynamic>{'name': 'ignored'},
            <String, dynamic>{'id': 'a-model'},
          ],
        });
      });
      final service = HttpAiChatService(
        dio: Dio()..httpClientAdapter = adapter,
      );
      final models = await service.listModels(
        const AiProviderProfile(
          id: 'oc-go',
          name: 'OpenCode Go',
          baseUrl: 'https://opencode.ai/inference/go',
          apiKey: 'sk-go',
          model: 'kimi-k3',
          presetId: 'opencode_go',
        ),
      );
      expect(models, <String>['a-model', 'z-model']);
      final request = adapter.requests.single;
      expect(request.method, 'GET');
      expect(
        request.uri.toString(),
        'https://opencode.ai/inference/go/v1/models',
      );
      expect(request.headers['Authorization'], 'Bearer sk-go');
      expect(request.headers['x-opencode-session'], isNotNull);
    });

    test('OpenCode Go 使用正确端点并附带 session 与自定义 UA', () async {
      final adapter = _RecordingAdapter((options) async {
        return _jsonResponse(<String, dynamic>{
          'choices': <dynamic>[
            <String, dynamic>{
              'message': <String, dynamic>{'content': 'Go 回答'},
            },
          ],
        });
      });
      final service = HttpAiChatService(
        dio: Dio()..httpClientAdapter = adapter,
      );
      const provider = AiProviderProfile(
        id: 'oc-go',
        name: 'OpenCode Go',
        baseUrl: 'https://opencode.ai/inference/go',
        apiKey: 'sk-go',
        model: 'kimi-k3',
        presetId: 'opencode_go',
      );

      final first = await service.chat(
        provider: provider,
        messages: const <AiChatMessage>[AiChatMessage.user('你好')],
      );
      final second = await service.chat(
        provider: provider,
        messages: const <AiChatMessage>[AiChatMessage.user('再见')],
      );

      expect(first, 'Go 回答');
      expect(second, 'Go 回答');
      final request = adapter.requests.first;
      expect(
        request.uri.toString(),
        'https://opencode.ai/inference/go/openai/v1/chat/completions',
      );
      expect(request.headers['Authorization'], 'Bearer sk-go');
      expect(request.headers['User-Agent'], contains('Echo'));
      final session = request.headers['x-opencode-session'] as String?;
      expect(session, isNotNull);
      expect(session, isNotEmpty);
      expect(adapter.requests[1].headers['x-opencode-session'], session);
    });

    test('OpenCode Go 未订阅时展示上游 403 说明', () async {
      final adapter = _RecordingAdapter(
        (options) async => _jsonResponse(<String, dynamic>{
          'type': 'error',
          'error': <String, dynamic>{
            'type': 'EntitlementError',
            'message': 'OpenCode Go subscription required.',
          },
        }, status: 403),
      );
      final service = HttpAiChatService(
        dio: Dio()..httpClientAdapter = adapter,
      );
      await expectLater(
        service.chat(
          provider: const AiProviderProfile(
            id: 'oc-go',
            name: 'OpenCode Go',
            baseUrl: 'https://opencode.ai/inference/go',
            apiKey: 'sk-go',
            model: 'kimi-k3',
            presetId: 'opencode_go',
          ),
          messages: const <AiChatMessage>[AiChatMessage.user('你好')],
        ),
        throwsA(
          isA<AiServiceException>().having(
            (e) => e.message,
            'message',
            contains('OpenCode Go subscription required'),
          ),
        ),
      );
    });

    test('401 与空回复返回可读错误', () async {
      final unauthorized = HttpAiChatService(
        dio: Dio()
          ..httpClientAdapter = _RecordingAdapter(
            (options) async => _jsonResponse(<String, dynamic>{
              'error': <String, dynamic>{'message': 'invalid api key'},
            }, status: 401),
          ),
      );
      await expectLater(
        unauthorized.chat(
          provider: const AiProviderProfile(
            id: 'p',
            name: 'Demo',
            baseUrl: 'https://api.example.com/v1',
            model: 'm',
          ),
          messages: const <AiChatMessage>[AiChatMessage.user('hi')],
        ),
        throwsA(
          isA<AiServiceException>().having(
            (e) => e.message,
            'message',
            contains('401'),
          ),
        ),
      );

      final empty = HttpAiChatService(
        dio: Dio()
          ..httpClientAdapter = _RecordingAdapter(
            (options) async =>
                _jsonResponse(<String, dynamic>{'choices': <dynamic>[]}),
          ),
      );
      await expectLater(
        empty.chat(
          provider: const AiProviderProfile(
            id: 'p',
            name: 'Demo',
            baseUrl: 'https://api.example.com/v1',
            model: 'm',
          ),
          messages: const <AiChatMessage>[AiChatMessage.user('hi')],
        ),
        throwsA(isA<AiServiceException>()),
      );
    });
  });
}
