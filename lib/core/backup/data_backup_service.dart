import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../api/models.dart';
import '../book_sources/book_source_manager.dart';
import '../books/book_file_hash.dart';
import '../books/local_library_store.dart';
import '../discover/discover_config.dart';
import '../discover/discover_config_store.dart';
import '../notes/reading_annotation_store.dart';
import '../reader/reading_store.dart';
import '../settings/standalone_config_store.dart';
import 'backup_models.dart';
import 'pending_restore_store.dart';

/// 校验压缩包内书籍实体路径格式（仅允许 `books/<64位hex>.(epub|txt)`，防 Zip Slip）。
bool isSafeBundledBookPath(String path) =>
    RegExp(r'^books/[0-9a-f]{64}\.(epub|txt)$').hasMatch(path);

/// 数据备份导出与安全合并导入服务。
class DataBackupService {
  DataBackupService({
    required LocalLibraryStore libraryStore,
    required ReadingAnnotationStore annotationStore,
    required ReadingStore readingStore,
    required BookSourceManager bookSourceManager,
    required DiscoverConfigStore discoverConfigStore,
    required StandaloneConfig Function() readConfig,
    required Future<void> Function({
      String? configUrl,
      String? sourceId,
      List<String>? disabledSourceIds,
    })
    applyDiscoverConfig,
    required PendingRestoreStore pendingRestoreStore,
    Directory? exportDirOverride,
    DateTime Function()? now,
  }) : _libraryStore = libraryStore,
       _annotationStore = annotationStore,
       _readingStore = readingStore,
       _bookSourceManager = bookSourceManager,
       _discoverConfigStore = discoverConfigStore,
       _readConfig = readConfig,
       _applyDiscoverConfig = applyDiscoverConfig,
       _pendingRestoreStore = pendingRestoreStore,
       _exportDirOverride = exportDirOverride,
       _now = now ?? (() => DateTime.now().toUtc());

  final LocalLibraryStore _libraryStore;
  final ReadingAnnotationStore _annotationStore;
  final ReadingStore _readingStore;
  final BookSourceManager _bookSourceManager;
  final DiscoverConfigStore _discoverConfigStore;
  final StandaloneConfig Function() _readConfig;
  final Future<void> Function({
    String? configUrl,
    String? sourceId,
    List<String>? disabledSourceIds,
  })
  _applyDiscoverConfig;
  final PendingRestoreStore _pendingRestoreStore;
  final Directory? _exportDirOverride;
  final DateTime Function() _now;

  static bool _isLocalBook(LibraryBook book) =>
      book.provider.trim().isEmpty ||
      book.provider.trim() == 'local' ||
      book.providerBookId.trim().isEmpty;

  static String _remoteIdentityKey(String provider, String providerBookId) =>
      '${provider.trim()}::${providerBookId.trim()}';

