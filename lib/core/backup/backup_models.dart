import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

import '../book_sources/book_source_manager.dart';
import '../discover/discover_config_store.dart';
import '../notes/reading_annotation_store.dart';

/// 导出备份包时是否打包书籍实体文件的粒度。
enum BackupBookEntityMode {
  /// 不打包任何书籍实体文件；书源书保留「来源 + 书籍 ID」，本地书仅保留划线。
  none,

  /// 仅打包本地导入（无书源或 `provider == 'local'`）的书籍实体；书源书导入后可重新下载。
  localOnly,

  /// 打包书架上的全部书籍实体（书源书 + 本地导入书）。
  all;

  static BackupBookEntityMode fromKey(String? key) {
    for (final mode in BackupBookEntityMode.values) {
      if (mode.name == key) return mode;
    }
    return BackupBookEntityMode.none;
  }
}

/// 导出备份的配置选项。
@immutable
class BackupExportOptions {
  const BackupExportOptions({
    this.includeBookSources = true,
    this.includeCredentials = false,
    this.includeDiscover = true,
    this.includeAnnotations = true,
    this.includeReadingPositions = true,
    this.entityMode = BackupBookEntityMode.none,
  });

  final bool includeBookSources;
  final bool includeCredentials;
  final bool includeDiscover;
  final bool includeAnnotations;
  final bool includeReadingPositions;
  final BackupBookEntityMode entityMode;
}

/// 导入备份时的模块勾选项（默认安全合并，不覆盖已有本地数据）。
@immutable
class BackupImportSelection {
  const BackupImportSelection({
    this.bookSources = true,
    this.credentials = false,
    this.discover = true,
    this.annotations = true,
    this.readingPositions = true,
    this.bundledBooks = true,
    this.enqueueRemoteBooks = true,
  });

  final bool bookSources;
  final bool credentials;
  final bool discover;
  final bool annotations;
  final bool readingPositions;
  final bool bundledBooks;
  final bool enqueueRemoteBooks;

  BackupImportSelection copyWith({
    bool? bookSources,
    bool? credentials,
    bool? discover,
    bool? annotations,
    bool? readingPositions,
    bool? bundledBooks,
    bool? enqueueRemoteBooks,
  }) {
    return BackupImportSelection(
      bookSources: bookSources ?? this.bookSources,
      credentials: credentials ?? this.credentials,
      discover: discover ?? this.discover,
      annotations: annotations ?? this.annotations,
      readingPositions: readingPositions ?? this.readingPositions,
      bundledBooks: bundledBooks ?? this.bundledBooks,
      enqueueRemoteBooks: enqueueRemoteBooks ?? this.enqueueRemoteBooks,
    );
  }
}

/// 备份清单中的单本书籍元数据（可选携带压缩包内实体路径）。
@immutable
class BackupBookEntry {
  const BackupBookEntry({
    required this.fileHash,
    required this.title,
    this.authors = const <String>[],
    this.format = 'epub',
    this.sizeBytes = 0,
    this.provider = '',
    this.providerBookId = '',
    this.year = '',
    this.publisher = '',
    this.language = '',
    this.description = '',
    this.bundledFile = '',
  });

  factory BackupBookEntry.fromJson(Map<String, dynamic> json) {
    return BackupBookEntry(
      fileHash: (json['file_hash'] as String? ?? '').trim(),
      title: (json['title'] as String? ?? '').trim(),
      authors: (json['authors'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false),
      format: (json['format'] as String? ?? 'epub').trim().toLowerCase(),
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      provider: (json['provider'] as String? ?? '').trim(),
      providerBookId: (json['provider_book_id'] as String? ?? '').trim(),
      year: (json['year'] as String? ?? '').trim(),
      publisher: (json['publisher'] as String? ?? '').trim(),
      language: (json['language'] as String? ?? '').trim(),
      description: (json['description'] as String? ?? '').trim(),
      bundledFile: (json['bundled_file'] as String? ?? '').trim(),
    );
  }

  final String fileHash;
  final String title;
  final List<String> authors;
  final String format;
  final int sizeBytes;
  final String provider;
  final String providerBookId;
  final String year;
  final String publisher;
  final String language;
  final String description;
  final String bundledFile;

  /// 是否具备「来源 + 书籍 ID」，可在新设备通过在线书源重新下载。
  bool get isRemoteRestorable =>
      provider.isNotEmpty && provider != 'local' && providerBookId.isNotEmpty;

  bool get hasBundledFile => bundledFile.isNotEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'file_hash': fileHash,
    'title': title,
    if (authors.isNotEmpty) 'authors': authors,
    'format': format,
    'size_bytes': sizeBytes,
    if (provider.isNotEmpty) 'provider': provider,
    if (providerBookId.isNotEmpty) 'provider_book_id': providerBookId,
    if (year.isNotEmpty) 'year': year,
    if (publisher.isNotEmpty) 'publisher': publisher,
    if (language.isNotEmpty) 'language': language,
    if (description.isNotEmpty) 'description': description,
    if (bundledFile.isNotEmpty) 'bundled_file': bundledFile,
  };
}

