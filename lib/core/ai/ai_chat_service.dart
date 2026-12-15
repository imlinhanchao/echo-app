import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ai_models.dart';

/// AI 请求失败时抛出的用户可读异常。
class AiServiceException implements Exception {
  const AiServiceException(this.message, {this.statusCode, this.cause});

  final String message;
  final int? statusCode;
  final Object? cause;

  @override
  String toString() => message;
}

/// 把用户填写的 Base URL 解析为具体端点。
///
/// 支持三种写法：
/// - 已带完整端点：`https://host/v1/chat/completions` / `https://host/v1/responses`
/// - 版本根地址：`https://host/v1`、`https://host/api/paas/v4`
/// - 服务根地址：`https://host` → 自动补 `/v1/...`
Uri resolveAiEndpointUri(String baseUrl, AiApiProtocol protocol) {
  var value = normalizeAiBaseUrl(baseUrl);
  if (value.isEmpty) {
    throw const AiServiceException('请先填写 AI 服务地址');
  }
  final lower = value.toLowerCase();
  final endpoint = switch (protocol) {
    AiApiProtocol.responses => 'responses',
    AiApiProtocol.anthropicMessages => 'messages',
    AiApiProtocol.chatCompletions => 'chat/completions',
  };
  // 已填写完整端点时直接使用；若协议切换则替换最后一段，避免拼出 /chat/completions/v1/responses。
  const knownEndpoints = <String>[
    '/chat/completions',
    '/responses',
    '/messages',
  ];
  for (final known in knownEndpoints) {
    if (lower.endsWith(known)) {
      if (known == '/$endpoint') return Uri.parse(value);
      return Uri.parse(
        '${value.substring(0, value.length - known.length)}/$endpoint',
      );
    }
  }
  final openCodeUri = _resolveOpenCodeGatewayUri(value, protocol);
  if (openCodeUri != null) return openCodeUri;
  if (RegExp(r'/v\d+$').hasMatch(lower)) {
    return Uri.parse('$value/$endpoint');
  }
  return Uri.parse('$value/v1/$endpoint');
}

/// OpenCode 的网关根地址需要按 API 家族拼出 `/openai/v1/...` 或 `/anthropic/v1/...`。
Uri? _resolveOpenCodeGatewayUri(String value, AiApiProtocol protocol) {
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host != 'opencode.ai') return null;
  // 用户已填到 /v1 的旧式地址交给通用逻辑，避免把 /zen/go/v1 拼成 /zen/go/openai/v1。
  if (RegExp(r'/v\d+$').hasMatch(uri.path) || uri.path.contains('/v1/')) {
    return null;
  }
  for (final root in const <String>['/inference/go', '/inference']) {
    if (uri.path == root || uri.path.startsWith('$root/')) {
      final family = switch (protocol) {
        AiApiProtocol.chatCompletions => 'openai/v1/chat/completions',
        AiApiProtocol.responses => 'openai/v1/responses',
        AiApiProtocol.anthropicMessages => 'anthropic/v1/messages',
      };
      return Uri.parse('https://${uri.host}$root/$family');
    }
  }
  return null;
}

/// 是否为 OpenCode Go（含旧版 /zen/go）网关地址。
bool isOpenCodeGoBaseUrl(String raw) {
  final uri = Uri.tryParse(normalizeAiBaseUrl(raw));
  if (uri == null || uri.host != 'opencode.ai') return false;
  return uri.path.startsWith('/inference/go') || uri.path.startsWith('/zen/go');
}

