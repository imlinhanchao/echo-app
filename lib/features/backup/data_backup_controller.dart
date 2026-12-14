import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/api/models.dart';
import '../../core/backup/backup_models.dart';
import '../../core/backup/data_backup_service.dart';
import '../../core/backup/pending_restore_store.dart';
import '../../core/book_sources/book_source_manager.dart';
import '../../core/books/local_library_store.dart';
import '../../core/discover/discover_repository.dart';
import '../../core/notes/reading_annotation_store.dart';
import '../../core/reader/reading_store.dart';
import '../../core/settings/standalone_config_store.dart';
import '../discover/discover_controller.dart';
import '../library/library_controller.dart';

final Provider<PendingRestoreStore> pendingRestoreStoreProvider =
    Provider<PendingRestoreStore>((ref) => PersistentPendingRestoreStore());

final Provider<DataBackupService> dataBackupServiceProvider =
    Provider<DataBackupService>((ref) {
      return DataBackupService(
        libraryStore: ref.watch(localLibraryStoreProvider),
        annotationStore: ref.watch(readingAnnotationStoreProvider),
        readingStore: ref.watch(readingStoreProvider),
        bookSourceManager: ref.watch(bookSourceControllerProvider.notifier),
        discoverConfigStore: ref.watch(discoverConfigStoreProvider),
        readConfig: () => ref.read(standaloneConfigProvider),
        applyDiscoverConfig: ({configUrl, sourceId, disabledSourceIds}) => ref
            .read(standaloneConfigProvider.notifier)
            .applyDiscoverBackup(
              configUrl: configUrl,
              sourceId: sourceId,
              disabledSourceIds: disabledSourceIds,
            ),
        pendingRestoreStore: ref.watch(pendingRestoreStoreProvider),
      );
    });

@immutable
class DataBackupState {
  const DataBackupState({
    this.overview = const LocalBackupOverview(),
    this.pendingBooks = const <PendingRestoreBook>[],
    this.isLoadingOverview = false,
    this.isExporting = false,
    this.isImporting = false,
    this.isBatchDownloading = false,
    this.activeDownloadId,
    this.activeDownloadProgress = 0,
    this.error,
  });

  final LocalBackupOverview overview;
  final List<PendingRestoreBook> pendingBooks;
  final bool isLoadingOverview;
  final bool isExporting;
  final bool isImporting;
  final bool isBatchDownloading;
  final String? activeDownloadId;
  final int activeDownloadProgress;
  final String? error;

