import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../discover/discover_config.dart';
import '../translation/translation_models.dart';

/// 单机版全局配置（无内置写死服务地址，由首次启动引导或设置页配置）。
@immutable
class StandaloneConfig {
  const StandaloneConfig({
    this.ebookApiBaseUrl = '',
    this.ebookApiKey = '',
    this.onboardingCompleted = false,
    this.activeTtsModelId = '',
    this.activeTtsSpeakerId = 0,
    this.defaultTtsSpeed = 1.0,
    this.ttsDownloadMirror = 'ghfast',
    this.customTtsMirrorPrefix = '',
    this.zipvoiceRefAudioPath = '',
    this.zipvoiceRefText = '',
    this.systemTtsEngine = '',
    this.systemTtsVoice = '',
    this.keepScreenOnWhileReading = true,
    this.discoverConfigUrl = DiscoverConfigDefaults.defaultRemoteUrl,
    this.discoverSourceId = '',
    this.disabledDiscoverSourceIds = const <String>[],
    this.updateMirrorMode = 'auto',
    this.customUpdateMirrorPrefix = '',
    this.activeTranslationModelId = TranslationModelCatalog.defaultModelId,
    this.translationTargetLang = 'zh-Hans',
    this.translationDownloadMirror = TranslationModelCatalog.mirrorHfMirror,
    this.customTranslationMirrorPrefix = '',
    this.importedTranslationModelPath = '',
  });

