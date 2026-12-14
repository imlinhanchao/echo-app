import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/backup/backup_models.dart';
import '../../core/book_sources/book_source_manager.dart';
import '../../core/book_sources/book_source_models.dart';
import '../../core/offline/offline_store.dart' show formatBytes;
import '../../design/echo_ambient.dart';
import '../../design/echo_buttons.dart';
import '../../design/echo_metrics.dart';
import '../../design/echo_surfaces.dart';
import '../../design/echo_tokens.dart';
import '../book_sources/book_source_detail_page.dart';
import 'data_backup_controller.dart';

/// 数据备份与跨设备迁移设置页：
/// - 导出 `.zip`（在线书源配置、荐书源规则、划线、阅读进度，以及可选书籍实体）
/// - 导入 `.zip`（导入前预览勾选 + 安全合并，书源书籍持久化进待恢复清单支持批量续传）
class DataBackupPage extends ConsumerStatefulWidget {
  const DataBackupPage({
    super.key,
    this.pickBackupArchive,
    this.shareBackupFile,
  });

  /// 测试可注入自定义选包回调（默认调用系统 `FilePicker`）。
  final Future<({String? path, Uint8List? bytes})?> Function()?
  pickBackupArchive;

  /// 测试可注入自定义分享回调（默认调用 `SharePlus.instance.share`）。
  final Future<void> Function(String filePath)? shareBackupFile;

  @override
  ConsumerState<DataBackupPage> createState() => _DataBackupPageState();
}

class _DataBackupPageState extends ConsumerState<DataBackupPage> {
  bool _includeBookSources = true;
  bool _includeCredentials = false;
  bool _includeDiscover = true;
  bool _includeAnnotations = true;
  bool _includeReadingPositions = true;
  BackupBookEntityMode _entityMode = BackupBookEntityMode.none;