/// 解析供应商的模型列表地址（OpenAI 兼容 `/models`）。
Uri resolveAiModelsUri(String baseUrl) {
  final value = normalizeAiBaseUrl(baseUrl);
  if (value.isEmpty) {
    throw const AiServiceException('请先填写 AI 服务地址');
  }
  final uri = Uri.tryParse(value);
  if (uri != null && uri.host == 'opencode.ai') {
    final path = uri.path;
    if (path == '/inference/go' || path.startsWith('/inference/go/')) {
      return Uri.parse('https://opencode.ai/inference/go/v1/models');
    }
    if (path == '/inference' || path.startsWith('/inference/')) {
      return Uri.parse('https://opencode.ai/inference/v1/models');
    }
    if (path.startsWith('/zen/go')) {
      return Uri.parse('https://opencode.ai/zen/go/v1/models');
    }
    if (path.startsWith('/zen')) {
      return Uri.parse('https://opencode.ai/zen/v1/models');
    }
  }
  var base = value;
  for (final suffix in const <String>[
    '/chat/completions',
    '/responses',
    '/messages',
  ]) {
    if (base.toLowerCase().endsWith(suffix)) {
      base = base.substring(0, base.length - suffix.length);
      break;
    }
  }
  if (RegExp(r'/v\d+$').hasMatch(base)) return Uri.parse('$base/models');
  return Uri.parse('$base/v1/models');
}

/// 兼容旧调用：解析 Chat Completions 端点。
Uri resolveAiChatCompletionsUri(String baseUrl) =>
    resolveAiEndpointUri(baseUrl, AiApiProtocol.chatCompletions);

/// AI 对话服务抽象。UI 与测试通过 [aiChatServiceProvider] 注入。
abstract class AiChatService {
  Future<String> chat({
    required AiProviderProfile provider,
    required List<AiChatMessage> messages,
    int maxTokens = 2000,
    double temperature = 0.7,
    CancelToken? cancelToken,
  });

  Future<List<String>> listModels(AiProviderProfile provider) async {
    throw const AiServiceException('当前供应商不支持从 API 读取模型列表');
  }

  Future<String> testConnection(AiProviderProfile provider);
}

class HttpAiChatService implements AiChatService {
  HttpAiChatService({
    Dio? dio,
    Duration connectTimeout = const Duration(seconds: 20),
    Duration receiveTimeout = const Duration(seconds: 120),
  }) : _dio = dio ?? Dio(),
       _connectTimeout = connectTimeout,
       _receiveTimeout = receiveTimeout;

  final Dio _dio;
  final Duration _connectTimeout;
  final Duration _receiveTimeout;
  final Map<String, String> _openCodeSessionIds = <String, String>{};

  @override
  Future<String> chat({
    required AiProviderProfile provider,
    required List<AiChatMessage> messages,
    int maxTokens = 2000,
    double temperature = 0.7,
    CancelToken? cancelToken,
  }) async {
    final model = provider.model.trim();
    if (model.isEmpty) {
      throw const AiServiceException('请先填写模型名称');
    }
    if (messages.isEmpty) {
      throw const AiServiceException('消息为空，无法发送');
    }
    final protocol = provider.protocol;
    final uri = resolveAiEndpointUri(provider.baseUrl, protocol);
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      ..._authHeaders(provider),
    };
    final body = switch (protocol) {
      AiApiProtocol.responses => _buildResponsesBody(
        model: model,
        messages: messages,
        maxTokens: maxTokens,
      ),
      AiApiProtocol.anthropicMessages => _buildAnthropicBody(
        model: model,
        messages: messages,
        maxTokens: maxTokens,
      ),
      AiApiProtocol.chatCompletions => _buildChatBody(
        model: model,
        messages: messages,
        maxTokens: maxTokens,
        temperature: temperature,
      ),
    };