  factory StandaloneConfig.fromJson(Map<String, dynamic> json) {
    final legacyPreferCn = json['prefer_cn_mirror'] as bool? ?? true;
    final rawMirror = (json['tts_download_mirror'] as String? ?? '').trim();
    final mirrorId = rawMirror.isNotEmpty
        ? rawMirror
        : (legacyPreferCn ? 'ghfast' : 'github');
    final hasDiscoverUrl = json.containsKey('discover_config_url');
    final rawDiscoverUrl =
        (json['discover_config_url'] as String? ?? '').trim();
    final discoverConfigUrl = !hasDiscoverUrl
        ? DiscoverConfigDefaults.defaultRemoteUrl
        : (rawDiscoverUrl == DiscoverConfigDefaults.legacyDefaultRemoteUrl
            ? DiscoverConfigDefaults.defaultRemoteUrl
            : rawDiscoverUrl);
    return StandaloneConfig(
      ebookApiBaseUrl: (json['ebook_api_base_url'] as String? ?? '').trim(),
      ebookApiKey: (json['ebook_api_key'] as String? ?? '').trim(),
      onboardingCompleted: json['onboarding_completed'] as bool? ?? false,
      activeTtsModelId: (json['active_tts_model_id'] as String? ?? '').trim(),
      activeTtsSpeakerId:
          (json['active_tts_speaker_id'] as num?)?.toInt() ?? 0,
      defaultTtsSpeed:
          ((json['default_tts_speed'] as num?)?.toDouble() ?? 1.0).clamp(
            0.5,
            2.5,
          ),
      ttsDownloadMirror: mirrorId,
      customTtsMirrorPrefix:
          (json['custom_tts_mirror_prefix'] as String? ?? '').trim(),
      zipvoiceRefAudioPath:
          (json['zipvoice_ref_audio_path'] as String? ?? '').trim(),
      zipvoiceRefText: (json['zipvoice_ref_text'] as String? ?? '').trim(),
      systemTtsEngine: (json['system_tts_engine'] as String? ?? '').trim(),
      systemTtsVoice: (json['system_tts_voice'] as String? ?? '').trim(),
      keepScreenOnWhileReading:
          json['keep_screen_on_while_reading'] as bool? ?? true,
      discoverConfigUrl: discoverConfigUrl,
      discoverSourceId: (json['discover_source_id'] as String? ?? '').trim(),
      disabledDiscoverSourceIds: List<String>.unmodifiable(
        (json['disabled_discover_source_ids'] as List<dynamic>? ??
                const <dynamic>[])
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty),
      ),
      updateMirrorMode: (json['update_mirror_mode'] as String? ?? 'auto').trim(),
      customUpdateMirrorPrefix:
          (json['custom_update_mirror_prefix'] as String? ?? '').trim(),
      activeTranslationModelId:
          (json['active_translation_model_id'] as String? ?? '').trim().isNotEmpty
          ? (json['active_translation_model_id'] as String).trim()
          : TranslationModelCatalog.defaultModelId,
      translationTargetLang:
          (json['translation_target_lang'] as String? ?? '').trim().isNotEmpty
          ? (json['translation_target_lang'] as String).trim()
          : 'zh-Hans',
      translationDownloadMirror:
          (json['translation_download_mirror'] as String? ?? '').trim().isNotEmpty
          ? (json['translation_download_mirror'] as String).trim()
          : TranslationModelCatalog.mirrorHfMirror,
      customTranslationMirrorPrefix:
          (json['custom_translation_mirror_prefix'] as String? ?? '').trim(),
      importedTranslationModelPath:
          (json['imported_translation_model_path'] as String? ?? '').trim(),
    );
  }

  final String ebookApiBaseUrl;
  final String ebookApiKey;
  final bool onboardingCompleted;
  final String activeTtsModelId;
  final int activeTtsSpeakerId;
  final double defaultTtsSpeed;
  final String ttsDownloadMirror;
  final String customTtsMirrorPrefix;
  final String zipvoiceRefAudioPath;
  final String zipvoiceRefText;
  final String systemTtsEngine;
  final String systemTtsVoice;
  final bool keepScreenOnWhileReading;
  final String discoverConfigUrl;
  final String discoverSourceId;
  final List<String> disabledDiscoverSourceIds;
  final String updateMirrorMode;
  final String customUpdateMirrorPrefix;
  final String activeTranslationModelId;
  final String translationTargetLang;
  final String translationDownloadMirror;
  final String customTranslationMirrorPrefix;
  final String importedTranslationModelPath;

  bool get preferCnMirror => ttsDownloadMirror != 'github';

  bool get hasEbookApi => ebookApiBaseUrl.trim().isNotEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'ebook_api_base_url': ebookApiBaseUrl,
    'ebook_api_key': ebookApiKey,
    'onboarding_completed': onboardingCompleted,
    'active_tts_model_id': activeTtsModelId,
    'active_tts_speaker_id': activeTtsSpeakerId,
    'default_tts_speed': defaultTtsSpeed,
    'tts_download_mirror': ttsDownloadMirror,
    'custom_tts_mirror_prefix': customTtsMirrorPrefix,
    'zipvoice_ref_audio_path': zipvoiceRefAudioPath,
    'zipvoice_ref_text': zipvoiceRefText,
    'system_tts_engine': systemTtsEngine,
    'system_tts_voice': systemTtsVoice,
    'prefer_cn_mirror': preferCnMirror,
    'keep_screen_on_while_reading': keepScreenOnWhileReading,
    'discover_config_url': discoverConfigUrl,
    'discover_source_id': discoverSourceId,
    if (disabledDiscoverSourceIds.isNotEmpty)
      'disabled_discover_source_ids': disabledDiscoverSourceIds,
    'update_mirror_mode': updateMirrorMode,
    'custom_update_mirror_prefix': customUpdateMirrorPrefix,
    'active_translation_model_id': activeTranslationModelId,
    'translation_target_lang': translationTargetLang,
    'translation_download_mirror': translationDownloadMirror,
    'custom_translation_mirror_prefix': customTranslationMirrorPrefix,
    'imported_translation_model_path': importedTranslationModelPath,
  };

  StandaloneConfig copyWith({
    String? ebookApiBaseUrl,
    String? ebookApiKey,
    bool? onboardingCompleted,
    String? activeTtsModelId,
    int? activeTtsSpeakerId,
    double? defaultTtsSpeed,
    String? ttsDownloadMirror,
    String? customTtsMirrorPrefix,
    String? zipvoiceRefAudioPath,
    String? zipvoiceRefText,
    String? systemTtsEngine,
    String? systemTtsVoice,
    bool? keepScreenOnWhileReading,
    String? discoverConfigUrl,
    String? discoverSourceId,
    List<String>? disabledDiscoverSourceIds,
    String? updateMirrorMode,
    String? customUpdateMirrorPrefix,
    String? activeTranslationModelId,
    String? translationTargetLang,
    String? translationDownloadMirror,
    String? customTranslationMirrorPrefix,
    String? importedTranslationModelPath,
  }) {
    return StandaloneConfig(
      ebookApiBaseUrl: ebookApiBaseUrl ?? this.ebookApiBaseUrl,
      ebookApiKey: ebookApiKey ?? this.ebookApiKey,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      activeTtsModelId: activeTtsModelId ?? this.activeTtsModelId,
      activeTtsSpeakerId: activeTtsSpeakerId ?? this.activeTtsSpeakerId,
      defaultTtsSpeed: defaultTtsSpeed ?? this.defaultTtsSpeed,
      ttsDownloadMirror: ttsDownloadMirror ?? this.ttsDownloadMirror,
      customTtsMirrorPrefix:
          customTtsMirrorPrefix ?? this.customTtsMirrorPrefix,
      zipvoiceRefAudioPath: zipvoiceRefAudioPath ?? this.zipvoiceRefAudioPath,
      zipvoiceRefText: zipvoiceRefText ?? this.zipvoiceRefText,
      systemTtsEngine: systemTtsEngine ?? this.systemTtsEngine,
      systemTtsVoice: systemTtsVoice ?? this.systemTtsVoice,
      keepScreenOnWhileReading:
          keepScreenOnWhileReading ?? this.keepScreenOnWhileReading,
      discoverConfigUrl: discoverConfigUrl ?? this.discoverConfigUrl,
      discoverSourceId: discoverSourceId ?? this.discoverSourceId,
      disabledDiscoverSourceIds:
          disabledDiscoverSourceIds ?? this.disabledDiscoverSourceIds,
      updateMirrorMode: updateMirrorMode ?? this.updateMirrorMode,
      customUpdateMirrorPrefix:
          customUpdateMirrorPrefix ?? this.customUpdateMirrorPrefix,
      activeTranslationModelId:
          activeTranslationModelId ?? this.activeTranslationModelId,
      translationTargetLang:
          translationTargetLang ?? this.translationTargetLang,
      translationDownloadMirror:
          translationDownloadMirror ?? this.translationDownloadMirror,
      customTranslationMirrorPrefix:
          customTranslationMirrorPrefix ?? this.customTranslationMirrorPrefix,
      importedTranslationModelPath:
          importedTranslationModelPath ?? this.importedTranslationModelPath,
    );
  }
}

