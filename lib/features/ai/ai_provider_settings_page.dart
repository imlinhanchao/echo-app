import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_chat_service.dart';
import '../../core/ai/ai_models.dart';
import '../../design/echo_ambient.dart';
import '../../design/echo_buttons.dart';
import '../../design/echo_metrics.dart';
import '../../design/echo_surfaces.dart';
import '../../design/echo_tokens.dart';
import 'ai_providers_controller.dart';

/// AI 供应商设置页：管理 OpenAI 兼容服务、默认供应商与连接测试。
class AiProviderSettingsPage extends ConsumerStatefulWidget {
  const AiProviderSettingsPage({super.key});

  @override
  ConsumerState<AiProviderSettingsPage> createState() =>
      _AiProviderSettingsPageState();
}

class _AiProviderSettingsPageState
    extends ConsumerState<AiProviderSettingsPage> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      if (mounted) {
        ref.read(aiProvidersProvider.notifier).ensureLoaded();
      }
    });
  }

  Future<void> _openEditor([AiProviderProfile? existing]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AiProviderEditorSheet(existing: existing),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(existing == null ? '已添加 AI 供应商' : '已保存 AI 供应商')),
      );
    }
  }

  Future<void> _confirmDelete(AiProviderProfile profile) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('删除 AI 供应商'),
        content: Text('确定删除「${profile.displayName}」吗？本机保存的 API Key 也会一并删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('ai_provider_delete_confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(
                dialogCtx,
              ).extension<EchoTokens>()!.error,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final error = await ref
        .read(aiProvidersProvider.notifier)
        .remove(profile.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error ?? '已删除「${profile.displayName}」')),
    );
  }

  Future<void> _activate(AiProviderProfile profile) async {
    final error = await ref
        .read(aiProvidersProvider.notifier)
        .setActive(profile.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error ?? '已设为默认：${profile.displayName}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(aiProvidersProvider);
    final active = state.activeProfile;

    return Scaffold(
      key: const Key('ai_provider_settings_page'),
      appBar: AppBar(title: const Text('AI 供应商')),
      body: EchoAmbientBackground(
        child: ListView(
          padding: const EdgeInsets.all(EchoMetrics.pagePadding),
          children: [
            _HeaderCard(active: active),
            const SizedBox(height: EchoMetrics.space3),
            if (state.error != null) ...[
              Container(
                key: const Key('ai_provider_error_banner'),
                padding: const EdgeInsets.all(14),
                decoration: echoElevatedCardDecoration(
                  context,
                  radius: 14,
                  color: tokens.error.withValues(alpha: 0.08),
                  borderColor: tokens.error.withValues(alpha: 0.25),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, size: 18, color: tokens.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.error!,
                        style: textTheme.bodySmall?.copyWith(
                          color: tokens.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: EchoMetrics.space3),
            ],
            Row(
              children: [
                const Expanded(
                  child: EchoSectionHeader(
                    title: '供应商',
                    subtitle: 'OpenAI 兼容协议',
                  ),
                ),
                TextButton.icon(
                  key: const Key('ai_provider_add_button'),
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('添加'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (state.loading && !state.loaded)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 36),
                child: Center(
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
              )
            else if (state.profiles.isEmpty)
              _EmptyProvidersCard(onAdd: () => _openEditor())
            else
              for (final profile in state.profiles) ...[
                _AiProviderCard(
                  profile: profile,
                  isActive: profile.id == state.activeId,
                  onEdit: () => _openEditor(profile),
                  onDelete: () => _confirmDelete(profile),
                  onActivate: () => _activate(profile),
                ),
                const SizedBox(height: 12),
              ],
            const SizedBox(height: 10),
            Text(
              'API Key 仅保存在本机安全存储，不会上传到 Echo 服务器。划词时会把书名、章节、所选文字与所在页片段发送给你选择的 AI 服务。',
              style: textTheme.bodySmall?.copyWith(
                color: tokens.textSecondary,
                height: 1.55,
              ),
            ),
            const SizedBox(height: EchoMetrics.space3),
          ],
        ),
      ),
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.active});

  final AiProviderProfile? active;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      key: const Key('ai_provider_header_card'),
      padding: const EdgeInsets.all(EchoMetrics.space3),
      decoration: echoElevatedCardDecoration(context, radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: tokens.primary.withValues(alpha: 0.12),
                ),
                child: Icon(
                  Icons.auto_awesome_outlined,
                  size: 21,
                  color: tokens.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '划词释义与 AI 提问',
                      style: textTheme.titleMedium?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      active == null
                          ? '尚未选择默认供应商'
                          : '当前：${active!.displayName} · ${active!.model}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (active != null)
                EchoPillBadge(
                  label: active!.preset.label,
                  color: tokens.primary,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '在阅读器长按选中文字，点击「释义」获得语境中的词义解释，或点击「问 AI」带着这段原文继续追问。支持 DeepSeek、Kimi、智谱、通义千问、OpenCode Go（订阅）、OpenCode Zen（按量）、xAI (Grok)、OpenAI 及任意 OpenAI 兼容服务。OpenCode Go 与 Zen 共用同一把 OpenCode API Key，但 Base URL 和额度不同。',
            style: textTheme.bodySmall?.copyWith(
              color: tokens.textSecondary,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyProvidersCard extends StatelessWidget {
  const _EmptyProvidersCard({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      key: const Key('ai_provider_empty'),
      padding: const EdgeInsets.all(EchoMetrics.space3),
      decoration: echoElevatedCardDecoration(context, radius: 16),
      child: Column(
        children: [
          Icon(Icons.smart_toy_outlined, size: 32, color: tokens.textDisabled),
          const SizedBox(height: 10),
          Text(
            '还没有 AI 供应商',
            style: textTheme.titleSmall?.copyWith(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '添加 DeepSeek、OpenCode Go、xAI (Grok)、Kimi 等服务后，就能在阅读器里划词释义或提问。',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: tokens.textSecondary),
          ),
          const SizedBox(height: 14),
          EchoPrimaryButton(
            key: const Key('ai_provider_empty_add'),
            icon: Icons.add_rounded,
            label: '添加供应商',
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}

class _AiProviderCard extends ConsumerStatefulWidget {
  const _AiProviderCard({
    required this.profile,
    required this.isActive,
    required this.onEdit,
    required this.onDelete,
    required this.onActivate,
  });

  final AiProviderProfile profile;
  final bool isActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onActivate;

  @override
  ConsumerState<_AiProviderCard> createState() => _AiProviderCardState();
}

class _AiProviderCardState extends ConsumerState<_AiProviderCard> {
  bool _testing = false;
  String? _testMessage;
  bool _testOk = false;

  Future<void> _test() async {
    if (_testing) return;
    setState(() {
      _testing = true;
      _testMessage = null;
    });
    try {
      final reply = await ref
          .read(aiChatServiceProvider)
          .testConnection(widget.profile);
      if (!mounted) return;
      setState(() {
        _testOk = true;
        _testMessage = '连接成功：${_shorten(reply, 60)}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testOk = false;
        _testMessage = e is AiServiceException ? e.message : '连接失败：$e';
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  static String _shorten(String text, int max) {
    final oneLine = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (oneLine.length <= max) return oneLine;
    return '${oneLine.substring(0, max)}…';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    final profile = widget.profile;
    final host = Uri.tryParse(profile.baseUrl)?.host ?? profile.baseUrl;

    return Container(
      key: Key('ai_provider_card_${profile.id}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
      decoration: echoElevatedCardDecoration(
        context,
        radius: 16,
        borderColor: widget.isActive
            ? tokens.primary.withValues(alpha: 0.45)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            profile.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleSmall?.copyWith(
                              color: tokens.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (widget.isActive) ...[
                          const SizedBox(width: 8),
                          EchoPillBadge(
                            label: '默认',
                            color: tokens.primary,
                            filled: true,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${profile.model} · $host'
                      '${profile.protocol == AiApiProtocol.chatCompletions ? '' : ' · ${profile.protocol.label}'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                    if (profile.apiKey.isEmpty &&
                        profile.preset.requiresApiKey) ...[
                      const SizedBox(height: 4),
                      Text(
                        '未填写 API Key',
                        style: textTheme.labelSmall?.copyWith(
                          color: tokens.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<String>(
                key: Key('ai_provider_menu_${profile.id}'),
                tooltip: '更多操作',
                onSelected: (value) {
                  switch (value) {
                    case 'activate':
                      widget.onActivate();
                      break;
                    case 'delete':
                      widget.onDelete();
                      break;
                  }
                },
                itemBuilder: (_) => <PopupMenuEntry<String>>[
                  if (!widget.isActive)
                    const PopupMenuItem<String>(
                      value: 'activate',
                      child: Text('设为默认'),
                    ),
                  const PopupMenuItem<String>(
                    value: 'delete',
                    child: Text('删除'),
                  ),
                ],
                icon: Icon(
                  Icons.more_horiz_rounded,
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ),
          if (_testMessage != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: (_testOk ? tokens.primary : tokens.error).withValues(
                  alpha: 0.08,
                ),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                _testMessage!,
                style: textTheme.bodySmall?.copyWith(
                  color: _testOk ? tokens.textSecondary : tokens.error,
                  height: 1.4,
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
          Wrap(
            spacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                key: Key('ai_provider_test_${profile.id}'),
                onPressed: _testing ? null : _test,
                icon: _testing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.wifi_tethering_rounded, size: 16),
                label: Text(_testing ? '测试中' : '测试'),
              ),
              TextButton.icon(
                key: Key('ai_provider_edit_${profile.id}'),
                onPressed: widget.onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('编辑'),
              ),
              if (!widget.isActive)
                TextButton.icon(
                  key: Key('ai_provider_activate_${profile.id}'),
                  onPressed: widget.onActivate,
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                  ),
                  label: const Text('设为默认'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AiProviderEditorSheet extends ConsumerStatefulWidget {
  const _AiProviderEditorSheet({this.existing});

  final AiProviderProfile? existing;

  @override
  ConsumerState<_AiProviderEditorSheet> createState() =>
      _AiProviderEditorSheetState();
}

class _AiProviderEditorSheetState
    extends ConsumerState<_AiProviderEditorSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _baseUrlCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _apiKeyCtrl;
  late String _presetId;
  late AiApiProtocol _protocol;
  bool _obscureKey = true;
  bool _saving = false;
  bool _testing = false;
  String? _message;
  bool _messageOk = false;
  List<String> _apiModels = const <String>[];
  bool _loadingModels = false;
  String? _modelsMessage;
  bool _modelsMessageOk = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final preset = existing?.preset ?? AiProviderPresets.deepseek;
    _presetId = existing?.presetId ?? preset.id;
    _protocol = existing?.protocol ?? preset.protocol;
    _nameCtrl = TextEditingController(text: existing?.name ?? preset.label);
    _baseUrlCtrl = TextEditingController(
      text: existing?.baseUrl ?? preset.baseUrl,
    );
    _modelCtrl = TextEditingController(
      text: existing?.model ?? preset.defaultModel,
    );
    _apiKeyCtrl = TextEditingController(text: existing?.apiKey ?? '');
    if (existing != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fetchModels();
      });
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _baseUrlCtrl.dispose();
    _modelCtrl.dispose();
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  AiProviderPreset get _preset => AiProviderPresets.byId(_presetId);

  void _applyPreset(AiProviderPreset preset) {
    setState(() {
      _presetId = preset.id;
      _nameCtrl.text = preset.label;
      _baseUrlCtrl.text = preset.baseUrl;
      _modelCtrl.text = preset.defaultModel;
      _protocol = preset.protocol;
      _message = null;
      _apiModels = const <String>[];
      _modelsMessage = null;
      _modelsMessageOk = false;
    });
  }

  Future<void> _fetchModels() async {
    if (_loadingModels) return;
    final draft = _draft();
    final urlError = validateAiBaseUrl(draft.baseUrl);
    if (urlError != null) {
      setState(() {
        _modelsMessageOk = false;
        _modelsMessage = urlError;
      });
      return;
    }
    setState(() {
      _loadingModels = true;
      _modelsMessage = null;
    });
    try {
      final models = await ref.read(aiChatServiceProvider).listModels(draft);
      if (!mounted) return;
      setState(() {
        _loadingModels = false;
        _apiModels = models;
        if (models.isEmpty) {
          _modelsMessageOk = false;
          _modelsMessage = 'API 未返回模型列表';
        } else {
          _modelsMessageOk = true;
          _modelsMessage = '已从 API 读取 ${models.length} 个模型';
          if (_modelCtrl.text.trim().isEmpty) {
            _modelCtrl.text = models.first;
          }
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingModels = false;
        _modelsMessageOk = false;
        _modelsMessage = e is AiServiceException ? e.message : '读取模型列表失败：$e';
      });
    }
  }

  List<String> _modelOptions() {
    final ids = <String>{};
    if (_apiModels.isNotEmpty) {
      ids.addAll(_apiModels);
    } else {
      ids.addAll(_preset.models);
    }
    final current = _modelCtrl.text.trim();
    if (current.isNotEmpty) ids.add(current);
    final list = ids.toList()..sort();
    return list;
  }

  AiProviderProfile _draft() {
    final rawBaseUrl = _baseUrlCtrl.text.trim();
    return AiProviderProfile(
      id: widget.existing?.id ?? generateAiProviderId(),
      name: _nameCtrl.text.trim(),
      baseUrl: normalizeAiBaseUrl(rawBaseUrl),
      model: _modelCtrl.text.trim(),
      apiKey: _apiKeyCtrl.text.trim(),
      presetId: _presetId,
      protocol: _protocol,
    );
  }

  String? _validateDraft(AiProviderProfile draft) {
    if (draft.name.isEmpty) return '请填写供应商名称';
    final urlError = validateAiBaseUrl(draft.baseUrl);
    if (urlError != null) return urlError;
    if (draft.model.isEmpty) return '请填写模型名称';
    return null;
  }

  Future<void> _test() async {
    if (_testing || _saving) return;
    final draft = _draft();
    final error = _validateDraft(draft);
    if (error != null) {
      setState(() {
        _messageOk = false;
        _message = error;
      });
      return;
    }
    setState(() {
      _testing = true;
      _message = null;
    });
    try {
      final reply = await ref.read(aiChatServiceProvider).testConnection(draft);
      if (!mounted) return;
      setState(() {
        _messageOk = true;
        _message = '连接成功：${_AiProviderCardState._shorten(reply, 80)}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messageOk = false;
        _message = e is AiServiceException ? e.message : '连接失败：$e';
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    if (_saving || _testing) return;
    final draft = _draft();
    final error = _validateDraft(draft);
    if (error != null) {
      setState(() {
        _messageOk = false;
        _message = error;
      });
      return;
    }
    setState(() => _saving = true);
    final saveError = await ref.read(aiProvidersProvider.notifier).save(draft);
    if (!mounted) return;
    setState(() => _saving = false);
    if (saveError != null) {
      setState(() {
        _messageOk = false;
        _message = saveError;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    const fieldPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 12);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: tokens.surfaceBase,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const EchoSheetDragHandle(),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.existing == null ? '添加 AI 供应商' : '编辑 AI 供应商',
                        style: textTheme.titleLarge?.copyWith(
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                    if (widget.existing != null)
                      EchoPillBadge(
                        label: widget.existing!.preset.label,
                        color: tokens.primary,
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: const Key('ai_provider_preset_dropdown'),
                  initialValue: _presetId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '服务预设',
                    contentPadding: fieldPadding,
                  ),
                  items: AiProviderPresets.all
                      .map(
                        (preset) => DropdownMenuItem<String>(
                          value: preset.id,
                          child: Text(
                            preset.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value == null) return;
                    _applyPreset(AiProviderPresets.byId(value));
                  },
                ),
                const SizedBox(height: 6),
                Text(
                  _preset.description,
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('ai_provider_name_input'),
                  controller: _nameCtrl,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '显示名称',
                    hintText: '例如：DeepSeek',
                    contentPadding: fieldPadding,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('ai_provider_base_url_input'),
                  controller: _baseUrlCtrl,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Base URL',
                    hintText: 'https://api.deepseek.com/v1',
                    helperText: _presetId == 'opencode_go'
                        ? 'OpenCode Go 订阅专用地址；与 Zen 的地址和额度相互独立'
                        : (_presetId == 'opencode'
                              ? 'OpenCode Zen / Console 按量付费地址；协议可切换 Chat / Responses / Anthropic'
                              : '填到 /v1 即可，也可直接填写完整 /chat/completions 地址'),
                    contentPadding: fieldPadding,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<AiApiProtocol>(
                  key: const Key('ai_provider_protocol_dropdown'),
                  initialValue: _protocol,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '接口协议',
                    contentPadding: fieldPadding,
                  ),
                  items: AiApiProtocol.values
                      .map(
                        (protocol) => DropdownMenuItem<AiApiProtocol>(
                          value: protocol,
                          child: Text(protocol.label),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _protocol = value);
                  },
                ),
                const SizedBox(height: 4),
                Text(
                  _protocol.description,
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: '从列表选择模型',
                          contentPadding: fieldPadding,
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            key: const Key('ai_provider_model_dropdown'),
                            value:
                                _modelOptions().contains(_modelCtrl.text.trim())
                                ? _modelCtrl.text.trim()
                                : null,
                            hint: Text(_loadingModels ? '正在读取模型列表…' : '选择模型'),
                            isExpanded: true,
                            isDense: true,
                            items: [
                              for (final model in _modelOptions())
                                DropdownMenuItem<String>(
                                  value: model,
                                  child: Text(
                                    model,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (value) {
                              if (value == null) return;
                              setState(() => _modelCtrl.text = value);
                            },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      key: const Key('ai_provider_fetch_models_button'),
                      tooltip: '从 API 读取模型列表',
                      onPressed: _loadingModels ? null : _fetchModels,
                      icon: _loadingModels
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 20),
                    ),
                  ],
                ),
                if (_modelsMessage != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    _modelsMessage!,
                    style: textTheme.labelSmall?.copyWith(
                      color: _modelsMessageOk
                          ? tokens.textSecondary
                          : tokens.error,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  key: const Key('ai_provider_model_input'),
                  controller: _modelCtrl,
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: '模型名称',
                    hintText: _presetId == 'opencode_go'
                        ? '例如：kimi-k3'
                        : '例如：deepseek-chat',
                    helperText: _presetId == 'opencode_go'
                        ? 'Go 直接填模型 ID，不要加 opencode-go/ 前缀'
                        : '可从上方 API 列表选择，也可手动输入',
                    contentPadding: fieldPadding,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('ai_provider_api_key_input'),
                  controller: _apiKeyCtrl,
                  obscureText: _obscureKey,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    labelText: 'API Key',
                    hintText: _preset.requiresApiKey
                        ? '粘贴供应商控制台的 Key'
                        : '本地服务可留空',
                    helperText: '仅保存在本机安全存储，不会上传到 Echo 服务器',
                    contentPadding: fieldPadding,
                    suffixIcon: IconButton(
                      tooltip: _obscureKey ? '显示 API Key' : '隐藏 API Key',
                      onPressed: () =>
                          setState(() => _obscureKey = !_obscureKey),
                      icon: Icon(
                        _obscureKey
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                if (_message != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: (_messageOk ? tokens.primary : tokens.error)
                          .withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _message!,
                      style: textTheme.bodySmall?.copyWith(
                        color: _messageOk ? tokens.textSecondary : tokens.error,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: EchoSecondaryButton(
                        key: const Key('ai_provider_test_button'),
                        icon: Icons.wifi_tethering_rounded,
                        label: _testing ? '测试中…' : '测试连接',
                        onPressed: (_testing || _saving) ? null : _test,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: EchoPrimaryButton(
                        key: const Key('ai_provider_save_button'),
                        icon: Icons.check_rounded,
                        label: _saving ? '保存中…' : '保存',
                        busy: _saving,
                        onPressed: (_testing || _saving) ? null : _save,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