  DataBackupState copyWith({
    LocalBackupOverview? overview,
    List<PendingRestoreBook>? pendingBooks,
    bool? isLoadingOverview,
    bool? isExporting,
    bool? isImporting,
    bool? isBatchDownloading,
    String? activeDownloadId,
    bool clearActiveDownload = false,
    int? activeDownloadProgress,
    String? error,
    bool clearError = false,
  }) {
    return DataBackupState(
      overview: overview ?? this.overview,
      pendingBooks: pendingBooks ?? this.pendingBooks,
      isLoadingOverview: isLoadingOverview ?? this.isLoadingOverview,
      isExporting: isExporting ?? this.isExporting,
      isImporting: isImporting ?? this.isImporting,
      isBatchDownloading: isBatchDownloading ?? this.isBatchDownloading,
      activeDownloadId: clearActiveDownload
          ? null
          : (activeDownloadId ?? this.activeDownloadId),
      activeDownloadProgress: activeDownloadProgress ?? this.activeDownloadProgress,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// 数据导出/导入与待恢复书源书籍下载控制器。
class DataBackupController extends StateNotifier<DataBackupState> {
  DataBackupController({
    required DataBackupService service,
    required PendingRestoreStore pendingStore,
    required LocalLibraryStore libraryStore,
    required ReadingStore readingStore,
    required BookSourceManager bookSourceManager,
    VoidCallback? onLibraryChanged,
    VoidCallback? onDiscoverChanged,
    ValueChanged<List<String>>? onAnnotationsChanged,
    Future<Directory> Function()? tempDirProvider,
  }) : _service = service,
       _pendingStore = pendingStore,
       _libraryStore = libraryStore,
       _readingStore = readingStore,
       _bookSourceManager = bookSourceManager,
       _onLibraryChanged = onLibraryChanged,
       _onDiscoverChanged = onDiscoverChanged,
       _onAnnotationsChanged = onAnnotationsChanged,
       _tempDirProvider = tempDirProvider ?? getTemporaryDirectory,
       super(const DataBackupState());

  final DataBackupService _service;
  final PendingRestoreStore _pendingStore;
  final LocalLibraryStore _libraryStore;
  final ReadingStore _readingStore;
  final BookSourceManager _bookSourceManager;
  final VoidCallback? _onLibraryChanged;
  final VoidCallback? _onDiscoverChanged;
  final ValueChanged<List<String>>? _onAnnotationsChanged;
  final Future<Directory> Function() _tempDirProvider;

  CancelToken? _activeCancelToken;
  bool _cancelBatchRequested = false;

  /// 加载本机备份概览与待恢复下载书单，并自动剔除已存在于书架的条目。
  Future<void> refresh() async {
    state = state.copyWith(isLoadingOverview: true, clearError: true);
    try {
      final overview = await _service.inspectLocalOverview();
      var pending = await _pendingStore.readAll();
      final shelfBooks = await _libraryStore.listBooks();

      final shelfHashes = <String>{
        for (final b in shelfBooks)
          if (b.fileHash.isNotEmpty) b.fileHash,
      };
      final shelfRemoteKeys = <String>{
        for (final b in shelfBooks)
          if (b.provider.isNotEmpty &&
              b.provider != 'local' &&
              b.providerBookId.isNotEmpty)
            '${b.provider}::${b.providerBookId}',
      };

      final filtered = pending
          .where((item) {
            final hashHit =
                item.fileHash.isNotEmpty && shelfHashes.contains(item.fileHash);
            final remoteHit = shelfRemoteKeys.contains(
              '${item.provider}::${item.providerBookId}',
            );
            return !hashHit && !remoteHit;
          })
          .map(
            (item) => item.status == PendingRestoreStatus.downloading &&
                    state.activeDownloadId != item.id
                ? item.copyWith(status: PendingRestoreStatus.pending)
                : item,
          )
          .toList(growable: false);

      if (filtered.length != pending.length ||
          !listEquals(filtered, pending)) {
        await _pendingStore.writeAll(filtered);
        pending = filtered;
      }

      if (!mounted) return;
      state = state.copyWith(
        overview: overview,
        pendingBooks: pending,
        isLoadingOverview: false,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoadingOverview: false,
        error: e.toString(),
      );
    }
  }

  /// 执行导出 `.zip` 备份包。
  Future<BackupExportResult> exportBackup(BackupExportOptions options) async {
    state = state.copyWith(isExporting: true, clearError: true);
    try {
      final result = await _service.exportBackup(options);
      if (mounted) {
        state = state.copyWith(isExporting: false);
      }
      return result;
    } catch (e) {
      if (mounted) {
        state = state.copyWith(isExporting: false, error: e.toString());
      }
      rethrow;
    }
  }

  /// 解析备份 `.zip` 生成导入前预览。
  Future<BackupPreview> inspectArchive({String? filePath, Uint8List? bytes}) {
    return _service.inspectBackupArchive(filePath: filePath, bytes: bytes);
  }

  /// 执行安全合并导入并刷新相关控制器状态。
  Future<BackupImportResult> importBackup(
    BackupPreview preview,
    BackupImportSelection selection,
  ) async {
    state = state.copyWith(isImporting: true, clearError: true);
    try {
      final result = await _service.importBackup(preview, selection);
      if (result.touchedAnnotationHashes.isNotEmpty) {
        _onAnnotationsChanged?.call(result.touchedAnnotationHashes);
      }
      if (result.bundledBooksImported > 0) {
        _onLibraryChanged?.call();
      }
      if (result.discoverRestored) {
        _onDiscoverChanged?.call();
      }
      await refresh();
      if (mounted) {
        state = state.copyWith(isImporting: false);
      }
      return result;
    } catch (e) {
      if (mounted) {
        state = state.copyWith(isImporting: false, error: e.toString());
      }
      rethrow;
    }
  }

  /// 逐本串行下载选中的待恢复书源书籍，下载成功后自动恢复阅读进度并移出清单。
  Future<({int succeeded, int failed})> downloadPendingBooks(
    Set<String> itemIds,
  ) async {
    if (state.isBatchDownloading || itemIds.isEmpty) {
      return (succeeded: 0, failed: 0);
    }

    _cancelBatchRequested = false;
    state = state.copyWith(isBatchDownloading: true, clearError: true);
    var succeeded = 0;
    var failed = 0;

    try {
      await _bookSourceManager.ensureLoaded();
      final initialList = await _pendingStore.readAll();
      final targetIds = initialList
          .where((e) => itemIds.contains(e.id))
          .map((e) => e.id)
          .toList(growable: false);

      for (final itemId in targetIds) {
        if (_cancelBatchRequested || !mounted) break;

        var currentList = List<PendingRestoreBook>.of(
          await _pendingStore.readAll(),
        );
        final idx = currentList.indexWhere((e) => e.id == itemId);
        if (idx < 0) continue;
        final item = currentList[idx];

        final src = _bookSourceManager.currentState.sourceById(item.provider);
        String? preflightError;
        if (src == null) {
          preflightError = '未找到书源「${item.provider}」，请先在书源管理中导入或恢复该书源';
        } else if (!src.isEnabled) {
          preflightError = '书源「${src.name}」未启用，请先启用后再下载';
        } else if (src.requiresAuthForDownload && !src.hasCredentials) {
          preflightError = '书源「${src.name}」需要先登录账号才能下载';
        }

        if (preflightError != null) {
          currentList[idx] = item.copyWith(
            status: PendingRestoreStatus.failed,
            lastError: preflightError,
          );
          await _pendingStore.writeAll(currentList);
          if (mounted) state = state.copyWith(pendingBooks: currentList);
          failed++;
          continue;
        }

        currentList[idx] = item.copyWith(
          status: PendingRestoreStatus.downloading,
          lastError: '',
        );
        await _pendingStore.writeAll(currentList);
        if (mounted) {
          state = state.copyWith(
            pendingBooks: currentList,
            activeDownloadId: item.id,
            activeDownloadProgress: 0,
          );
        }

        final cancelToken = CancelToken();
        _activeCancelToken = cancelToken;
        File? tmpFile;

        try {
          final tmpDir = await _tempDirProvider();
          final safeExt = item.format == 'txt' ? 'txt' : 'epub';
          final safeStamp = DateTime.now().microsecondsSinceEpoch;
          tmpFile = File(p.join(tmpDir.path, 'echo_restore_$safeStamp.$safeExt'));

          final meta = SearchBook(
            provider: item.provider,
            ref: item.providerBookId,
            title: item.title,
            authors: item.authors,
            format: safeExt,
          );
          final downloaded = await _bookSourceManager.downloadBook(
            providerId: item.provider,
            ref: item.providerBookId,
            savePath: tmpFile.path,
            meta: meta,
            cancelToken: cancelToken,
            onProgress: (received, total) {
              if (!mounted || total <= 0) return;
              final pct = ((received / total) * 100).round().clamp(1, 99);
              state = state.copyWith(activeDownloadProgress: pct);
            },
          );

          final resolvedExt = downloaded.format.isNotEmpty
              ? downloaded.format
              : safeExt;
          final filename = downloaded.filename.isNotEmpty
              ? downloaded.filename
              : '${item.title}.$resolvedExt';

          final imported = await _libraryStore.importFile(
            tmpFile,
            filenameOverride: filename,
            provider: item.provider,
            providerBookId: item.providerBookId,
            titleOverride: item.title,
            authorsOverride: item.authors,
          );

          final savedPos = item.readingPosition;
          if (savedPos != null) {
            await _readingStore.write(
              ReadingPosition(
                bookId: imported.id,
                chapterIndex: savedPos.chapterIndex,
                charOffset: savedPos.charOffset,
                updatedAt: savedPos.updatedAt,
              ),
            );
          }

          currentList = List<PendingRestoreBook>.of(await _pendingStore.readAll())
            ..removeWhere((e) => e.id == item.id);
          await _pendingStore.writeAll(currentList);
          _onLibraryChanged?.call();
          if (mounted) {
            state = state.copyWith(
              pendingBooks: currentList,
              clearActiveDownload: true,
              activeDownloadProgress: 0,
            );
          }
          succeeded++;
        } catch (e) {
          final isCancelled =
              _cancelBatchRequested ||
              (e is ApiException && e.code == 'CANCELLED');
          final errMsg = isCancelled
              ? '已暂停下载'
              : (e is ApiException ? e.message : e.toString());
          currentList = List<PendingRestoreBook>.of(await _pendingStore.readAll());
          final failIdx = currentList.indexWhere((e) => e.id == item.id);
          if (failIdx >= 0) {
            currentList[failIdx] = currentList[failIdx].copyWith(
              status: isCancelled
                  ? PendingRestoreStatus.pending
                  : PendingRestoreStatus.failed,
              lastError: isCancelled ? '' : errMsg,
            );
            await _pendingStore.writeAll(currentList);
            if (mounted) {
              state = state.copyWith(
                pendingBooks: currentList,
                clearActiveDownload: true,
                activeDownloadProgress: 0,
              );
            }
          }
          if (!isCancelled) failed++;
        } finally {
          _activeCancelToken = null;
          if (tmpFile != null) {
            try {
              if (await tmpFile.exists()) {
                await tmpFile.delete();
              }
            } catch (_) {}
          }
        }
      }
    } finally {
      _activeCancelToken = null;
      _cancelBatchRequested = false;
      if (mounted) {
        final overview = await _service.inspectLocalOverview();
        if (mounted) {
          state = state.copyWith(
            overview: overview,
            isBatchDownloading: false,
            clearActiveDownload: true,
            activeDownloadProgress: 0,
          );
        }
      }
    }

    return (succeeded: succeeded, failed: failed);
  }

  /// 停止当前正在执行的批量恢复下载。
  void cancelBatchDownload() {
    _cancelBatchRequested = true;
    _activeCancelToken?.cancel('user_cancelled');
  }

  Future<void> removePendingBook(String id) async {
    final next = state.pendingBooks
        .where((item) => item.id != id)
        .toList(growable: false);
    await _pendingStore.writeAll(next);
    if (!mounted) return;
    state = state.copyWith(pendingBooks: next);
  }

  Future<void> clearPendingBooks() async {
    await _pendingStore.clear();
    if (!mounted) return;
    state = state.copyWith(pendingBooks: const <PendingRestoreBook>[]);
  }
}

final StateNotifierProvider<DataBackupController, DataBackupState>
dataBackupControllerProvider =
    StateNotifierProvider<DataBackupController, DataBackupState>((ref) {
      return DataBackupController(
        service: ref.watch(dataBackupServiceProvider),
        pendingStore: ref.watch(pendingRestoreStoreProvider),
        libraryStore: ref.watch(localLibraryStoreProvider),
        readingStore: ref.watch(readingStoreProvider),
        bookSourceManager: ref.watch(bookSourceControllerProvider.notifier),
        onLibraryChanged: () =>
            ref.read(libraryControllerProvider.notifier).refresh(),
        onDiscoverChanged: () => ref
            .read(discoverControllerProvider.notifier)
            .ensureConfigLoaded(force: true),
        onAnnotationsChanged: (hashes) {
          for (final hash in hashes) {
            ref.invalidate(bookAnnotationsProvider(hash));
          }
        },
      );
    });