/// 标准化 ebook-api URL（去尾部斜杠，缺协议时补 http://）。
String normalizeEbookApiUrl(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return '';
  if (!value.startsWith('http://') && !value.startsWith('https://')) {
    value = 'http://$value';
  }
  while (value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}

/// 校验 ebook-api URL 格式合法性，返回 null 表示合法。
String? validateEbookApiUrl(String raw) {
  final normalized = normalizeEbookApiUrl(raw);
  if (normalized.isEmpty) return '请输入 ebook-api 服务地址';
  final uri = Uri.tryParse(normalized);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return '请输入合法的 http(s) 地址，例如 http://192.168.1.10:8091';
  }
  return null;
}

abstract class StandaloneConfigStorage {
  Future<StandaloneConfig> read();
  Future<void> write(StandaloneConfig config);
}

class SecureStandaloneConfigStorage implements StandaloneConfigStorage {
  SecureStandaloneConfigStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const String _key = 'echo_standalone_config_v1';

  @override
  Future<StandaloneConfig> read() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) return const StandaloneConfig();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return StandaloneConfig.fromJson(decoded);
      }
    } catch (_) {
      // 忽略损坏配置，回退默认值。
    }
    return const StandaloneConfig();
  }

  @override
  Future<void> write(StandaloneConfig config) async {
    try {
      await _storage.write(key: _key, value: jsonEncode(config.toJson()));
    } catch (_) {
      // 持久化失败不崩溃。
    }
  }
}