  final Set<String> _selectedPendingIds = <String>{};
  bool _pendingSelectionInitialized = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      if (mounted) {
        ref.read(dataBackupControllerProvider.notifier).refresh();
      }
    });
  }

  void _syncPendingSelection(List<PendingRestoreBook> pending) {
    final validIds = pending.map((e) => e.id).toSet();
    _selectedPendingIds.removeWhere((id) => !validIds.contains(id));
    if (!_pendingSelectionInitialized && pending.isNotEmpty) {
      _selectedPendingIds.addAll(validIds);
      _pendingSelectionInitialized = true;
    }
  }

  Future<void> _exportBackup() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final result = await ref
          .read(dataBackupControllerProvider.notifier)
          .exportBackup(
            BackupExportOptions(
              includeBookSources: _includeBookSources,
              includeCredentials: _includeBookSources && _includeCredentials,
              includeDiscover: _includeDiscover,
              includeAnnotations: _includeAnnotations,
              includeReadingPositions: _includeReadingPositions,
              entityMode: _entityMode,
            ),
          );
      if (!mounted) return;
      final summary =
          '已导出备份 (${formatBytes(result.sizeBytes)})：'
          '${result.booksExported} 本书'
          '${result.bundledEntitiesCount > 0 ? "（含 ${result.bundledEntitiesCount} 个实体）" : ""}'
          ' · ${result.annotationsCount} 条划线';
      messenger?.showSnackBar(SnackBar(content: Text(summary)));
      if (widget.shareBackupFile != null) {
        await widget.shareBackupFile!(result.filePath);
      } else {
        try {
          await SharePlus.instance.share(
            ShareParams(
              files: <XFile>[XFile(result.filePath)],
              subject: 'Echo 数据备份',
            ),
          );
        } catch (_) {
          // 桌面或无系统分享面板环境忽略，文件已保存到本地路径
        }
      }
    } catch (e) {
      if (!mounted) return;
      messenger?.showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  Future<void> _pickAndInspectBackup() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      String? filePath;
      Uint8List? bytes;

      if (widget.pickBackupArchive != null) {
        final picked = await widget.pickBackupArchive!();
        if (picked == null) return;
        filePath = picked.path;
        bytes = picked.bytes;
      } else {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const <String>['zip'],
        );
        if (file == null) return;
        filePath = file.path;
        if (filePath == null || filePath.isEmpty) {
          bytes = await file.readAsBytes();
        }
      }

      if ((filePath == null || filePath.isEmpty) &&
          (bytes == null || bytes.isEmpty)) {
        messenger?.showSnackBar(const SnackBar(content: Text('未能读取所选文件')));
        return;
      }

      final preview = await ref
          .read(dataBackupControllerProvider.notifier)
          .inspectArchive(filePath: filePath, bytes: bytes);
      if (!mounted) return;
      await _showImportPreviewSheet(preview);
    } on FormatException catch (e) {
      if (!mounted) return;
      messenger?.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      messenger?.showSnackBar(SnackBar(content: Text('读取备份失败：$e')));
    }
  }

  Future<void> _showImportPreviewSheet(BackupPreview preview) async {
    final selection = await showModalBottomSheet<BackupImportSelection>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ImportPreviewSheet(preview: preview),
    );
    if (selection == null || !mounted) return;

    final result = await ref
        .read(dataBackupControllerProvider.notifier)
        .importBackup(preview, selection);
    if (!mounted) return;

    setState(() {
      _pendingSelectionInitialized = false;
    });

    final parts = <String>[];
    if (result.bookSourcesMerged > 0) {
      parts.add('书源 ${result.bookSourcesMerged} 项');
    }
    if (result.credentialsImported > 0) {
      parts.add('凭据 ${result.credentialsImported} 个');
    }
    if (result.discoverRestored) {
      parts.add('荐书源配置');
    }
    final annTotal = result.annotationsAdded + result.annotationsUpdated;
    if (annTotal > 0) {
      parts.add('划线 $annTotal 条');
    }
    if (result.bundledBooksImported > 0) {
      parts.add('导入书籍实体 ${result.bundledBooksImported} 本');
    }
    if (result.readingPositionsRestored > 0) {
      parts.add('恢复进度 ${result.readingPositionsRestored} 本');
    }
    if (result.pendingDownloadsQueued > 0) {
      parts.add('待恢复下载 ${result.pendingDownloadsQueued} 本');
    }
    final msg = parts.isEmpty
        ? '导入完成（本地数据已是最新，无新增内容）'
        : '导入完成：${parts.join(' · ')}';
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _downloadSelected() async {
    if (_selectedPendingIds.isEmpty) return;
    final res = await ref
        .read(dataBackupControllerProvider.notifier)
        .downloadPendingBooks(Set<String>.of(_selectedPendingIds));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          res.failed == 0
              ? '已成功恢复下载 ${res.succeeded} 本书'
              : '恢复下载完成：成功 ${res.succeeded} 本，失败 ${res.failed} 本',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(dataBackupControllerProvider);
    final bsState = ref.watch(bookSourceControllerProvider);
    final overview = state.overview;

    _syncPendingSelection(state.pendingBooks);

    return Scaffold(
      key: const Key('data_backup_page'),
      appBar: AppBar(title: const Text('数据备份与迁移')),
      body: EchoAmbientBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            EchoMetrics.pagePadding,
            EchoMetrics.space2,
            EchoMetrics.pagePadding,
            EchoMetrics.space5,
          ),
          children: [
            // 1. 本机数据概览
            const EchoSectionHeader(title: '本机数据概览'),
            const SizedBox(height: 10),
            Container(
              decoration: echoElevatedCardDecoration(context, radius: 16),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: state.isLoadingOverview && overview.totalBooks == 0
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _OverviewStat(
                              label: '书架书籍',
                              value: '${overview.totalBooks} 本',
                              sub:
                                  '书源 ${overview.remoteBooks} · 本地 ${overview.localBooks}',
                            ),
                            _OverviewStat(
                              label: '划线笔记',
                              value: '${overview.totalAnnotations} 条',
                              sub: '${overview.annotationBooks} 本书',
                            ),
                            _OverviewStat(
                              label: '自定义书源',
                              value:
                                  '${overview.customBookSources + overview.subscriptions} 项',
                              sub: '已存凭据 ${overview.savedCredentials} 个',
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: EchoMetrics.space3),

            // 2. 导出数据备份
            const EchoSectionHeader(title: '导出数据备份'),
            const SizedBox(height: 10),
            EchoGroupedCard(
              children: [
                SwitchListTile(
                  key: const Key('backup_export_sources_switch'),
                  title: const Text('在线书源配置'),
                  subtitle: Text(
                    '包含订阅、自定义书源、域名与代理设置',
                    style: textTheme.bodySmall?.copyWith(fontSize: 12.5),
                  ),
                  value: _includeBookSources,
                  onChanged: (v) => setState(() {
                    _includeBookSources = v;
                    if (!v) _includeCredentials = false;
                  }),
                ),
                if (_includeBookSources)
                  SwitchListTile(
                    key: const Key('backup_include_credentials_switch'),
                    title: const Text('包含书源登录凭据'),
                    subtitle: Text(
                      '含 Cookie / 账号密码等敏感信息，仅限个人换机时开启并妥善保管',
                      style: textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        color: _includeCredentials
                            ? tokens.warning
                            : tokens.textSecondary,
                      ),
                    ),
                    value: _includeCredentials,
                    onChanged: (v) => setState(() => _includeCredentials = v),
                  ),
                SwitchListTile(
                  key: const Key('backup_export_discover_switch'),
                  title: const Text('荐书源与动态规则'),
                  subtitle: Text(
                    '包含荐书远程规则地址、开关与缓存规则',
                    style: textTheme.bodySmall?.copyWith(fontSize: 12.5),
                  ),
                  value: _includeDiscover,
                  onChanged: (v) => setState(() => _includeDiscover = v),
                ),
                SwitchListTile(
                  key: const Key('backup_export_annotations_switch'),
                  title: const Text('阅读划线与笔记'),
                  subtitle: Text(
                    '按书籍源文件哈希存储，跨设备自动对齐原书',
                    style: textTheme.bodySmall?.copyWith(fontSize: 12.5),
                  ),
                  value: _includeAnnotations,
                  onChanged: (v) => setState(() => _includeAnnotations = v),
                ),
                SwitchListTile(
                  key: const Key('backup_export_positions_switch'),
                  title: const Text('阅读进度'),
                  subtitle: Text(
                    '按源文件哈希记录章节与偏移，新机恢复书籍后自动续读',
                    style: textTheme.bodySmall?.copyWith(fontSize: 12.5),
                  ),
                  value: _includeReadingPositions,
                  onChanged: (v) =>
                      setState(() => _includeReadingPositions = v),
                ),
              ],
            ),
            const SizedBox(height: 12),
            EchoGroupedCard(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '书籍实体打包方式',
                        style: textTheme.titleSmall?.copyWith(
                          color: tokens.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '未打包的书源书籍仍会保存「来源 + 书籍 ID」，导入后可重新下载。',
                        style: textTheme.bodySmall?.copyWith(
                          fontSize: 12.5,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                RadioGroup<BackupBookEntityMode>(
                  groupValue: _entityMode,
                  onChanged: (v) {
                    if (v != null) setState(() => _entityMode = v);
                  },
                  child: Column(
                    children: [
                      RadioListTile<BackupBookEntityMode>(
                        key: const Key('backup_entity_none'),
                        value: BackupBookEntityMode.none,
                        title: const Text('不打包实体文件（轻量清单）'),
                        subtitle: Text(
                          '仅保留书源书下载清单，体积最小',
                          style: textTheme.bodySmall?.copyWith(fontSize: 12.5),
                        ),
                      ),
                      RadioListTile<BackupBookEntityMode>(
                        key: const Key('backup_entity_local'),
                        value: BackupBookEntityMode.localOnly,
                        title: Text(
                          '仅打包本地导入书（${overview.localBooks} 本 · 约 ${formatBytes(overview.localBooksBytes)}）',
                        ),
                        subtitle: Text(
                          '书源书走清单重下，本地无书源电子书一并带走',
                          style: textTheme.bodySmall?.copyWith(fontSize: 12.5),
                        ),
                      ),
                      RadioListTile<BackupBookEntityMode>(
                        key: const Key('backup_entity_all'),
                        value: BackupBookEntityMode.all,
                        title: Text(
                          '打包全部书籍实体（${overview.totalBooks} 本 · 约 ${formatBytes(overview.allBooksBytes)}）',
                        ),
                        subtitle: Text(
                          '包含书源下载书与本地导入书，导入即读无需重下',
                          style: textTheme.bodySmall?.copyWith(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            EchoPrimaryButton(
              key: const Key('backup_export_button'),
              icon: Icons.upload_file_outlined,
              label: '生成备份包并分享 (.zip)',
              busy: state.isExporting,
              onPressed: state.isImporting ? null : _exportBackup,
            ),
            const SizedBox(height: EchoMetrics.space3),

            // 3. 导入数据备份
            const EchoSectionHeader(title: '导入数据备份'),
            const SizedBox(height: 10),
            EchoGroupedCard(
              children: [
                ListTile(
                  key: const Key('backup_import_button'),
                  leading: Icon(
                    Icons.download_for_offline_outlined,
                    size: 21,
                    color: tokens.textPrimary,
                  ),
                  title: const Text('选择备份包 (.zip) 导入'),
                  subtitle: Text(
                    '导入前展示内容预览与模块勾选，采用安全合并策略不覆盖本地独有数据',
                    style: textTheme.bodySmall?.copyWith(fontSize: 12.5),
                  ),
                  trailing: state.isImporting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          Icons.chevron_right_rounded,
                          color: tokens.textDisabled,
                        ),
                  onTap: (state.isExporting || state.isImporting)
                      ? null
                      : _pickAndInspectBackup,
                ),
              ],
            ),

            // 4. 待恢复下载书单
            if (state.pendingBooks.isNotEmpty) ...[
              const SizedBox(height: EchoMetrics.space3),
              Row(
                children: [
                  Expanded(
                    child: EchoSectionHeader(
                      title: '待恢复下载书单（${state.pendingBooks.length}）',
                    ),
                  ),
                  TextButton(
                    onPressed: state.isBatchDownloading
                        ? null
                        : () {
                            setState(() {
                              if (_selectedPendingIds.length ==
                                  state.pendingBooks.length) {
                                _selectedPendingIds.clear();
                              } else {
                                _selectedPendingIds.addAll(
                                  state.pendingBooks.map((e) => e.id),
                                );
                              }
                            });
                          },
                    child: Text(
                      _selectedPendingIds.length == state.pendingBooks.length
                          ? '取消全选'
                          : '全选',
                    ),
                  ),
                  TextButton(
                    onPressed: state.isBatchDownloading
                        ? null
                        : () => ref
                              .read(dataBackupControllerProvider.notifier)
                              .clearPendingBooks(),
                    child: const Text('清空'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              EchoGroupedCard(
                children: [
                  for (final item in state.pendingBooks)
                    _PendingRestoreTile(
                      item: item,
                      source: bsState.sourceById(item.provider),
                      selected: _selectedPendingIds.contains(item.id),
                      isDownloading: state.activeDownloadId == item.id,
                      progress: state.activeDownloadId == item.id
                          ? state.activeDownloadProgress
                          : 0,
                      disabled: state.isBatchDownloading,
                      onToggle: (checked) {
                        setState(() {
                          if (checked) {
                            _selectedPendingIds.add(item.id);
                          } else {
                            _selectedPendingIds.remove(item.id);
                          }
                        });
                      },
                      onGoLogin: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                BookSourceDetailPage(sourceId: item.provider),
                          ),
                        );
                        if (mounted) {
                          unawaited(
                            ref
                                .read(dataBackupControllerProvider.notifier)
                                .refresh(),
                          );
                        }
                      },
                      onRemove: () => ref
                          .read(dataBackupControllerProvider.notifier)
                          .removePendingBook(item.id),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (state.isBatchDownloading)
                EchoSecondaryButton(
                  key: const Key('backup_stop_download_button'),
                  icon: Icons.stop_circle_outlined,
                  label: '停止批量下载',
                  onPressed: () => ref
                      .read(dataBackupControllerProvider.notifier)
                      .cancelBatchDownload(),
                )
              else
                EchoPrimaryButton(
                  key: const Key('backup_start_download_button'),
                  icon: Icons.cloud_download_outlined,
                  label: '下载所选书籍 (${_selectedPendingIds.length})',
                  onPressed: _selectedPendingIds.isEmpty
                      ? null
                      : _downloadSelected,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OverviewStat extends StatelessWidget {
  const _OverviewStat({
    required this.label,
    required this.value,
    required this.sub,
  });

  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: textTheme.labelSmall?.copyWith(color: tokens.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: textTheme.titleMedium?.copyWith(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              fontSize: 11,
              color: tokens.textDisabled,
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingRestoreTile extends StatelessWidget {
  const _PendingRestoreTile({
    required this.item,
    required this.source,
    required this.selected,
    required this.isDownloading,
    required this.progress,
    required this.disabled,
    required this.onToggle,
    required this.onGoLogin,
    required this.onRemove,
  });

  final PendingRestoreBook item;
  final ResolvedBookSource? source;
  final bool selected;
  final bool isDownloading;
  final int progress;
  final bool disabled;
  final ValueChanged<bool> onToggle;
  final VoidCallback onGoLogin;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    final needsLogin =
        source != null && source!.requiresAuthForDownload && !source!.hasCredentials;
    final missingSource = source == null;
    final disabledSource = source != null && !source!.isEnabled;

    String statusLine;
    Color statusColor = tokens.textSecondary;
    if (isDownloading) {
      statusLine = progress > 0 ? '正在下载 $progress%…' : '正在连接书源下载…';
      statusColor = tokens.primary;
    } else if (item.status == PendingRestoreStatus.failed &&
        item.lastError.isNotEmpty) {
      statusLine = item.lastError;
      statusColor = tokens.error;
    } else if (missingSource) {
      statusLine = '未安装书源「${item.provider}」';
      statusColor = tokens.warning;
    } else if (disabledSource) {
      statusLine = '书源「${source!.name}」已停用';
      statusColor = tokens.warning;
    } else if (needsLogin) {
      statusLine = '需先登录「${source!.name}」书源后才可下载';
      statusColor = tokens.warning;
    } else {
      final posText = item.readingPosition != null ? ' · 含阅读进度' : '';
      statusLine =
          '${source?.name ?? item.provider} · ${item.format.toUpperCase()}$posText';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Column(
        children: [
          Row(
            children: [
              Checkbox(
                value: selected,
                onChanged: disabled ? null : (v) => onToggle(v ?? false),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusLine,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (needsLogin && !isDownloading)
                TextButton(
                  key: Key('pending_login_${item.providerBookId}'),
                  onPressed: disabled ? null : onGoLogin,
                  child: const Text('去登录'),
                ),
              IconButton(
                tooltip: '移除',
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: tokens.textDisabled,
                ),
                onPressed: disabled ? null : onRemove,
              ),
            ],
          ),
          if (isDownloading)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: LinearProgressIndicator(
                value: progress > 0 ? progress / 100.0 : null,
                minHeight: 3,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}

class _ImportPreviewSheet extends StatefulWidget {
  const _ImportPreviewSheet({required this.preview});

  final BackupPreview preview;

  @override
  State<_ImportPreviewSheet> createState() => _ImportPreviewSheetState();
}

class _ImportPreviewSheetState extends State<_ImportPreviewSheet> {
  late bool _bookSources;
  late bool _credentials;
  late bool _discover;
  late bool _annotations;
  late bool _readingPositions;
  late bool _bundledBooks;
  late bool _enqueueRemoteBooks;

  @override
  void initState() {
    super.initState();
    final p = widget.preview;
    _bookSources = p.hasBookSources;
    _credentials = p.credentialsCount > 0;
    _discover = p.hasDiscover;
    _annotations = p.annotationsCount > 0;
    _readingPositions = p.readingPositionsCount > 0;
    _bundledBooks = p.bundledNewBooksCount > 0;
    _enqueueRemoteBooks = p.remoteRestorableNewBooksCount > 0;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    final p = widget.preview;

    return SafeArea(
      key: const Key('backup_import_preview_sheet'),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          EchoMetrics.pagePadding,
          10,
          EchoMetrics.pagePadding,
          EchoMetrics.space3 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const EchoSheetDragHandle(),
              const SizedBox(height: 12),
              Text(
                '备份包内容预览',
                style: textTheme.titleLarge?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '体积 ${formatBytes(p.archiveSizeBytes)} · 采用安全合并策略，不覆盖本地独有数据',
                style: textTheme.bodySmall?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              if (p.hasBookSources)
                CheckboxListTile(
                  value: _bookSources,
                  onChanged: (v) => setState(() {
                    _bookSources = v ?? false;
                    if (!_bookSources) _credentials = false;
                  }),
                  title: const Text('在线书源配置'),
                  subtitle: Text(
                    '自定义 ${p.customSourcesCount} · 订阅 ${p.subscriptionsCount} · 覆盖设置 ${p.overlaysCount}',
                  ),
                ),
              if (p.credentialsCount > 0)
                CheckboxListTile(
                  value: _credentials,
                  onChanged: _bookSources
                      ? (v) => setState(() => _credentials = v ?? false)
                      : null,
                  title: Text('书源登录凭据（${p.credentialsCount} 个）'),
                  subtitle: Text(
                    '仅在本地无凭据或备份更新时写入',
                    style: TextStyle(color: tokens.warning),
                  ),
                ),
              if (p.hasDiscover)
                CheckboxListTile(
                  value: _discover,
                  onChanged: (v) => setState(() => _discover = v ?? false),
                  title: const Text('荐书源与动态规则'),
                  subtitle: const Text('合并禁用列表与远程规则配置'),
                ),
              if (p.annotationsCount > 0)
                CheckboxListTile(
                  value: _annotations,
                  onChanged: (v) => setState(() => _annotations = v ?? false),
                  title: Text(
                    '划线与笔记（${p.annotationsCount} 条 / ${p.annotationBooksCount} 本书）',
                  ),
                  subtitle: const Text('按 ID 去重合并，冲突保留较新修改'),
                ),
              if (p.readingPositionsCount > 0)
                CheckboxListTile(
                  value: _readingPositions,
                  onChanged: (v) =>
                      setState(() => _readingPositions = v ?? false),
                  title: Text('阅读进度（${p.readingPositionsCount} 本）'),
                  subtitle: const Text('恢复到已存在或后续下载完成的书籍'),
                ),
              if (p.bundledNewBooksCount > 0)
                CheckboxListTile(
                  value: _bundledBooks,
                  onChanged: (v) => setState(() => _bundledBooks = v ?? false),
                  title: Text('导入打包的书籍实体（${p.bundledNewBooksCount} 本新增）'),
                  subtitle: p.alreadyOnShelfCount > 0
                      ? Text('另有 ${p.alreadyOnShelfCount} 本已在书架，将自动跳过')
                      : null,
                ),
              if (p.remoteRestorableNewBooksCount > 0)
                CheckboxListTile(
                  value: _enqueueRemoteBooks,
                  onChanged: (v) =>
                      setState(() => _enqueueRemoteBooks = v ?? false),
                  title: Text(
                    '将书源书加入待恢复下载清单（${p.remoteRestorableNewBooksCount} 本）',
                  ),
                  subtitle: const Text('导入后可勾选逐本或批量下载恢复'),
                ),
              if (p.alreadyOnShelfCount > 0 && p.bundledNewBooksCount == 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Text(
                    '${p.alreadyOnShelfCount} 本书已在书架中，将自动跳过不重复导入',
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              if (p.localUnbundledCount > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Text(
                    '注：另有 ${p.localUnbundledCount} 本本地导入书未包含实体文件（其划线仍会按文件哈希保留，重导原文件即可恢复）。',
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              EchoPrimaryButton(
                key: const Key('backup_confirm_import_button'),
                label: '确认安全合并导入',
                onPressed: () {
                  Navigator.of(context).pop(
                    BackupImportSelection(
                      bookSources: _bookSources,
                      credentials: _bookSources && _credentials,
                      discover: _discover,
                      annotations: _annotations,
                      readingPositions: _readingPositions,
                      bundledBooks: _bundledBooks,
                      enqueueRemoteBooks: _enqueueRemoteBooks,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