    try {
      final response = await _dio.postUri<dynamic>(
        uri,
        data: body,
        options: Options(
          headers: headers,
          responseType: ResponseType.json,
          sendTimeout: _connectTimeout,
          receiveTimeout: _receiveTimeout,
        ),
        cancelToken: cancelToken,
      );
      return switch (protocol) {
        AiApiProtocol.responses => _extractResponsesContent(response.data),
        AiApiProtocol.anthropicMessages => _extractAnthropicContent(
          response.data,
        ),
        AiApiProtocol.chatCompletions => _extractChatContent(response.data),
      };
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      throw AiServiceException(
        _describeDioError(e),
        statusCode: e.response?.statusCode,
        cause: e,
      );
    } on AiServiceException {
      rethrow;
    } catch (e) {
      throw AiServiceException('AI 请求失败：$e', cause: e);
    }
  }

  Map<String, String> _authHeaders(AiProviderProfile provider) {
    final headers = <String, String>{};
    final key = provider.apiKey.trim();
    if (key.isNotEmpty) {
      headers['Authorization'] = 'Bearer $key';
      if (provider.protocol == AiApiProtocol.anthropicMessages) {
        headers['x-api-key'] = key;
      }
    }
    if (provider.protocol == AiApiProtocol.anthropicMessages) {
      headers['anthropic-version'] = '2023-06-01';
    }
    if (isOpenCodeGoBaseUrl(provider.baseUrl)) {
      headers['User-Agent'] = 'Echo-Reader/1.0';
      headers['x-opencode-session'] = _openCodeSessionId(provider);
    }
    return headers;
  }

  @override
  Future<List<String>> listModels(AiProviderProfile provider) async {
    final uri = resolveAiModelsUri(provider.baseUrl);
    final headers = <String, String>{
      'Accept': 'application/json',
      ..._authHeaders(provider),
    };
    try {
      final response = await _dio.getUri<dynamic>(
        uri,
        options: Options(
          headers: headers,
          responseType: ResponseType.json,
          sendTimeout: _connectTimeout,
          receiveTimeout: _receiveTimeout,
        ),
      );
      return _parseModelIds(response.data);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      throw AiServiceException(
        _describeDioError(e),
        statusCode: e.response?.statusCode,
        cause: e,
      );
    } on AiServiceException {
      rethrow;
    } catch (e) {
      throw AiServiceException('读取模型列表失败：$e', cause: e);
    }
  }

  List<String> _parseModelIds(dynamic raw) {
    final decoded = _decodeIfString(raw);
    dynamic list;
    if (decoded is Map) {
      list = decoded['data'] ?? decoded['models'];
    } else {
      list = decoded;
    }
    final ids = <String>{};
    void collect(dynamic items) {
      if (items is! List) return;
      for (final item in items) {
        if (item is String) {
          final id = item.trim();
          if (id.isNotEmpty) ids.add(id);
        } else if (item is Map) {
          final id = item['id'] ?? item['model'];
          if (id is String && id.trim().isNotEmpty) ids.add(id.trim());
        }
      }
    }

    collect(list);
    final sorted = ids.toList()..sort();
    return sorted;
  }

  String _openCodeSessionId(AiProviderProfile provider) {
    final key = '${provider.id}|${provider.model}|${provider.baseUrl}';
    return _openCodeSessionIds.putIfAbsent(key, () {
      final random = math.Random().nextInt(1 << 30).toRadixString(36);
      final now = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
      return 'echo_${now}_$random';
    });
  }

  @override
  Future<String> testConnection(AiProviderProfile provider) async {
    final reply = await chat(
      provider: provider,
      messages: const <AiChatMessage>[AiChatMessage.user('请只回复：连接成功')],
      maxTokens: 256,
      temperature: 0,
    );
    final trimmed = reply.trim();
    if (trimmed.isEmpty) {
      throw const AiServiceException('服务有响应但内容为空，请检查模型名称');
    }
    return trimmed;
  }

  Map<String, dynamic> _buildChatBody({
    required String model,
    required List<AiChatMessage> messages,
    required int maxTokens,
    required double temperature,
  }) {
    final body = <String, dynamic>{
      'model': model,
      'messages': messages.map((m) => m.toJson()).toList(growable: false),
      'temperature': temperature,
      'stream': false,
    };
    if (maxTokens > 0) body['max_tokens'] = maxTokens;
    return body;
  }

  Map<String, dynamic> _buildResponsesBody({
    required String model,
    required List<AiChatMessage> messages,
    required int maxTokens,
  }) {
    final instructions = StringBuffer();
    final input = <Map<String, dynamic>>[];
    for (final message in messages) {
      if (message.role == AiChatRole.system) {
        if (instructions.isNotEmpty) instructions.write('\n\n');
        instructions.write(message.content);
        continue;
      }
      input.add(<String, dynamic>{
        'role': message.role == AiChatRole.assistant ? 'assistant' : 'user',
        'content': message.content,
      });
    }
    final body = <String, dynamic>{
      'model': model,
      'input': input,
      'stream': false,
    };
    if (instructions.isNotEmpty) {
      body['instructions'] = instructions.toString();
    }
    if (maxTokens > 0) body['max_output_tokens'] = maxTokens;
    // Responses 系列中的推理模型可能拒绝 temperature，这里不发送。
    return body;
  }

  Map<String, dynamic> _buildAnthropicBody({
    required String model,
    required List<AiChatMessage> messages,
    required int maxTokens,
  }) {
    final system = StringBuffer();
    final bodyMessages = <Map<String, dynamic>>[];
    for (final message in messages) {
      if (message.role == AiChatRole.system) {
        if (system.isNotEmpty) system.write('\n\n');
        system.write(message.content);
        continue;
      }
      bodyMessages.add(<String, dynamic>{
        'role': message.role == AiChatRole.assistant ? 'assistant' : 'user',
        'content': message.content,
      });
    }
    final body = <String, dynamic>{
      'model': model,
      'messages': bodyMessages,
      'max_tokens': maxTokens > 0 ? maxTokens : 2000,
      'stream': false,
    };
    if (system.isNotEmpty) body['system'] = system.toString();
    return body;
  }

  String _extractAnthropicContent(dynamic raw) {
    final data = _decodeIfString(raw);
    if (data is! Map) {
      if (data is String && data.trim().isNotEmpty) return data.trim();
      throw const AiServiceException(
        'AI 返回格式无法解析，请确认服务支持 Anthropic Messages 协议',
      );
    }
    final map = data.cast<dynamic, dynamic>();
    final content = map['content'];
    final parts = <String>[];
    if (content is List) {
      for (final part in content) {
        if (part is Map) {
          final type = part['type'];
          if (type == null || type == 'text') {
            final text = _contentToText(part['text']);
            if (text.isNotEmpty) parts.add(text);
          }
        } else {
          final text = _contentToText(part);
          if (text.isNotEmpty) parts.add(text);
        }
      }
    } else {
      final text = _contentToText(content);
      if (text.isNotEmpty) parts.add(text);
    }
    if (parts.isNotEmpty) return parts.join('\n').trim();

    final upstream = _upstreamErrorMessage(map);
    if (upstream != null) throw AiServiceException(upstream);
    throw const AiServiceException('AI 返回了空回复，请稍后重试或更换模型');
  }

  String _extractResponsesContent(dynamic raw) {
    final data = _decodeIfString(raw);
    if (data is! Map) {
      if (data is String && data.trim().isNotEmpty) return data.trim();
      throw const AiServiceException('AI 返回格式无法解析，请确认服务支持 Responses 协议');
    }
    final map = data.cast<dynamic, dynamic>();
    final outputText = _contentToText(map['output_text']);
    if (outputText.isNotEmpty) return outputText;

    final output = map['output'];
    if (output is List) {
      final parts = <String>[];
      for (final item in output) {
        if (item is! Map) continue;
        final content = item['content'];
        if (content is List) {
          for (final part in content) {
            if (part is Map) {
              final type = part['type'];
              if (type == 'output_text' || type == 'text') {
                final text = _contentToText(part['text']);
                if (text.isNotEmpty) parts.add(text);
              }
            } else {
              final text = _contentToText(part);
              if (text.isNotEmpty) parts.add(text);
            }
          }
        } else {
          final text = _contentToText(content);
          if (text.isNotEmpty) parts.add(text);
        }
      }
      if (parts.isNotEmpty) return parts.join('\n').trim();
    }

    final upstream = _upstreamErrorMessage(map);
    if (upstream != null) throw AiServiceException(upstream);
    throw const AiServiceException('AI 返回了空回复，请稍后重试或更换模型');
  }

  dynamic _decodeIfString(dynamic data) {
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) return null;
      try {
        return jsonDecode(trimmed);
      } catch (_) {
        return data;
      }
    }
    return data;
  }

  String _extractChatContent(dynamic raw) {
    final data = _decodeIfString(raw);
    if (data is! Map) {
      if (data is String && data.trim().isNotEmpty) return data.trim();
      throw const AiServiceException('AI 返回格式无法解析，请确认服务兼容 OpenAI 协议');
    }
    final map = data.cast<dynamic, dynamic>();
    final choices = map['choices'];
    if (choices is List && choices.isNotEmpty) {
      final first = choices.first;
      if (first is Map) {
        final message = first['message'];
        if (message is Map) {
          final content = _contentToText(message['content']);
          if (content.isNotEmpty) return content;
          final reasoning = _contentToText(message['reasoning_content']);
          if (reasoning.isNotEmpty) return reasoning;
        }
        final delta = first['delta'];
        if (delta is Map) {
          final content = _contentToText(delta['content']);
          if (content.isNotEmpty) return content;
        }
        final text = _contentToText(first['text']);
        if (text.isNotEmpty) return text;
      }
    }
    final upstream = _upstreamErrorMessage(map);
    if (upstream != null) {
      throw AiServiceException(upstream);
    }
    throw const AiServiceException('AI 返回了空回复，请稍后重试或更换模型');
  }

  String _contentToText(dynamic content) {
    if (content is String) return content.trim();
    if (content is List) {
      final parts = <String>[];
      for (final part in content) {
        if (part is String) {
          parts.add(part);
        } else if (part is Map) {
          final text = part['text'];
          if (text is String && text.trim().isNotEmpty) parts.add(text.trim());
        }
      }
      return parts.join('\n').trim();
    }
    return '';
  }

  String? _upstreamErrorMessage(Map<dynamic, dynamic> map) {
    final error = map['error'];
    if (error is Map) {
      final message = error['message'];
      if (message is String && message.trim().isNotEmpty) {
        return 'AI 服务返回错误：${message.trim()}';
      }
    } else if (error is String && error.trim().isNotEmpty) {
      return 'AI 服务返回错误：${error.trim()}';
    }
    final message = map['message'];
    if (message is String && message.trim().isNotEmpty) {
      return 'AI 服务返回错误：${message.trim()}';
    }
    return null;
  }

  String _describeDioError(DioException e) {
    final status = e.response?.statusCode;
    final upstream = _upstreamMessageFromData(e.response?.data);
    switch (status) {
      case 400:
        return upstream ?? '请求参数有误（400），请检查模型名称与接口地址';
      case 401:
        return upstream == null
            ? 'API Key 无效或已过期（401），请重新填写'
            : 'API Key 无效或已过期（401）：$upstream';
      case 403:
        return upstream == null
            ? '没有访问该模型的权限（403）'
            : '没有访问该模型的权限（403）：$upstream';
      case 404:
        return '接口地址或模型不存在（404），请检查 Base URL 与模型名';
      case 408:
        return 'AI 服务响应超时（408），请稍后重试';
      case 429:
        return upstream ?? '请求过于频繁或额度不足（429），请稍后重试';
    }
    if (status != null && status >= 500) {
      return upstream ?? 'AI 服务暂时不可用（$status），请稍后重试';
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.transformTimeout:
        return '连接 AI 服务超时，请检查网络或 Base URL';
      case DioExceptionType.receiveTimeout:
        return '等待 AI 回复超时，请稍后重试';
      case DioExceptionType.connectionError:
        return '无法连接 AI 服务，请检查 Base URL 与网络';
      case DioExceptionType.cancel:
        return '请求已取消';
      case DioExceptionType.badCertificate:
        return '服务证书校验失败，请检查 Base URL';
      case DioExceptionType.badResponse:
        return upstream ?? 'AI 服务返回异常响应${status == null ? '' : '（$status）'}';
      case DioExceptionType.unknown:
        break;
    }
    final message = e.message;
    if (message != null && message.trim().isNotEmpty) {
      return 'AI 请求失败：${message.trim()}';
    }
    return 'AI 请求失败，请检查网络与供应商配置';
  }

  String? _upstreamMessageFromData(dynamic raw) {
    final data = _decodeIfString(raw);
    if (data is! Map) return null;
    return _upstreamErrorMessage(data.cast<dynamic, dynamic>());
  }
}

final Provider<AiChatService> aiChatServiceProvider = Provider<AiChatService>(
  (ref) => HttpAiChatService(),
);
