import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_models.dart';
import '../../core/ai/ai_provider_store.dart';

@immutable
class AiProvidersState {
  const AiProvidersState({
    this.profiles = const <AiProviderProfile>[],
    this.activeId = '',
    this.loaded = false,
    this.loading = false,
    this.error,
  });

  final List<AiProviderProfile> profiles;
  final String activeId;
  final bool loaded;
  final bool loading;
  final String? error;

  AiProviderProfile? get activeProfile {
    if (profiles.isEmpty) return null;
    for (final profile in profiles) {
      if (profile.id == activeId) return profile;
    }
    return profiles.first;
  }

  bool get hasActive => activeProfile != null;

  AiProvidersState copyWith({
    List<AiProviderProfile>? profiles,
    String? activeId,
    bool? loaded,
    bool? loading,
    String? error,
    bool clearError = false,
  }) {
    return AiProvidersState(
      profiles: profiles ?? this.profiles,
      activeId: activeId ?? this.activeId,
      loaded: loaded ?? this.loaded,
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// AI 供应商列表控制器：加载、保存、删除与切换默认供应商。
class AiProvidersController extends StateNotifier<AiProvidersState> {
  AiProvidersController(this._store) : super(const AiProvidersState());

  final AiProviderStore _store;
  Future<void>? _loadingFuture;

  Future<void> ensureLoaded() {
    if (state.loaded) return Future<void>.value();
    return _loadingFuture ??= _load();
  }

  Future<void> reload() {
    state = state.copyWith(loaded: false);
    return ensureLoaded();
  }

  Future<void> _load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final data = await _store.read();
      final profiles = List<AiProviderProfile>.unmodifiable(data.profiles);
      var activeId = data.activeId;
      if (profiles.isNotEmpty && !profiles.any((p) => p.id == activeId)) {
        activeId = profiles.first.id;
      }
      state = AiProvidersState(
        profiles: profiles,
        activeId: profiles.isEmpty ? '' : activeId,
        loaded: true,
      );
    } catch (e) {
      state = state.copyWith(
        loaded: true,
        loading: false,
        error: '读取 AI 供应商配置失败：$e',
      );
    } finally {
      _loadingFuture = null;
    }
  }

  Future<String?> save(AiProviderProfile profile) async {
    final normalized = profile.copyWith(
      name: profile.name.trim(),
      baseUrl: normalizeAiBaseUrl(profile.baseUrl),
      model: profile.model.trim(),
      apiKey: profile.apiKey.trim(),
    );
    if (normalized.id.trim().isEmpty) {
      return '供应商 ID 不能为空';
    }
    if (normalized.displayName.trim().isEmpty) {
      return '请填写供应商名称';
    }
    final baseUrlError = validateAiBaseUrl(normalized.baseUrl);
    if (baseUrlError != null) return baseUrlError;
    if (normalized.model.isEmpty) return '请填写模型名称';

    final profiles = List<AiProviderProfile>.of(state.profiles);
    final index = profiles.indexWhere((p) => p.id == normalized.id);
    if (index >= 0) {
      profiles[index] = normalized;
    } else {
      profiles.add(normalized);
    }
    final activeId = state.activeId.isEmpty ? normalized.id : state.activeId;
    await _persist(profiles, activeId);
    return state.error;
  }

  Future<String?> remove(String id) async {
    final profiles = List<AiProviderProfile>.of(state.profiles)
      ..removeWhere((p) => p.id == id);
    var activeId = state.activeId;
    if (activeId == id || !profiles.any((p) => p.id == activeId)) {
      activeId = profiles.isEmpty ? '' : profiles.first.id;
    }
    await _persist(profiles, activeId);
    return state.error;
  }

  Future<String?> setActive(String id) async {
    if (!state.profiles.any((p) => p.id == id)) return '供应商不存在';
    await _persist(state.profiles, id);
    return state.error;
  }

  Future<void> _persist(
    List<AiProviderProfile> profiles,
    String activeId,
  ) async {
    final next = AiProvidersState(
      profiles: List<AiProviderProfile>.unmodifiable(profiles),
      activeId: activeId,
      loaded: true,
    );
    state = next.copyWith(clearError: true);
    try {
      await _store.write(
        AiProviderConfigData(profiles: next.profiles, activeId: activeId),
      );
    } catch (e) {
      state = state.copyWith(error: '保存 AI 供应商配置失败：$e');
    }
  }

  void clearError() {
    if (state.error != null) state = state.copyWith(clearError: true);
  }
}

final StateNotifierProvider<AiProvidersController, AiProvidersState>
aiProvidersProvider =
    StateNotifierProvider<AiProvidersController, AiProvidersState>((ref) {
      final controller = AiProvidersController(
        ref.watch(aiProviderStoreProvider),
      );
      unawaited(controller.ensureLoaded());
      return controller;
    });