class MemoryStandaloneConfigStorage implements StandaloneConfigStorage {
  MemoryStandaloneConfigStorage([
    StandaloneConfig initial = const StandaloneConfig(),
  ]) : _value = initial;

  StandaloneConfig _value;

  @override
  Future<StandaloneConfig> read() async => _value;

  @override
  Future<void> write(StandaloneConfig config) async {
    _value = config;
  }
}

/// 启动预加载缓存，确保首帧即可决定是否进入引导页。
abstract final class StandaloneConfigStore {
  static StandaloneConfig _cached = const StandaloneConfig();
  static StandaloneConfigStorage _storage = SecureStandaloneConfigStorage();

  static StandaloneConfig get cached => _cached;
  static StandaloneConfigStorage get storage => _storage;

  static Future<void> init({StandaloneConfigStorage? storage}) async {
    if (storage != null) _storage = storage;
    _cached = await _storage.read();
  }

  @visibleForTesting
  static void setForTest(
    StandaloneConfig config, {
    StandaloneConfigStorage? storage,
  }) {
    _cached = config;
    if (storage != null) _storage = storage;
  }
}

class StandaloneConfigController extends StateNotifier<StandaloneConfig> {
  StandaloneConfigController(this._storage, StandaloneConfig initial)
    : super(initial);

  final StandaloneConfigStorage _storage;

  Future<void> _commit(StandaloneConfig next) async {
    state = next;
    StandaloneConfigStore.setForTest(next);
    await _storage.write(next);
  }

  Future<void> setEbookApi({required String baseUrl, String apiKey = ''}) =>
      _commit(
        state.copyWith(
          ebookApiBaseUrl: normalizeEbookApiUrl(baseUrl),
          ebookApiKey: apiKey.trim(),
        ),
      );

  Future<void> clearEbookApi() =>
      _commit(state.copyWith(ebookApiBaseUrl: '', ebookApiKey: ''));

  Future<void> completeOnboarding() =>
      _commit(state.copyWith(onboardingCompleted: true));

  Future<void> setActiveTtsModel(String modelId, {int? speakerId}) => _commit(
    state.copyWith(
      activeTtsModelId: modelId,
      activeTtsSpeakerId: speakerId ?? state.activeTtsSpeakerId,
    ),
  );

  Future<void> setActiveTtsSpeaker(int speakerId) =>
      _commit(state.copyWith(activeTtsSpeakerId: speakerId));

  Future<void> setDefaultTtsSpeed(double speed) =>
      _commit(state.copyWith(defaultTtsSpeed: speed.clamp(0.5, 2.5)));

  Future<void> setTtsDownloadMirror(String mirrorId) =>
      _commit(state.copyWith(ttsDownloadMirror: mirrorId.trim()));

  Future<void> setCustomTtsMirrorPrefix(String prefix) =>
      _commit(state.copyWith(customTtsMirrorPrefix: prefix.trim()));

  Future<void> setZipvoiceReference({
    required String audioPath,
    required String text,
  }) => _commit(
    state.copyWith(
      zipvoiceRefAudioPath: audioPath.trim(),
      zipvoiceRefText: text.trim(),
    ),
  );

  Future<void> setSystemTtsSelection({
    required String enginePackage,
    String? voiceName,
  }) => _commit(
    state.copyWith(
      systemTtsEngine: enginePackage.trim(),
      systemTtsVoice: voiceName?.trim() ?? state.systemTtsVoice,
    ),
  );