/// 按书籍源文件哈希记录的阅读进度快照。
@immutable
class BackupReadingPosition {
  const BackupReadingPosition({
    required this.fileHash,
    required this.chapterIndex,
    required this.charOffset,
    required this.updatedAt,
  });

  factory BackupReadingPosition.fromJson(Map<String, dynamic> json) {
    return BackupReadingPosition(
      fileHash: (json['file_hash'] as String? ?? '').trim(),
      chapterIndex: (json['chapter_index'] as num?)?.toInt() ?? 0,
      charOffset: (json['char_offset'] as num?)?.toInt() ?? 0,
      updatedAt:
          DateTime.tryParse(json['updated_at'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  final String fileHash;
  final int chapterIndex;
  final int charOffset;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'file_hash': fileHash,
    'chapter_index': chapterIndex,
    'char_offset': charOffset,
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };
}

/// 荐书源规则与设置备份快照。
@immutable
class BackupDiscoverData {
  const BackupDiscoverData({
    this.configUrl = '',
    this.activeSourceId = '',
    this.disabledSourceIds = const <String>[],
    this.remoteRules,
  });

  factory BackupDiscoverData.fromJson(Map<String, dynamic> json) {
    final rawRemote = json['remote_rules'];
    return BackupDiscoverData(
      configUrl: (json['config_url'] as String? ?? '').trim(),
      activeSourceId: (json['active_source_id'] as String? ?? '').trim(),
      disabledSourceIds: List<String>.unmodifiable(
        (json['disabled_source_ids'] as List<dynamic>? ?? const <dynamic>[])
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty),
      ),
      remoteRules: rawRemote is Map
          ? StoredRemoteDiscoverRules.fromJson(
              rawRemote.cast<String, dynamic>(),
            )
          : null,
    );
  }

  final String configUrl;
  final String activeSourceId;
  final List<String> disabledSourceIds;
  final StoredRemoteDiscoverRules? remoteRules;

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (configUrl.isNotEmpty) 'config_url': configUrl,
    if (activeSourceId.isNotEmpty) 'active_source_id': activeSourceId,
    if (disabledSourceIds.isNotEmpty) 'disabled_source_ids': disabledSourceIds,
    if (remoteRules != null) 'remote_rules': remoteRules!.toJson(),
  };
}

/// `.zip` 备份包内的 `manifest.json` 根结构。
@immutable
class EchoBackupManifest {
  const EchoBackupManifest({
    required this.createdAt,
    this.schema = currentSchema,
    this.version = currentVersion,
    this.includesCredentials = false,
    this.entityMode = BackupBookEntityMode.none,
    this.bookSources,
    this.discover,
    this.annotations = const <String, List<ReadingAnnotation>>{},
    this.readingPositions = const <String, BackupReadingPosition>{},
    this.books = const <BackupBookEntry>[],
  });

  static const String currentSchema = 'echo.backup.v1';
  static const int currentVersion = 1;

