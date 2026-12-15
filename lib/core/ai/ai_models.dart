import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// AI 对话协议：OpenAI 兼容、OpenAI Responses 与 Anthropic Messages。
enum AiApiProtocol {
  chatCompletions,
  responses,
  anthropicMessages;

  String get label => switch (this) {
    AiApiProtocol.chatCompletions => 'Chat Completions',
    AiApiProtocol.responses => 'Responses',
    AiApiProtocol.anthropicMessages => 'Anthropic Messages',
  };

  String get description => switch (this) {
    AiApiProtocol.chatCompletions => '标准 OpenAI 兼容 /chat/completions，适用于大多数供应商',
    AiApiProtocol.responses => 'OpenAI /responses 协议，适用于部分 GPT / Grok 等模型',
    AiApiProtocol.anthropicMessages => 'Anthropic /messages 协议，适用于 Claude 等模型',
  };

  static AiApiProtocol fromId(String? raw) {
    return switch (raw) {
      'responses' => AiApiProtocol.responses,
      'anthropicMessages' ||
      'anthropic' ||
      'messages' => AiApiProtocol.anthropicMessages,
      _ => AiApiProtocol.chatCompletions,
    };
  }

  String get id => name;
}

/// AI 供应商预设：所有预设都走 OpenAI 兼容的 Chat Completions 或 Responses 协议。
@immutable
class AiProviderPreset {
  const AiProviderPreset({
    required this.id,
    required this.label,
    required this.description,
    required this.baseUrl,
    required this.defaultModel,
    required this.models,
    this.protocol = AiApiProtocol.chatCompletions,
    this.requiresApiKey = true,
  });

  final String id;
  final String label;
  final String description;
  final String baseUrl;
  final String defaultModel;
  final List<String> models;
  final AiApiProtocol protocol;
  final bool requiresApiKey;
}

/// 常见国内/海外 OpenAI 兼容服务预设。
abstract final class AiProviderPresets {
  static const custom = AiProviderPreset(
    id: 'custom',
    label: '自定义（OpenAI 兼容）',
    description: '填写任意兼容 /chat/completions 或 /responses 的服务地址',
    baseUrl: '',
    defaultModel: '',
    models: <String>[],
    requiresApiKey: false,
  );

  static const deepseek = AiProviderPreset(
    id: 'deepseek',
    label: 'DeepSeek',
    description: '官方 API，支持 deepseek-chat 与 deepseek-reasoner',
    baseUrl: 'https://api.deepseek.com/v1',
    defaultModel: 'deepseek-chat',
    models: <String>['deepseek-chat', 'deepseek-reasoner'],
  );

  static const moonshot = AiProviderPreset(
    id: 'moonshot',
    label: 'Kimi · 月之暗面',
    description: 'Moonshot 开放平台',
    baseUrl: 'https://api.moonshot.cn/v1',
    defaultModel: 'kimi-latest',
    models: <String>['kimi-latest', 'moonshot-v1-8k', 'moonshot-v1-32k'],
  );

  static const zhipu = AiProviderPreset(
    id: 'zhipu',
    label: '智谱 GLM',
    description: 'BigModel 开放平台',
    baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
    defaultModel: 'glm-4-flash',
    models: <String>['glm-4-flash', 'glm-4-plus', 'glm-4-air'],
  );

  static const dashscope = AiProviderPreset(
    id: 'dashscope',
    label: '通义千问 · 阿里云百炼',
    description: 'DashScope OpenAI 兼容模式',
    baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    defaultModel: 'qwen-plus',
    models: <String>['qwen-plus', 'qwen-turbo', 'qwen-max'],
  );

  static const siliconflow = AiProviderPreset(
    id: 'siliconflow',
    label: '硅基流动',
    description: 'SiliconFlow 模型聚合服务',
    baseUrl: 'https://api.siliconflow.cn/v1',
    defaultModel: 'Qwen/Qwen2.5-7B-Instruct',
    models: <String>[
      'Qwen/Qwen2.5-7B-Instruct',
      'Qwen/Qwen2.5-72B-Instruct',
      'deepseek-ai/DeepSeek-V3',
    ],
  );