  Future<Directory> _resolveExportDir() async {
    if (_exportDirOverride != null) {
      if (!await _exportDirOverride.exists()) {
        await _exportDirOverride.create(recursive: true);
      }
      return _exportDirOverride;
    }
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'echo_backups'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 统计本机可导出数据概览。
  Future<LocalBackupOverview> inspectLocalOverview() async {
    await _bookSourceManager.ensureLoaded();
    final bsBackup = await _bookSourceManager.exportBackupData(
      includeCredentials: true,
    );
    final books = await _libraryStore.listBooks();
    final allAnnotations = await _annotationStore.exportAll();

    var remoteBooks = 0;
    var localBooks = 0;
    var localBytes = 0;
    var allBytes = 0;
    var positionCount = 0;

    for (final book in books) {
      allBytes += book.sizeBytes;
      if (_isLocalBook(book)) {
        localBooks++;
        localBytes += book.sizeBytes;
      } else {
        remoteBooks++;
      }
      if (BookFileHash.isValid(book.fileHash)) {
        final pos = await _readingStore.read(book.id);
        if (pos != null) positionCount++;
      }
    }

    var totalAnnotations = 0;
    for (final list in allAnnotations.values) {
      totalAnnotations += list.length;
    }

    return LocalBackupOverview(
      totalBooks: books.length,
      remoteBooks: remoteBooks,
      localBooks: localBooks,
      localBooksBytes: localBytes,
      allBooksBytes: allBytes,
      annotationBooks: allAnnotations.length,
      totalAnnotations: totalAnnotations,
      readingPositions: positionCount,
      customBookSources: bsBackup.registry.localSources.length,
      subscriptions: bsBackup.registry.subscriptions.length,
      savedCredentials: bsBackup.credentials.length,
    );
  }

  /// 打包导出 `.zip` 备份包并返回文件路径与统计。
  Future<BackupExportResult> exportBackup(BackupExportOptions options) async {
    final now = _now().toUtc();
    final archive = Archive();

    BookSourceBackupData? bookSourcesData;
    if (options.includeBookSources) {
      bookSourcesData = await _bookSourceManager.exportBackupData(
        includeCredentials: options.includeCredentials,
      );
    }

    BackupDiscoverData? discoverData;
    if (options.includeDiscover) {
      final cfg = _readConfig();
      final remoteRules = await _discoverConfigStore.read();
      discoverData = BackupDiscoverData(
        configUrl: cfg.discoverConfigUrl,
        activeSourceId: cfg.discoverSourceId,
        disabledSourceIds: cfg.disabledDiscoverSourceIds,
        remoteRules: remoteRules,
      );
    }

    final annotations = options.includeAnnotations
        ? await _annotationStore.exportAll()
        : const <String, List<ReadingAnnotation>>{};
    var annotationsCount = 0;
    for (final list in annotations.values) {
      annotationsCount += list.length;
    }

    final shelfBooks = await _libraryStore.listBooks();
    final readingPositions = <String, BackupReadingPosition>{};
    final bookEntries = <BackupBookEntry>[];
    final bundledHashes = <String>{};
    var bundledEntitiesCount = 0;

    for (final book in shelfBooks) {
      final hasValidHash = BookFileHash.isValid(book.fileHash);
      if (options.includeReadingPositions && hasValidHash) {
        final pos = await _readingStore.read(book.id);
        if (pos != null) {
          readingPositions[book.fileHash] = BackupReadingPosition(
            fileHash: book.fileHash,
            chapterIndex: pos.chapterIndex,
            charOffset: pos.charOffset,
            updatedAt: (pos.updatedAt ?? now).toUtc(),
          );
        }
      }

      final shouldBundle = switch (options.entityMode) {
        BackupBookEntityMode.none => false,
        BackupBookEntityMode.localOnly => _isLocalBook(book),
        BackupBookEntityMode.all => true,
      };

      var bundledPath = '';
      var sizeBytes = book.sizeBytes;
      var effectiveHash = book.fileHash;
      final fmt = book.format.toLowerCase() == 'txt' ? 'txt' : 'epub';

      if (shouldBundle) {
        final sourceFile = await _libraryStore.getSourceFile(book.id);
        if (sourceFile != null && await sourceFile.exists()) {
          final bytes = await sourceFile.readAsBytes();
          if (bytes.isNotEmpty) {
            if (!BookFileHash.isValid(effectiveHash)) {
              effectiveHash = BookFileHash.ofBytes(bytes);
            }
            sizeBytes = bytes.length;
            if (BookFileHash.isValid(effectiveHash)) {
              final candidate = 'books/$effectiveHash.$fmt';
              if (isSafeBundledBookPath(candidate)) {
                bundledPath = candidate;
                if (bundledHashes.add(effectiveHash)) {
                  final entryFile = fmt == 'epub'
                      ? ArchiveFile.noCompress(
                          candidate,
                          bytes.length,
                          bytes,
                        )
                      : ArchiveFile(candidate, bytes.length, bytes);
                  archive.addFile(entryFile);
                  bundledEntitiesCount++;
                }
              }
            }
          }
        }
      }

      bookEntries.add(
        BackupBookEntry(
          fileHash: effectiveHash,
          title: book.title,
          authors: book.authors,
          format: fmt,
          sizeBytes: sizeBytes,
          provider: book.provider,
          providerBookId: book.providerBookId,
          year: book.year,
          publisher: book.publisher,
          language: book.language,
          description: book.description,
          bundledFile: bundledPath,
        ),
      );
    }

    final manifest = EchoBackupManifest(
      createdAt: now,
      includesCredentials:
          options.includeBookSources && options.includeCredentials,
      entityMode: options.entityMode,
      bookSources: bookSourcesData,
      discover: discoverData,
      annotations: annotations,
      readingPositions: readingPositions,
      books: bookEntries,
    );

    final manifestBytes = utf8.encode(
      const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
    );
    archive.addFile(
      ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
    );

    final zipBytes = ZipEncoder().encode(archive);
    if (zipBytes == null) {
      throw StateError('生成备份压缩包失败');
    }

    final dir = await _resolveExportDir();
    final ts = _formatTimestamp(now);
    final destFile = File(p.join(dir.path, 'echo-backup-$ts.zip'));
    final tmpFile = File('${destFile.path}.tmp');
    await tmpFile.writeAsBytes(zipBytes, flush: true);
    try {
      await tmpFile.rename(destFile.path);
    } on FileSystemException {
      if (await destFile.exists()) {
        await destFile.delete();
      }
      await tmpFile.rename(destFile.path);
    }

    return BackupExportResult(
      filePath: destFile.path,
      sizeBytes: zipBytes.length,
      booksExported: bookEntries.length,
      bundledEntitiesCount: bundledEntitiesCount,
      annotationsCount: annotationsCount,
      readingPositionsCount: readingPositions.length,
      includedCredentials: manifest.includesCredentials,
    );
  }

  /// 读取并解析 `.zip` 备份包，返回各模块计数与冲突预估供用户确认。
  Future<BackupPreview> inspectBackupArchive({
    String? filePath,
    Uint8List? bytes,
  }) async {
    final Uint8List rawBytes;
    if (bytes != null && bytes.isNotEmpty) {
      rawBytes = bytes;
    } else if (filePath != null && filePath.isNotEmpty) {
      final file = File(filePath);
      if (!await file.exists()) {
        throw const FormatException('所选备份文件不存在');
      }
      rawBytes = await file.readAsBytes();
    } else {
      throw const FormatException('未读取到备份文件内容');
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(rawBytes);
    } catch (_) {
      throw const FormatException('备份文件不是有效的 ZIP 压缩包');
    }

    final manifestFile = archive.findFile('manifest.json');
    if (manifestFile == null) {
      throw const FormatException('备份包缺少 manifest.json');
    }

    final EchoBackupManifest manifest;
    try {
      final decoded = jsonDecode(utf8.decode(manifestFile.content as List<int>));
      if (decoded is! Map) {
        throw const FormatException('manifest.json 格式无效');
      }
      manifest = EchoBackupManifest.fromJson(decoded.cast<String, dynamic>());
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('无法解析备份清单 manifest.json');
    }

    if (manifest.schema != EchoBackupManifest.currentSchema) {
      throw const FormatException('不支持的备份文件格式或版本');
    }

    final existingBooks = await _libraryStore.listBooks();
    final existingHashes = <String>{
      for (final b in existingBooks)
        if (BookFileHash.isValid(b.fileHash)) b.fileHash,
    };
    final existingRemoteKeys = <String>{
      for (final b in existingBooks)
        if (b.provider.isNotEmpty &&
            b.provider != 'local' &&
            b.providerBookId.isNotEmpty)
          _remoteIdentityKey(b.provider, b.providerBookId),
    };

    var bundledCount = 0;
    var bundledNewCount = 0;
    var remoteNewCount = 0;
    var alreadyOnShelfCount = 0;
    var localUnbundledCount = 0;

    for (final entry in manifest.books) {
      final hasSafeEntity =
          isSafeBundledBookPath(entry.bundledFile) &&
          archive.findFile(entry.bundledFile) != null;
      if (hasSafeEntity) bundledCount++;

      final onShelf =
          (BookFileHash.isValid(entry.fileHash) &&
              existingHashes.contains(entry.fileHash)) ||
          (entry.isRemoteRestorable &&
              existingRemoteKeys.contains(
                _remoteIdentityKey(entry.provider, entry.providerBookId),
              ));

      if (onShelf) {
        alreadyOnShelfCount++;
      } else if (hasSafeEntity) {
        bundledNewCount++;
      } else if (entry.isRemoteRestorable) {
        remoteNewCount++;
      } else {
        localUnbundledCount++;
      }
    }

    var annotationsCount = 0;
    for (final list in manifest.annotations.values) {
      annotationsCount += list.length;
    }

    final bs = manifest.bookSources;
    return BackupPreview(
      manifest: manifest,
      archive: archive,
      archiveSizeBytes: rawBytes.length,
      customSourcesCount: bs?.registry.localSources.length ?? 0,
      subscriptionsCount: bs?.registry.subscriptions.length ?? 0,
      overlaysCount: bs?.userState.overlays.length ?? 0,
      credentialsCount: bs?.credentials.length ?? 0,
      hasDiscover: manifest.discover != null,
      annotationBooksCount: manifest.annotations.length,
      annotationsCount: annotationsCount,
      readingPositionsCount: manifest.readingPositions.length,
      bundledBooksCount: bundledCount,
      bundledNewBooksCount: bundledNewCount,
      remoteRestorableNewBooksCount: remoteNewCount,
      alreadyOnShelfCount: alreadyOnShelfCount,
      localUnbundledCount: localUnbundledCount,
    );
  }

  /// 按用户勾选执行安全合并导入。
  Future<BackupImportResult> importBackup(
    BackupPreview preview,
    BackupImportSelection selection,
  ) async {
    final manifest = preview.manifest;
    var bookSourcesMerged = 0;
    var credentialsImported = 0;
    var discoverRestored = false;
    var annotationsAdded = 0;
    var annotationsUpdated = 0;
    var readingPositionsRestored = 0;
    var bundledBooksImported = 0;
    var booksSkippedExisting = 0;
    var pendingDownloadsQueued = 0;
    final touchedHashes = <String>{};

    // 1. 在线书源配置（安全合并）
    if (selection.bookSources && manifest.bookSources != null) {
      final summary = await _bookSourceManager.mergeBackupData(
        manifest.bookSources!,
        importCredentials: selection.credentials,
      );
      bookSourcesMerged = summary.totalMerged;
      credentialsImported = summary.credentialsImported;
    }

    // 2. 荐书源规则与设置
    if (selection.discover && manifest.discover != null) {
      final d = manifest.discover!;
      await _applyDiscoverConfig(
        configUrl: d.configUrl,
        sourceId: d.activeSourceId,
        disabledSourceIds: d.disabledSourceIds,
      );
      final remote = d.remoteRules;
      if (remote != null && remote.rawJson.trim().isNotEmpty) {
        try {
          final parsed = DiscoverRulesConfig.fromJsonString(remote.rawJson);
          if (validateDiscoverRulesConfig(parsed) == null) {
            await _discoverConfigStore.write(remote);
          }
        } catch (_) {
          // 忽略损坏的远端规则快照，避免污染本机内置荐书源。
        }
      }
      discoverRestored = true;
    }

    // 3. 划线与笔记（按 fileHash + annotation.id 去重，冲突取 updatedAt 较新者）
    if (selection.annotations && manifest.annotations.isNotEmpty) {
      for (final entry in manifest.annotations.entries) {
        final hash = entry.key;
        if (!BookFileHash.isValid(hash)) continue;
        final existingList = await _annotationStore.listForBook(hash);
        final byId = <String, ReadingAnnotation>{
          for (final a in existingList) a.id: a,
        };
        for (final incoming in entry.value) {
          if (incoming.id.trim().isEmpty) continue;
          final normalized = incoming.bookHash == hash
              ? incoming
              : incoming.copyWith(bookHash: hash);
          final existing = byId[normalized.id];
          if (existing == null) {
            await _annotationStore.upsert(normalized);
            annotationsAdded++;
            touchedHashes.add(hash);
          } else if (normalized.updatedAt.isAfter(existing.updatedAt)) {
            await _annotationStore.upsert(normalized);
            annotationsUpdated++;
            touchedHashes.add(hash);
          }
        }
      }
    }

    // 4. 打包的书籍实体导入（按 fileHash 或 (provider, providerBookId) 去重跳过）
    var shelfBooks = await _libraryStore.listBooks();
    final existingHashes = <String>{
      for (final b in shelfBooks)
        if (BookFileHash.isValid(b.fileHash)) b.fileHash,
    };
    final existingRemoteKeys = <String>{
      for (final b in shelfBooks)
        if (b.provider.isNotEmpty &&
            b.provider != 'local' &&
            b.providerBookId.isNotEmpty)
          _remoteIdentityKey(b.provider, b.providerBookId),
    };

    final queuedRemoteEntries = <BackupBookEntry>[];

    for (final entry in manifest.books) {
      final hasHash = BookFileHash.isValid(entry.fileHash);
      final remoteKey = entry.isRemoteRestorable
          ? _remoteIdentityKey(entry.provider, entry.providerBookId)
          : '';
      final alreadyOnShelf =
          (hasHash && existingHashes.contains(entry.fileHash)) ||
          (remoteKey.isNotEmpty && existingRemoteKeys.contains(remoteKey));

      if (alreadyOnShelf) {
        booksSkippedExisting++;
        continue;
      }

      final archiveFile = isSafeBundledBookPath(entry.bundledFile)
          ? preview.archive.findFile(entry.bundledFile)
          : null;

      if (selection.bundledBooks && archiveFile != null) {
        try {
          final rawContent = Uint8List.fromList(
            archiveFile.content as List<int>,
          );
          final ext = entry.format == 'txt' ? 'txt' : 'epub';
          final safeTitle = entry.title.isNotEmpty ? entry.title : '导入书籍';
          final imported = await _libraryStore.importBytes(
            rawContent,
            filename: '$safeTitle.$ext',
            provider: entry.provider.isNotEmpty ? entry.provider : 'local',
            providerBookId: entry.providerBookId,
            titleOverride: safeTitle,
            authorsOverride: entry.authors,
          );
          bundledBooksImported++;
          if (BookFileHash.isValid(imported.fileHash)) {
            existingHashes.add(imported.fileHash);
          }
          if (remoteKey.isNotEmpty) {
            existingRemoteKeys.add(remoteKey);
          }
          continue;
        } catch (_) {
          // 单个实体解析失败时降级：若属于书源书则放入待恢复下载队列
        }
      }

      if (entry.isRemoteRestorable) {
        queuedRemoteEntries.add(entry);
      }
    }

    // 5. 阅读进度恢复（匹配已存在与刚刚导入的书）
    if (selection.readingPositions && manifest.readingPositions.isNotEmpty) {
      shelfBooks = await _libraryStore.listBooks();
      final booksByHash = <String, List<LibraryBook>>{};
      for (final b in shelfBooks) {
        if (BookFileHash.isValid(b.fileHash)) {
          booksByHash.putIfAbsent(b.fileHash, () => <LibraryBook>[]).add(b);
        }
      }
      final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      for (final posEntry in manifest.readingPositions.entries) {
        final hash = posEntry.key;
        if (!BookFileHash.isValid(hash)) continue;
        final targets = booksByHash[hash];
        if (targets == null || targets.isEmpty) continue;
        final incomingPos = posEntry.value;
        for (final target in targets) {
          final current = await _readingStore.read(target.id);
          final currentAt = current?.updatedAt ?? epoch;
          if (current == null || incomingPos.updatedAt.isAfter(currentAt)) {
            await _readingStore.write(
              ReadingPosition(
                bookId: target.id,
                chapterIndex: incomingPos.chapterIndex,
                charOffset: incomingPos.charOffset,
                updatedAt: incomingPos.updatedAt,
              ),
            );
            readingPositionsRestored++;
          }
        }
      }
    }

    // 6. 将未在本地的书源书持久化写入「待恢复下载书单」
    if (selection.enqueueRemoteBooks && queuedRemoteEntries.isNotEmpty) {
      final existingPending = await _pendingRestoreStore.readAll();
      final byId = <String, PendingRestoreBook>{
        for (final p in existingPending) p.id: p,
      };
      final now = _now().toUtc();

      for (final entry in queuedRemoteEntries) {
        final id = _remoteIdentityKey(entry.provider, entry.providerBookId);
        final attachedPos = selection.readingPositions
            ? manifest.readingPositions[entry.fileHash]
            : null;
        final existing = byId[id];
        if (existing == null) {
          byId[id] = PendingRestoreBook(
            id: id,
            fileHash: entry.fileHash,
            title: entry.title.isNotEmpty ? entry.title : entry.providerBookId,
            authors: entry.authors,
            format: entry.format,
            provider: entry.provider,
            providerBookId: entry.providerBookId,
            readingPosition: attachedPos,
            addedAt: now,
          );
          pendingDownloadsQueued++;
        } else if (attachedPos != null &&
            (existing.readingPosition == null ||
                attachedPos.updatedAt.isAfter(
                  existing.readingPosition!.updatedAt,
                ))) {
          byId[id] = existing.copyWith(readingPosition: attachedPos);
        }
      }

      await _pendingRestoreStore.writeAll(byId.values.toList(growable: false));
    }

    return BackupImportResult(
      bookSourcesMerged: bookSourcesMerged,
      credentialsImported: credentialsImported,
      discoverRestored: discoverRestored,
      annotationsAdded: annotationsAdded,
      annotationsUpdated: annotationsUpdated,
      readingPositionsRestored: readingPositionsRestored,
      bundledBooksImported: bundledBooksImported,
      booksSkippedExisting: booksSkippedExisting,
      pendingDownloadsQueued: pendingDownloadsQueued,
      touchedAnnotationHashes: List<String>.unmodifiable(touchedHashes),
    );
  }

  static String _formatTimestamp(DateTime dt) {
    final utc = dt.toUtc();
    String pad2(int v) => v.toString().padLeft(2, '0');
    return '${utc.year}${pad2(utc.month)}${pad2(utc.day)}-'
        '${pad2(utc.hour)}${pad2(utc.minute)}${pad2(utc.second)}';
  }
}
