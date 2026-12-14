import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'ai_models.dart';

/// AI 供应商配置存储抽象。实现必须把 API Key 与普通配置一起放进安全存储，
/// 不要写进 SharedPreferences 或日志。
abstract class AiProviderStore {
  Future<AiProviderConfigData> read();
  Future<void> write(AiProviderConfigData data);
}

class SecureAiProviderStore implements AiProviderStore {
  SecureAiProviderStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const String _key = 'echo_ai_providers_v1';

  @override
  Future<AiProviderConfigData> read() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) return const AiProviderConfigData();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AiProviderConfigData.fromJson(decoded);
      }
    } catch (_) {
      // 配置损坏或安全存储不可用时回退为空配置，不阻塞应用启动。
    }
    return const AiProviderConfigData();
  }

  @override
  Future<void> write(AiProviderConfigData data) async {
    try {
      await _storage.write(key: _key, value: jsonEncode(data.toJson()));
    } catch (_) {
      // 持久化失败不崩溃；本次会话内配置仍然可用。
    }
  }
}

class MemoryAiProviderStore implements AiProviderStore {
  MemoryAiProviderStore([
    AiProviderConfigData initial = const AiProviderConfigData(),
  ]) : _value = initial;

  AiProviderConfigData _value;

  AiProviderConfigData get value => _value;

  @override
  Future<AiProviderConfigData> read() async => _value;

  @override
  Future<void> write(AiProviderConfigData data) async {
    _value = data;
  }
}

final Provider<AiProviderStore> aiProviderStoreProvider =
    Provider<AiProviderStore>((ref) => SecureAiProviderStore());