  static const opencodeGo = AiProviderPreset(
    id: 'opencode_go',
    label: 'OpenCode Go',
    description:
        'OpenCode Go / Go Plus 订阅专用 API（与 Zen 按量付费分开，使用同一把 OpenCode API Key）',
    baseUrl: 'https://opencode.ai/inference/go',
    defaultModel: 'kimi-k3',
    models: <String>[
      'kimi-k3',
      'deepseek-v4.1-flash',
      'deepseek-v4-pro',
      'glm-5.3',
      'qwen3.8-max',
      'minimax-m3',
      'grok-4.7',
      'gpt-5.6-luna',
      'claude-haiku-5-5',
      'gemini-4-argon',
    ],
  );

  static const opencode = AiProviderPreset(
    id: 'opencode',
    label: 'OpenCode Zen',
    description:
        'OpenCode Zen / Console 按量付费 API（与 Go 订阅分开，使用同一把 OpenCode API Key）',
    baseUrl: 'https://opencode.ai/inference',
    defaultModel: 'deepseek-v4.1-flash',
    models: <String>[
      'deepseek-v4.1-flash',
      'kimi-k3',
      'glm-5.3',
      'qwen3.8-max',
      'gpt-6.1-sol',
      'claude-sonnet-5',
      'claude-opus-5',
      'grok-4.7',
      'minimax-m3',
      'gemini-4-argon',
    ],
  );

  static const xai = AiProviderPreset(
    id: 'xai',
    label: 'xAI (Grok)',
    description: 'xAI 官方 Grok API',
    baseUrl: 'https://api.x.ai/v1',
    defaultModel: 'grok-4.7',
    models: <String>[
      'grok-4.7',
      'grok-4.6',
      'grok-4.5',
      'grok-4.3',
      'grok-code-fast-1',
    ],
  );

  static const openai = AiProviderPreset(
    id: 'openai',
    label: 'OpenAI',
    description: '官方 API（需要可访问 api.openai.com）',
    baseUrl: 'https://api.openai.com/v1',
    defaultModel: 'gpt-4o-mini',
    models: <String>['gpt-4o-mini', 'gpt-4o', 'gpt-4.1-mini'],
  );

  static const ollama = AiProviderPreset(
    id: 'ollama',
    label: 'Ollama / 本地模型',
    description: '本机或局域网 Ollama，通常无需 API Key',
    baseUrl: 'http://127.0.0.1:11434/v1',
    defaultModel: 'qwen2.5:7b',
    models: <String>['qwen2.5:7b', 'llama3.2', 'deepseek-r1:7b'],
    requiresApiKey: false,
  );

  static const List<AiProviderPreset> all = <AiProviderPreset>[
    deepseek,
    moonshot,
    zhipu,
    dashscope,
    siliconflow,
    opencodeGo,
    opencode,
    xai,
    openai,
    ollama,
    custom,
  ];

  static AiProviderPreset byId(String id) {
    for (final preset in all) {
      if (preset.id == id) return preset;
    }
    return custom;
  }
}

/// 一条 AI 供应商配置。API Key 只保存在本机安全存储中。
@immutable
class AiProviderProfile {
  const AiProviderProfile({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.apiKey = '',
    this.model = '',
    this.presetId = 'custom',
    this.protocol = AiApiProtocol.chatCompletions,
  });

  factory AiProviderProfile.fromJson(Map<String, dynamic> json) {
    return AiProviderProfile(
      id: (json['id'] as String? ?? '').trim(),
      name: (json['name'] as String? ?? '').trim(),
      baseUrl: (json['base_url'] as String? ?? '').trim(),
      apiKey: (json['api_key'] as String? ?? '').trim(),
      model: (json['model'] as String? ?? '').trim(),
      presetId: (json['preset_id'] as String? ?? 'custom').trim().isEmpty
          ? 'custom'
          : (json['preset_id'] as String).trim(),
      protocol: AiApiProtocol.fromId(json['protocol'] as String?),
    );
  }

  final String id;
  final String name;
  final String baseUrl;
  final String apiKey;
  final String model;
  final String presetId;
  final AiApiProtocol protocol;

  bool get isConfigured => baseUrl.trim().isNotEmpty && model.trim().isNotEmpty;

  AiProviderPreset get preset => AiProviderPresets.byId(presetId);

  String get displayName => name.trim().isNotEmpty ? name.trim() : preset.label;

