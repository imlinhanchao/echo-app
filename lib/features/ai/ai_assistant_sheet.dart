import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_chat_service.dart';
import '../../core/ai/ai_models.dart';
import '../../core/ai/ai_prompts.dart';
import '../../design/echo_ambient.dart';
import '../../design/echo_surfaces.dart';
import '../../design/echo_tokens.dart';
import 'ai_provider_settings_page.dart';
import 'ai_providers_controller.dart';

/// 打开「词义解释 / 问 AI」抽屉。划选内容会作为上下文随每次提问发送。
Future<void> showAiAssistantSheet({
  required BuildContext context,
  required AiAssistantMode mode,
  required ReaderAiContext textContext,
  String? initialQuestion,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => AiAssistantSheet(
      mode: mode,
      textContext: textContext,
      initialQuestion: initialQuestion,
    ),
  );
}

class AiAssistantSheet extends ConsumerStatefulWidget {
  const AiAssistantSheet({
    super.key,
    required this.mode,
    required this.textContext,
    this.initialQuestion,
  });

  final AiAssistantMode mode;
  final ReaderAiContext textContext;
  final String? initialQuestion;

  @override
  ConsumerState<AiAssistantSheet> createState() => _AiAssistantSheetState();
}

class _AiAssistantSheetState extends ConsumerState<AiAssistantSheet> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final List<AiChatMessage> _history = <AiChatMessage>[];
  bool _loading = false;
  String? _error;
  bool _autoExplainStarted = false;
  bool _lastFailedWasExplain = false;

  bool get _isExplain => widget.mode == AiAssistantMode.explain;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      if (mounted) {
        ref.read(aiProvidersProvider.notifier).ensureLoaded();
      }
    });
    final initialQuestion = widget.initialQuestion?.trim();
    if (initialQuestion != null && initialQuestion.isNotEmpty) {
      _inputCtrl.text = initialQuestion;
    }
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scheduleAutoExplainIfReady(AiProvidersState providers) {
    if (!_isExplain ||
        _autoExplainStarted ||
        !providers.loaded ||
        providers.activeProfile == null) {
      return;
    }
    _autoExplainStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _runExplain();
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent + 120,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _runExplain() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _lastFailedWasExplain = true;
    });
    _scrollToBottom();
    try {
      final reply = await _request(
        AiReaderPrompts.buildMessages(
          context: widget.textContext,
          initialExplain: true,
        ),
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _history
          ..clear()
          ..add(AiChatMessage.assistant(reply));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _messageForError(e);
      });
    }
    _scrollToBottom();
  }

  Future<void> _sendQuestion() async {
    if (_loading) return;
    final text = _inputCtrl.text.trim();
    if (text.isEmpty) return;
    final providers = ref.read(aiProvidersProvider);
    if (providers.activeProfile == null) {
      setState(() => _error = '请先添加并选择一个 AI 供应商');
      return;
    }
    setState(() {
      _inputCtrl.clear();
      _history.add(AiChatMessage.user(text));
      _loading = true;
      _error = null;
      _lastFailedWasExplain = false;
    });
    _scrollToBottom();
    await _requestHistory();
  }

  Future<void> _retry() async {
    if (_loading) return;
    if (_lastFailedWasExplain || (_isExplain && _history.isEmpty)) {
      await _runExplain();
    } else {
      await _requestHistory();
    }
  }

  Future<void> _requestHistory() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    _scrollToBottom();
    try {
      final reply = await _request(
        AiReaderPrompts.buildMessages(
          context: widget.textContext,
          history: _history,
        ),
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _history.add(AiChatMessage.assistant(reply));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _messageForError(e);
      });
    }
    _scrollToBottom();
  }

  Future<String> _request(List<AiChatMessage> messages) async {
    final providers = ref.read(aiProvidersProvider);
    final provider = providers.activeProfile;
    if (provider == null) {
      throw const AiServiceException('请先添加并选择一个 AI 供应商');
    }
    return ref
        .read(aiChatServiceProvider)
        .chat(provider: provider, messages: messages);
  }

  String _messageForError(Object error) {
    if (error is AiServiceException) return error.message;
    return '请求失败：$error';
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AiProviderSettingsPage()),
    );
    if (!mounted) return;
    await ref.read(aiProvidersProvider.notifier).reload();
    if (!mounted) return;
    final providers = ref.read(aiProvidersProvider);
    if (providers.activeProfile != null && _history.isEmpty && !_loading) {
      setState(() => _autoExplainStarted = false);
    }
  }

  Future<void> _askSuggestion(String prompt) async {
    _inputCtrl.text = prompt;
    await _sendQuestion();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    final providers = ref.watch(aiProvidersProvider);
    final active = providers.activeProfile;
    _scheduleAutoExplainIfReady(providers);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: FractionallySizedBox(
        heightFactor: 0.92,
        child: Container(
          key: const Key('ai_assistant_sheet'),
          decoration: BoxDecoration(
            color: tokens.surfaceBase,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            border: Border(
              top: BorderSide(color: echoHairlineColor(context), width: 0.8),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const EchoSheetDragHandle(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tokens.primary.withValues(alpha: 0.12),
                        ),
                        child: Icon(
                          _isExplain
                              ? Icons.menu_book_outlined
                              : Icons.auto_awesome_outlined,
                          size: 18,
                          color: tokens.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isExplain ? '词义解释' : '问 AI',
                              style: textTheme.titleMedium?.copyWith(
                                color: tokens.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              active == null
                                  ? '未配置 AI 供应商'
                                  : '${active.displayName} · ${active.model}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelSmall?.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('ai_assistant_settings'),
                        tooltip: 'AI 供应商设置',
                        onPressed: _openSettings,
                        icon: Icon(
                          Icons.tune_rounded,
                          size: 19,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: _QuoteCard(widget.textContext),
                ),
                Expanded(
                  child: active == null && providers.loaded
                      ? _NoProviderView(onConfigure: _openSettings)
                      : ListView(
                          key: const Key('ai_assistant_messages'),
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                          children: [
                            if (providers.loading && !providers.loaded)
                              const Padding(
                                padding: EdgeInsets.only(top: 24),
                                child: Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                  ),
                                ),
                              ),
                            for (final message in _history)
                              _MessageBubble(message: message),
                            if (_loading)
                              _ThinkingBubble(
                                providerName: active?.displayName ?? '',
                              ),
                            if (_error != null)
                              _ErrorBubble(
                                message: _error!,
                                onRetry: _retry,
                                onConfigure: _openSettings,
                              ),
                            if (!_loading &&
                                _error == null &&
                                _history.isNotEmpty &&
                                _isExplain)
                              _SuggestionRow(onTap: _askSuggestion),
                          ],
                        ),
                ),
                if (active != null)
                  _buildComposer(context, tokens)
                else if (providers.loaded)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                    child: SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: FilledButton.icon(
                        key: const Key('ai_assistant_configure_button'),
                        onPressed: _openSettings,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('添加 AI 供应商'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildComposer(BuildContext context, EchoTokens tokens) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      decoration: BoxDecoration(
        color: tokens.surfaceElevated.withValues(alpha: 0.65),
        border: Border(
          top: BorderSide(color: echoHairlineColor(context), width: 0.8),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              key: const Key('ai_assistant_input'),
              controller: _inputCtrl,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _sendQuestion(),
              style: textTheme.bodyMedium?.copyWith(
                color: tokens.textPrimary,
                height: 1.45,
              ),
              decoration: InputDecoration(
                hintText: '就这段文字继续提问…',
                isDense: true,
                filled: true,
                fillColor: tokens.surfaceSubtle.withValues(alpha: 0.5),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: echoHairlineColor(context),
                    width: 0.8,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: echoHairlineColor(context),
                    width: 0.8,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            key: const Key('ai_assistant_send'),
            tooltip: '发送',
            onPressed: _loading ? null : _sendQuestion,
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.arrow_upward_rounded, size: 19),
          ),
        ],
      ),
    );
  }
}

class _QuoteCard extends StatelessWidget {
  const _QuoteCard(this.context);

  final ReaderAiContext context;

  @override
  Widget build(BuildContext wrapperContext) {
    final tokens = Theme.of(wrapperContext).extension<EchoTokens>()!;
    final textTheme = Theme.of(wrapperContext).textTheme;
    final meta = <String>[
      if (context.bookTitle.trim().isNotEmpty) '《${context.bookTitle.trim()}》',
      if (context.chapterTitle.trim().isNotEmpty) context.chapterTitle.trim(),
    ].join(' · ');

    return Container(
      key: const Key('ai_assistant_quote_card'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: tokens.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border(
          left: BorderSide(
            color: tokens.primary.withValues(alpha: 0.55),
            width: 3,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (meta.isNotEmpty) ...[
            Text(
              meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Text(
            context.trimmedExcerpt,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: tokens.textPrimary,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoProviderView extends StatelessWidget {
  const _NoProviderView({required this.onConfigure});

  final VoidCallback onConfigure;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.smart_toy_outlined,
              size: 34,
              color: tokens.textDisabled,
            ),
            const SizedBox(height: 12),
            Text(
              '尚未配置 AI 供应商',
              style: textTheme.titleSmall?.copyWith(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '添加 DeepSeek、Kimi、智谱、通义千问或任意 OpenAI 兼容服务，即可使用划词释义与提问。',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: tokens.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton.icon(
                key: const Key('ai_assistant_configure_empty'),
                onPressed: onConfigure,
                icon: const Icon(Icons.settings_outlined, size: 18),
                label: const Text('去配置 AI 供应商'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final AiChatMessage message;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    final isUser = message.role == AiChatRole.user;

    if (isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          key: const Key('ai_assistant_user_message'),
          margin: const EdgeInsets.only(top: 8, left: 32),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
          decoration: BoxDecoration(
            color: tokens.primary.withValues(alpha: 0.15),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(14),
              topRight: Radius.circular(14),
              bottomLeft: Radius.circular(14),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(
            message.content,
            style: textTheme.bodyMedium?.copyWith(
              color: tokens.textPrimary,
              height: 1.55,
            ),
          ),
        ),
      );
    }

    return Container(
      key: const Key('ai_assistant_answer'),
      margin: const EdgeInsets.only(top: 10, right: 8),
      padding: const EdgeInsets.fromLTRB(14, 11, 8, 6),
      decoration: echoElevatedCardDecoration(context, radius: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MarkdownBody(
            data: message.content,
            selectable: true,
            styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context))
                .copyWith(
                  blockSpacing: 8,
                  listIndent: 16,
                  p: textTheme.bodyMedium?.copyWith(
                    color: tokens.textPrimary,
                    height: 1.65,
                  ),
                  listBullet: textTheme.bodyMedium?.copyWith(
                    color: tokens.textPrimary,
                    height: 1.65,
                  ),
                  strong: textTheme.bodyMedium?.copyWith(
                    color: tokens.textPrimary,
                    fontWeight: FontWeight.w700,
                    height: 1.65,
                  ),
                  h1: textTheme.titleMedium?.copyWith(
                    color: tokens.textPrimary,
                  ),
                  h2: textTheme.titleSmall?.copyWith(color: tokens.textPrimary),
                  h3: textTheme.titleSmall?.copyWith(color: tokens.textPrimary),
                  code: textTheme.bodySmall?.copyWith(
                    color: tokens.primary,
                    backgroundColor: tokens.surfaceSubtle.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                unawaited(
                  Clipboard.setData(ClipboardData(text: message.content)),
                );
                ScaffoldMessenger.maybeOf(
                  context,
                )?.showSnackBar(const SnackBar(content: Text('已复制 AI 回答')));
              },
              icon: const Icon(Icons.content_copy_rounded, size: 15),
              label: const Text('复制'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: tokens.textSecondary,
                textStyle: textTheme.labelSmall,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThinkingBubble extends StatelessWidget {
  const _ThinkingBubble({required this.providerName});

  final String providerName;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      key: const Key('ai_assistant_thinking'),
      margin: const EdgeInsets.only(top: 10, right: 24),
      padding: const EdgeInsets.all(14),
      decoration: echoElevatedCardDecoration(context, radius: 14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: tokens.primary,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            providerName.isEmpty ? '正在思考…' : '$providerName 正在思考…',
            style: textTheme.bodySmall?.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _ErrorBubble extends StatelessWidget {
  const _ErrorBubble({
    required this.message,
    required this.onRetry,
    required this.onConfigure,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onConfigure;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      key: const Key('ai_assistant_error'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
      decoration: BoxDecoration(
        color: tokens.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: tokens.error.withValues(alpha: 0.22),
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline, size: 17, color: tokens.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: textTheme.bodySmall?.copyWith(
                    color: tokens.error,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 2,
            children: [
              TextButton.icon(
                key: const Key('ai_assistant_retry'),
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('重试'),
              ),
              TextButton.icon(
                key: const Key('ai_assistant_error_settings'),
                onPressed: onConfigure,
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: const Text('检查配置'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({required this.onTap});

  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    const suggestions = <String>['请用更通俗的话解释一遍。', '请结合原文举一个例子。', '请补充必要的背景知识。'];
    return Padding(
      padding: const EdgeInsets.only(top: 10, right: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final text in suggestions)
            ActionChip(
              label: Text(
                text,
                style: textTheme.labelSmall?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
              visualDensity: VisualDensity.compact,
              onPressed: () => onTap(text),
            ),
        ],
      ),
    );
  }
}