  Future<void> setPreferCnMirror(bool prefer) =>
      setTtsDownloadMirror(prefer ? 'ghfast' : 'github');

  Future<void> setKeepScreenOnWhileReading(bool enabled) =>
      _commit(state.copyWith(keepScreenOnWhileReading: enabled));

  Future<void> setDiscoverConfigUrl(String url) =>
      _commit(state.copyWith(discoverConfigUrl: url.trim()));

  Future<void> resetDiscoverConfigUrl() => _commit(
    state.copyWith(discoverConfigUrl: DiscoverConfigDefaults.defaultRemoteUrl),
  );

  Future<void> setDiscoverSourceId(String sourceId) =>
      _commit(state.copyWith(discoverSourceId: sourceId.trim()));

  Future<void> setDiscoverSourceEnabled(String sourceId, bool enabled) {
    final normalized = sourceId.trim();
    if (normalized.isEmpty) return Future<void>.value();
    final next = List<String>.of(state.disabledDiscoverSourceIds);
    if (enabled) {
      next.removeWhere((id) => id == normalized);
    } else if (!next.contains(normalized)) {
      next.add(normalized);
    }
    return _commit(
      state.copyWith(
        disabledDiscoverSourceIds: List<String>.unmodifiable(next),
      ),
    );
  }

  Future<void> applyDiscoverBackup({
    String? configUrl,
    String? sourceId,
    List<String>? disabledSourceIds,
  }) {
    final nextUrl = (configUrl != null && configUrl.trim().isNotEmpty)
        ? configUrl.trim()
        : state.discoverConfigUrl;
    final nextSourceId = (sourceId != null && sourceId.trim().isNotEmpty)
        ? sourceId.trim()
        : state.discoverSourceId;
    final nextDisabled = disabledSourceIds != null
        ? List<String>.unmodifiable(
            <String>{
              ...state.disabledDiscoverSourceIds,
              ...disabledSourceIds.map((e) => e.trim()).where((e) => e.isNotEmpty),
            },
          )
        : state.disabledDiscoverSourceIds;
    return _commit(
      state.copyWith(
        discoverConfigUrl: nextUrl,
        discoverSourceId: nextSourceId,
        disabledDiscoverSourceIds: nextDisabled,
      ),
    );
  }

  Future<void> setUpdateMirrorMode(String modeId) =>
      _commit(state.copyWith(updateMirrorMode: modeId.trim()));

  Future<void> setCustomUpdateMirrorPrefix(String prefix) =>
      _commit(state.copyWith(customUpdateMirrorPrefix: prefix.trim()));

  Future<void> setActiveTranslationModel(String modelId) =>
      _commit(state.copyWith(activeTranslationModelId: modelId.trim()));

  Future<void> setTranslationTargetLang(String langCode) =>
      _commit(state.copyWith(translationTargetLang: langCode.trim()));

  Future<void> setTranslationDownloadMirror(String mirrorId) =>
      _commit(state.copyWith(translationDownloadMirror: mirrorId.trim()));

  Future<void> setCustomTranslationMirrorPrefix(String prefix) =>
      _commit(state.copyWith(customTranslationMirrorPrefix: prefix.trim()));

  Future<void> setImportedTranslationModelPath(String path) =>
      _commit(state.copyWith(importedTranslationModelPath: path.trim()));
}

final Provider<StandaloneConfigStorage> standaloneConfigStorageProvider =
    Provider<StandaloneConfigStorage>((ref) => StandaloneConfigStore.storage);

final StateNotifierProvider<StandaloneConfigController, StandaloneConfig>
standaloneConfigProvider =
    StateNotifierProvider<StandaloneConfigController, StandaloneConfig>((ref) {
      return StandaloneConfigController(
        ref.watch(standaloneConfigStorageProvider),
        StandaloneConfigStore.cached,
      );
    });