  factory EchoBackupManifest.fromJson(Map<String, dynamic> json) {
    final rawAnns = json['annotations'];
    final anns = <String, List<ReadingAnnotation>>{};
    if (rawAnns is Map) {
      for (final entry in rawAnns.entries) {
        final key = entry.key.toString().trim();
        if (key.isEmpty || entry.value is! List) continue;
        final items = (entry.value as List)
            .whereType<Map>()
            .map((e) => ReadingAnnotation.fromJson(e.cast<String, dynamic>()))
            .toList(growable: false);
        if (items.isNotEmpty) {
          anns[key] = List<ReadingAnnotation>.unmodifiable(items);
        }
      }
    }

    final rawPos = json['reading_positions'];
    final positions = <String, BackupReadingPosition>{};
    if (rawPos is Map) {
      for (final entry in rawPos.entries) {
        final key = entry.key.toString().trim();
        if (key.isEmpty || entry.value is! Map) continue;
        final pos = BackupReadingPosition.fromJson(
          (entry.value as Map).cast<String, dynamic>(),
        );
        final resolvedHash = pos.fileHash.isNotEmpty ? pos.fileHash : key;
        positions[resolvedHash] = BackupReadingPosition(
          fileHash: resolvedHash,
          chapterIndex: pos.chapterIndex,
          charOffset: pos.charOffset,
          updatedAt: pos.updatedAt,
        );
      }
    }

    final rawBooks = json['books'] as List<dynamic>? ?? const <dynamic>[];
    final books = rawBooks
        .whereType<Map>()
        .map((e) => BackupBookEntry.fromJson(e.cast<String, dynamic>()))
        .toList(growable: false);

    final rawBookSources = json['book_sources'];
    final rawDiscover = json['discover'];

    return EchoBackupManifest(
      schema: (json['schema'] as String? ?? '').trim(),
      version: (json['version'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      includesCredentials: json['includes_credentials'] as bool? ?? false,
      entityMode: BackupBookEntityMode.fromKey(json['entity_mode'] as String?),
      bookSources: rawBookSources is Map
          ? BookSourceBackupData.fromJson(
              rawBookSources.cast<String, dynamic>(),
            )
          : null,
      discover: rawDiscover is Map
          ? BackupDiscoverData.fromJson(rawDiscover.cast<String, dynamic>())
          : null,
      annotations: Map<String, List<ReadingAnnotation>>.unmodifiable(anns),
      readingPositions: Map<String, BackupReadingPosition>.unmodifiable(
        positions,
      ),
      books: List<BackupBookEntry>.unmodifiable(books),
    );
  }

  final String schema;
  final int version;
  final DateTime createdAt;
  final bool includesCredentials;
  final BackupBookEntityMode entityMode;
  final BookSourceBackupData? bookSources;
  final BackupDiscoverData? discover;
  final Map<String, List<ReadingAnnotation>> annotations;
  final Map<String, BackupReadingPosition> readingPositions;
  final List<BackupBookEntry> books;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schema': schema,
    'version': version,
    'created_at': createdAt.toUtc().toIso8601String(),
    'includes_credentials': includesCredentials,
    'entity_mode': entityMode.name,
    if (bookSources != null) 'book_sources': bookSources!.toJson(),
    if (discover != null) 'discover': discover!.toJson(),
    'annotations': <String, dynamic>{
      for (final entry in annotations.entries)
        entry.key: entry.value.map((a) => a.toJson()).toList(growable: false),
    },
    'reading_positions': <String, dynamic>{
      for (final entry in readingPositions.entries)
        entry.key: entry.value.toJson(),
    },
    'books': books.map((b) => b.toJson()).toList(growable: false),
  };
}

/// 本机可备份数据概览（用于导出设置页展示统计与体积预估）。
@immutable
class LocalBackupOverview {
  const LocalBackupOverview({
    this.totalBooks = 0,
    this.remoteBooks = 0,
    this.localBooks = 0,
    this.localBooksBytes = 0,
    this.allBooksBytes = 0,
    this.annotationBooks = 0,
    this.totalAnnotations = 0,
    this.readingPositions = 0,
    this.customBookSources = 0,
    this.subscriptions = 0,
    this.savedCredentials = 0,
  });

  final int totalBooks;
  final int remoteBooks;
  final int localBooks;
  final int localBooksBytes;
  final int allBooksBytes;
  final int annotationBooks;
  final int totalAnnotations;
  final int readingPositions;
  final int customBookSources;
  final int subscriptions;
  final int savedCredentials;
}

/// 备份包解析预览（导入确认前展示各模块数量与书架冲突统计）。
@immutable
class BackupPreview {
  const BackupPreview({
    required this.manifest,
    required this.archive,
    required this.archiveSizeBytes,
    required this.customSourcesCount,
    required this.subscriptionsCount,
    required this.overlaysCount,
    required this.credentialsCount,
    required this.hasDiscover,
    required this.annotationBooksCount,
    required this.annotationsCount,
    required this.readingPositionsCount,
    required this.bundledBooksCount,
    required this.bundledNewBooksCount,
    required this.remoteRestorableNewBooksCount,
    required this.alreadyOnShelfCount,
    required this.localUnbundledCount,
  });

  final EchoBackupManifest manifest;
  final Archive archive;
  final int archiveSizeBytes;
  final int customSourcesCount;
  final int subscriptionsCount;
  final int overlaysCount;
  final int credentialsCount;
  final bool hasDiscover;
  final int annotationBooksCount;
  final int annotationsCount;
  final int readingPositionsCount;
  final int bundledBooksCount;
  final int bundledNewBooksCount;
  final int remoteRestorableNewBooksCount;
  final int alreadyOnShelfCount;
  final int localUnbundledCount;