  AiProviderProfile copyWith({
    String? id,
    String? name,
    String? baseUrl,
    String? apiKey,
    String? model,
    String? presetId,
    AiApiProtocol? protocol,
  }) {
    return AiProviderProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      presetId: presetId ?? this.presetId,
      protocol: protocol ?? this.protocol,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'base_url': baseUrl,
    'api_key': apiKey,
    'model': model,
    'preset_id': presetId,
    'protocol': protocol.id,
  };
}

/// 安全存储中的整份 AI 配置：供应商列表 + 当前默认供应商。
@immutable
class AiProviderConfigData {
  const AiProviderConfigData({
    this.profiles = const <AiProviderProfile>[],
    this.activeId = '',
  });

  factory AiProviderConfigData.fromJson(Map<String, dynamic> json) {
    final rawProfiles = json['profiles'];
    final profiles = <AiProviderProfile>[];
    if (rawProfiles is List) {
      for (final raw in rawProfiles) {
        if (raw is Map<String, dynamic>) {
          final profile = AiProviderProfile.fromJson(raw);
          if (profile.id.isNotEmpty) profiles.add(profile);
        }
      }
    }
    var activeId = (json['active_id'] as String? ?? '').trim();
    if (activeId.isEmpty && profiles.isNotEmpty) {
      activeId = profiles.first.id;
    }
    return AiProviderConfigData(
      profiles: List<AiProviderProfile>.unmodifiable(profiles),
      activeId: activeId,
    );
  }

  final List<AiProviderProfile> profiles;
  final String activeId;

  AiProviderProfile? get activeProfile {
    if (profiles.isEmpty) return null;
    for (final profile in profiles) {
      if (profile.id == activeId) return profile;
    }
    return profiles.first;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'profiles': profiles.map((p) => p.toJson()).toList(growable: false),
    'active_id': activeId,
  };
}

String generateAiProviderId() {
  final now = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final suffix = math.Random().nextInt(1 << 20).toRadixString(36);
  return 'ai_${now}_$suffix';
}

/// 规范化 Base URL：去尾部斜杠；本地地址缺协议时补 `http://`，其余补 `https://`。
String normalizeAiBaseUrl(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return '';
  if (!value.startsWith('http://') && !value.startsWith('https://')) {
    // 其它协议原样保留，交给校验器拒绝，避免拼成看似合法的 https://ftp://…
    if (RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*://').hasMatch(value)) {
      return value;
    }
    final lower = value.toLowerCase();
    final isLocal =
        lower.startsWith('localhost') ||
        lower.startsWith('127.') ||
        lower.startsWith('0.0.0.0') ||
        lower.startsWith('[::1]') ||
        lower.startsWith('10.') ||
        lower.startsWith('192.168.') ||
        RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(lower);
    value = '${isLocal ? 'http' : 'https'}://$value';
  }
  while (value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}

/// 校验 AI Base URL，返回 null 表示合法。
String? validateAiBaseUrl(String raw) {
  final normalized = normalizeAiBaseUrl(raw);
  if (normalized.isEmpty) return '请输入服务地址';
  final uri = Uri.tryParse(normalized);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return '请输入合法的 http(s) 地址，例如 https://api.deepseek.com/v1';
  }
  return null;
}

/// 发送给 OpenAI 兼容接口的消息角色。
enum AiChatRole { system, user, assistant }

@immutable
class AiChatMessage {
  const AiChatMessage({required this.role, required this.content});

  const AiChatMessage.system(this.content) : role = AiChatRole.system;
  const AiChatMessage.user(this.content) : role = AiChatRole.user;
  const AiChatMessage.assistant(this.content) : role = AiChatRole.assistant;

  final AiChatRole role;
  final String content;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'role': role.name,
    'content': content,
  };

  AiChatMessage copyWith({AiChatRole? role, String? content}) =>
      AiChatMessage(role: role ?? this.role, content: content ?? this.content);
}

enum AiAssistantMode { explain, ask }

/// 划词时带入 AI 的阅读上下文。
@immutable
class ReaderAiContext {
  const ReaderAiContext({
    required this.excerpt,
    this.bookTitle = '',
    this.author = '',
    this.chapterTitle = '',
    this.pageContext = '',
  });

  final String excerpt;
  final String bookTitle;
  final String author;
  final String chapterTitle;

  /// 选词所在的整页文字（可能被截断），帮助模型判断语境。
  final String pageContext;

  String get trimmedExcerpt => excerpt.trim();

  String get trimmedPageContext => pageContext.trim();
}