  bool get hasBookSources =>
      manifest.bookSources != null &&
      (customSourcesCount > 0 || subscriptionsCount > 0 || overlaysCount > 0);
}

/// 导出完成结果。
@immutable
class BackupExportResult {
  const BackupExportResult({
    required this.filePath,
    required this.sizeBytes,
    required this.booksExported,
    required this.bundledEntitiesCount,
    required this.annotationsCount,
    required this.readingPositionsCount,
    required this.includedCredentials,
  });

  final String filePath;
  final int sizeBytes;
  final int booksExported;
  final int bundledEntitiesCount;
  final int annotationsCount;
  final int readingPositionsCount;
  final bool includedCredentials;
}

/// 导入完成汇总结果。
@immutable
class BackupImportResult {
  const BackupImportResult({
    this.bookSourcesMerged = 0,
    this.credentialsImported = 0,
    this.discoverRestored = false,
    this.annotationsAdded = 0,
    this.annotationsUpdated = 0,
    this.readingPositionsRestored = 0,
    this.bundledBooksImported = 0,
    this.booksSkippedExisting = 0,
    this.pendingDownloadsQueued = 0,
    this.touchedAnnotationHashes = const <String>[],
  });

  final int bookSourcesMerged;
  final int credentialsImported;
  final bool discoverRestored;
  final int annotationsAdded;
  final int annotationsUpdated;
  final int readingPositionsRestored;
  final int bundledBooksImported;
  final int booksSkippedExisting;
  final int pendingDownloadsQueued;
  final List<String> touchedAnnotationHashes;
}

/// 待恢复书源书籍状态。
enum PendingRestoreStatus {
  pending,
  downloading,
  failed;

  static PendingRestoreStatus fromKey(String? key) {
    for (final s in PendingRestoreStatus.values) {
      if (s.name == key) return s;
    }
    return PendingRestoreStatus.pending;
  }
}

/// 导入备份后待重新通过在线书源下载的书籍记录（持久化保存，支持限流重试与断点恢复）。
@immutable
class PendingRestoreBook {
  const PendingRestoreBook({
    required this.id,
    required this.title,
    required this.provider,
    required this.providerBookId,
    required this.addedAt,
    this.fileHash = '',
    this.authors = const <String>[],
    this.format = 'epub',
    this.readingPosition,
    this.status = PendingRestoreStatus.pending,
    this.lastError = '',
  });

  factory PendingRestoreBook.fromJson(Map<String, dynamic> json) {
    final posRaw = json['reading_position'];
    return PendingRestoreBook(
      id: (json['id'] as String? ?? '').trim(),
      fileHash: (json['file_hash'] as String? ?? '').trim(),
      title: (json['title'] as String? ?? '').trim(),
      authors: (json['authors'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false),
      format: (json['format'] as String? ?? 'epub').trim().toLowerCase(),
      provider: (json['provider'] as String? ?? '').trim(),
      providerBookId: (json['provider_book_id'] as String? ?? '').trim(),
      readingPosition: posRaw is Map
          ? BackupReadingPosition.fromJson(posRaw.cast<String, dynamic>())
          : null,
      status: PendingRestoreStatus.fromKey(json['status'] as String?),
      lastError: (json['last_error'] as String? ?? '').trim(),
      addedAt:
          DateTime.tryParse(json['added_at'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  final String id;
  final String fileHash;
  final String title;
  final List<String> authors;
  final String format;
  final String provider;
  final String providerBookId;
  final BackupReadingPosition? readingPosition;
  final PendingRestoreStatus status;
  final String lastError;
  final DateTime addedAt;

  PendingRestoreBook copyWith({
    String? fileHash,
    String? title,
    List<String>? authors,
    String? format,
    BackupReadingPosition? readingPosition,
    PendingRestoreStatus? status,
    String? lastError,
  }) {
    return PendingRestoreBook(
      id: id,
      fileHash: fileHash ?? this.fileHash,
      title: title ?? this.title,
      authors: authors ?? this.authors,
      format: format ?? this.format,
      provider: provider,
      providerBookId: providerBookId,
      readingPosition: readingPosition ?? this.readingPosition,
      status: status ?? this.status,
      lastError: lastError ?? this.lastError,
      addedAt: addedAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    if (fileHash.isNotEmpty) 'file_hash': fileHash,
    'title': title,
    if (authors.isNotEmpty) 'authors': authors,
    'format': format,
    'provider': provider,
    'provider_book_id': providerBookId,
    if (readingPosition != null) 'reading_position': readingPosition!.toJson(),
    'status': status.name,
    if (lastError.isNotEmpty) 'last_error': lastError,
    'added_at': addedAt.toUtc().toIso8601String(),
  };
}
