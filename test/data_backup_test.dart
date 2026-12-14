import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:echo/core/ai/ai_provider_store.dart';
import 'package:echo/core/api/models.dart';
import 'package:echo/core/api/provider_token_store.dart';
import 'package:echo/core/audio/chunked_player_controller.dart';
import 'package:echo/core/backup/backup_models.dart';
import 'package:echo/core/backup/data_backup_service.dart';
import 'package:echo/core/backup/pending_restore_store.dart';
import 'package:echo/core/book_sources/book_source_driver.dart';
import 'package:echo/core/book_sources/book_source_manager.dart';
import 'package:echo/core/book_sources/book_source_models.dart';
import 'package:echo/core/book_sources/book_source_stores.dart';
import 'package:echo/core/books/book_file_hash.dart';
import 'package:echo/core/books/local_library_store.dart';
import 'package:echo/core/discover/discover_config.dart';
import 'package:echo/core/discover/discover_config_store.dart';
import 'package:echo/core/discover/discover_repository.dart';
import 'package:echo/core/notes/reading_annotation_store.dart';
import 'package:echo/core/reader/reading_store.dart';
import 'package:echo/core/settings/standalone_config_store.dart';
import 'package:echo/core/tts/tts_model_manager.dart';
import 'package:echo/design/echo_theme.dart';
import 'package:echo/design/echo_tokens.dart';
import 'package:echo/features/backup/data_backup_controller.dart';
import 'package:echo/features/backup/data_backup_page.dart';
import 'package:echo/features/profile/profile_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'tokens_fixtures.dart';

class _StubDownloadDriver extends BookSourceDriver {
  _StubDownloadDriver(this.bytesByRef);

  final Map<String, Uint8List> bytesByRef;

  @override
  Future<BookSourceCredentials> authenticate(
    ResolvedBookSource source, {
    required String modeId,
    required Map<String, String> inputs,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<BookSourceDownloadedFile> downloadBook(
    ResolvedBookSource source, {
    required String ref,
    required String savePath,
    BookSourceSearchBook? meta,
    CancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
  }) async {
    final payload = bytesByRef[ref];
    if (payload == null) {
      throw const BookSourceException(code: 'NOT_FOUND', message: '书籍不存在');
    }
    onProgress?.call(payload.length ~/ 2, payload.length);
    await File(savePath).writeAsBytes(payload, flush: true);
    onProgress?.call(payload.length, payload.length);
    return BookSourceDownloadedFile(
      savePath: savePath,
      filename: '${meta?.title ?? ref}.txt',
      format: 'txt',
      sizeBytes: payload.length,
    );
  }

  @override
  Future<BookSourceSearchBook> getBookDetail(
    ResolvedBookSource source,
    String ref, {
    BookSourceSearchBook? baseBook,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<List<MirrorProbeResult>> probeDomains(ResolvedBookSource source) async =>
      const <MirrorProbeResult>[];

  @override
  Future<BookSourceSearchPage> search(
    ResolvedBookSource source,
    BookSourceSearchRequest request,
  ) {
    throw UnimplementedError();
  }

  @override
  Future<BookSourceAccountStatus> verify(ResolvedBookSource source) async =>
      const BookSourceAccountStatus(configured: true, status: 'ok');
}

BookSourceBundle _sampleBundledSources() => const BookSourceBundle(
  sources: <BookSourceDefinition>[
    BookSourceDefinition(
      id: 'zlib',
      name: 'Z-Library',
      driver: BookSourceDriverType.rule,
      domains: <String>['https://z-lib.example'],
      auth: BookSourceAuthConfig(
        required: true,
        requiredFor: <String>['download'],
      ),
    ),
    BookSourceDefinition(
      id: 'gutenberg',
      name: 'Project Gutenberg',
      driver: BookSourceDriverType.opds,
      domains: <String>['https://gutenberg.example'],
    ),
  ],
);

BookSourceDefinition _customSource(String id, String name) =>
    BookSourceDefinition(
      id: id,
      name: name,
      driver: BookSourceDriverType.opds,
      domains: <String>['https://$id.example'],
    );

ThemeData _testTheme() => buildEchoTheme(
  Brightness.dark,
  EchoTokens.fromColors(darkColors, Brightness.dark),
);

void main() {
  group('DataBackupService & PendingRestore', () {
    late Directory srcLibDir;
    late Directory srcExportDir;
    late Directory dstLibDir;
    late Directory dstPendingDir;
    late Directory tmpDlDir;

    setUp(() async {
      srcLibDir = await Directory.systemTemp.createTemp('echo_bk_src_lib_');
      srcExportDir = await Directory.systemTemp.createTemp('echo_bk_export_');
      dstLibDir = await Directory.systemTemp.createTemp('echo_bk_dst_lib_');
      dstPendingDir = await Directory.systemTemp.createTemp('echo_bk_pending_');
      tmpDlDir = await Directory.systemTemp.createTemp('echo_bk_tmpdl_');
    });

    tearDown(() async {
      for (final d in <Directory>[
        srcLibDir,
        srcExportDir,
        dstLibDir,
        dstPendingDir,
        tmpDlDir,
      ]) {
        if (await d.exists()) await d.delete(recursive: true);
      }
    });

    test(
      'exports lightweight backup (strips credentials by default), safe-merges annotations & sources, and queues remote books',
      () async {
        final remoteBytes = Uint8List.fromList(
          utf8.encode('第一章 启程\n\n来自在线书源的测试电子书正文。'),
        );
        final localBytes = Uint8List.fromList(
          utf8.encode('第一章 本地书\n\n用户手动导入的本地电子书正文。'),
        );

        final srcLib = LocalLibraryStore(rootDir: srcLibDir);
        final remoteBook = await srcLib.importBytes(
          remoteBytes,
          filename: 'remote.txt',
          provider: 'zlib',
          providerBookId: 'zlib_9981',
          titleOverride: '云端好书',
          authorsOverride: const <String>['张三'],
        );
        final localBook = await srcLib.importBytes(
          localBytes,
          filename: 'local.txt',
          provider: 'local',
          titleOverride: '本地珍藏',
        );

        final srcReading = MemoryReadingStore();
        final posTime = DateTime.utc(2026, 12, 10, 8, 0);
        await srcReading.write(
          ReadingPosition(
            bookId: remoteBook.id,
            chapterIndex: 0,
            charOffset: 12,
            updatedAt: posTime,
          ),
        );

        final srcAnns = MemoryReadingAnnotationStore();
        final oldTime = DateTime.utc(2026, 12, 1, 10, 0);
        final newerTime = DateTime.utc(2026, 12, 5, 10, 0);
        await srcAnns.upsert(
          ReadingAnnotation(
            id: 'ann_shared',
            bookHash: remoteBook.fileHash,
            chapterIndex: 0,
            startOffset: 0,
            endOffset: 5,
            quote: '第一章 启',
            note: '旧机更新的笔记',
            createdAt: oldTime,
            updatedAt: newerTime,
          ),
        );
        await srcAnns.upsert(
          ReadingAnnotation(
            id: 'ann_local_book',
            bookHash: localBook.fileHash,
            chapterIndex: 0,
            startOffset: 0,
            endOffset: 4,
            quote: '本地珍藏',
            createdAt: oldTime,
            updatedAt: oldTime,
          ),
        );

        final srcReg = MemoryBookSourceRegistryStore(
          BookSourceRegistryData(
            subscriptions: <BookSourceSubscription>[
              BookSourceSubscription(
                id: 'sub_1',
                name: '自建订阅',
                url: 'https://sub.example/sources.json',
                fetchedAt: newerTime,
              ),
            ],
            localSources: <BookSourceDefinition>[
              _customSource('my_opds', '我的 OPDS'),
            ],
          ),
        );
        final srcUser = MemoryBookSourceUserStateStore(
          const BookSourceUserState(
            activeSourceId: 'my_opds',
            overlays: <String, BookSourceUserOverlay>{
              'zlib': BookSourceUserOverlay(
                sourceId: 'zlib',
                customDomain: 'https://my-zlib.example',
              ),
            },
          ),
        );
        final srcCreds = MemoryBookSourceCredentialStore(<String, BookSourceCredentials>{
          'zlib': BookSourceCredentials(
            sourceId: 'zlib',
            modeId: 'cookies',
            values: const <String, String>{'remix_userid': 'u1', 'remix_userkey': 'k1'},
            savedAt: newerTime,
          ),
        });
        final srcBsMgr = BookSourceManager(
          registryStore: srcReg,
          userStateStore: srcUser,
          credentialStore: srcCreds,
          legacyTokenStore: MemoryProviderTokenStore(),
          readStandaloneConfig: () => const StandaloneConfig(),
          dio: Dio(),
          loadBundled: () async => _sampleBundledSources(),
        );
        await srcBsMgr.ensureLoaded();

        final srcDiscoverStore = MemoryDiscoverConfigStore(
          StoredRemoteDiscoverRules(
            rawJson: kBundledDiscoverRulesJson,
            remoteUrl: 'https://discover.example/rules.json',
            fetchedAt: newerTime,
          ),
        );
        var srcCfg = const StandaloneConfig(
          discoverConfigUrl: 'https://discover.example/rules.json',
          discoverSourceId: 'echo_default',
          disabledDiscoverSourceIds: <String>['feed_x'],
        );

        final srcService = DataBackupService(
          libraryStore: srcLib,
          annotationStore: srcAnns,
          readingStore: srcReading,
          bookSourceManager: srcBsMgr,
          discoverConfigStore: srcDiscoverStore,
          readConfig: () => srcCfg,
          applyDiscoverConfig: ({configUrl, sourceId, disabledSourceIds}) async {},
          pendingRestoreStore: MemoryPendingRestoreStore(),
          exportDirOverride: srcExportDir,
        );

        // 1) 默认导出不包含凭据且不打包实体
        final defaultExport = await srcService.exportBackup(
          const BackupExportOptions(),
        );
        expect(defaultExport.includedCredentials, isFalse);
        expect(defaultExport.bundledEntitiesCount, 0);
        expect(defaultExport.booksExported, 2);
        expect(defaultExport.annotationsCount, 2);

        final defaultArchive = ZipDecoder().decodeBytes(
          await File(defaultExport.filePath).readAsBytes(),
        );
        final defaultManifestJson = jsonDecode(
          utf8.decode(defaultArchive.findFile('manifest.json')!.content as List<int>),
        ) as Map<String, dynamic>;
        expect(
          (defaultManifestJson['book_sources'] as Map<String, dynamic>)
              .containsKey('credentials'),
          isFalse,
        );
        expect(
          defaultArchive.files.any((f) => f.name.startsWith('books/')),
          isFalse,
        );

        // 2) 显式开启凭据导出
        final withCredsExport = await srcService.exportBackup(
          const BackupExportOptions(includeCredentials: true),
        );
        expect(withCredsExport.includedCredentials, isTrue);

        // 3) 导入到已有部分数据的新设备（测试安全合并与冲突解决）
        final dstLib = LocalLibraryStore(rootDir: dstLibDir);
        final dstAnns = MemoryReadingAnnotationStore();
        await dstAnns.upsert(
          ReadingAnnotation(
            id: 'ann_shared',
            bookHash: remoteBook.fileHash,
            chapterIndex: 0,
            startOffset: 0,
            endOffset: 5,
            quote: '第一章 启',
            note: '新机较旧的笔记',
            createdAt: oldTime,
            updatedAt: oldTime,
          ),
        );
        await dstAnns.upsert(
          ReadingAnnotation(
            id: 'ann_dst_only',
            bookHash: remoteBook.fileHash,
            chapterIndex: 0,
            startOffset: 6,
            endOffset: 8,
            quote: '独有',
            createdAt: oldTime,
            updatedAt: oldTime,
          ),
        );

        final dstReg = MemoryBookSourceRegistryStore(
          BookSourceRegistryData(
            localSources: <BookSourceDefinition>[
              _customSource('dst_only', '本地保留书源'),
            ],
          ),
        );
        final dstUser = MemoryBookSourceUserStateStore();
        final dstCreds = MemoryBookSourceCredentialStore();
        final dstBsMgr = BookSourceManager(
          registryStore: dstReg,
          userStateStore: dstUser,
          credentialStore: dstCreds,
          legacyTokenStore: MemoryProviderTokenStore(),
          readStandaloneConfig: () => const StandaloneConfig(),
          dio: Dio(),
          loadBundled: () async => _sampleBundledSources(),
        );
        await dstBsMgr.ensureLoaded();

        final dstDiscoverStore = MemoryDiscoverConfigStore();
        var dstCfg = const StandaloneConfig();
        final dstPendingStore = PersistentPendingRestoreStore(
          rootDirOverride: dstPendingDir,
        );

        final dstService = DataBackupService(
          libraryStore: dstLib,
          annotationStore: dstAnns,
          readingStore: MemoryReadingStore(),
          bookSourceManager: dstBsMgr,
          discoverConfigStore: dstDiscoverStore,
          readConfig: () => dstCfg,
          applyDiscoverConfig: ({configUrl, sourceId, disabledSourceIds}) async {
            dstCfg = dstCfg.copyWith(
              discoverConfigUrl: configUrl ?? dstCfg.discoverConfigUrl,
              discoverSourceId: sourceId ?? dstCfg.discoverSourceId,
              disabledDiscoverSourceIds:
                  disabledSourceIds ?? dstCfg.disabledDiscoverSourceIds,
            );
          },
          pendingRestoreStore: dstPendingStore,
        );

        final preview = await dstService.inspectBackupArchive(
          filePath: withCredsExport.filePath,
        );
        expect(preview.customSourcesCount, 1);
        expect(preview.subscriptionsCount, 1);
        expect(preview.credentialsCount, 1);
        expect(preview.annotationsCount, 2);
        expect(preview.remoteRestorableNewBooksCount, 1);
        expect(preview.localUnbundledCount, 1);

        final importResult = await dstService.importBackup(
          preview,
          const BackupImportSelection(credentials: true),
        );
        expect(importResult.credentialsImported, 1);
        expect(importResult.discoverRestored, isTrue);
        expect(importResult.annotationsAdded, 1); // ann_local_book
        expect(importResult.annotationsUpdated, 1); // ann_shared updated with newerTime
        expect(importResult.pendingDownloadsQueued, 1);

        // 安全合并验证：保留本地已有书源和本地独有划线
        expect(dstBsMgr.currentState.sourceById('dst_only'), isNotNull);
        expect(dstBsMgr.currentState.sourceById('my_opds'), isNotNull);
        expect(
          dstBsMgr.currentState.sourceById('zlib')?.customDomain,
          'https://my-zlib.example',
        );
        expect(dstBsMgr.currentState.sourceById('zlib')?.hasCredentials, isTrue);

        expect(dstCfg.discoverConfigUrl, 'https://discover.example/rules.json');
        expect(dstCfg.disabledDiscoverSourceIds, contains('feed_x'));
        expect(await dstDiscoverStore.read(), isNotNull);

        final mergedAnns = await dstAnns.listForBook(remoteBook.fileHash);
        expect(mergedAnns.length, 2);
        expect(
          mergedAnns.firstWhere((a) => a.id == 'ann_shared').note,
          '旧机更新的笔记',
        );

        // 待恢复队列只含书源书，且携带阅读进度，且已持久化到磁盘
        final dstPendingReloaded = PersistentPendingRestoreStore(
          rootDirOverride: dstPendingDir,
        );
        final pending = await dstPendingReloaded.readAll();
        expect(pending.length, 1);
        expect(pending.single.provider, 'zlib');
        expect(pending.single.providerBookId, 'zlib_9981');
        expect(pending.single.readingPosition?.charOffset, 12);
      },
    );

    test(
      'supports localOnly and all entity modes and skips duplicate books cleanly',
      () async {
        final remoteBytes = Uint8List.fromList(
          utf8.encode('第一章 远程\n\n在线下载书实体。'),
        );
        final localBytes = Uint8List.fromList(
          utf8.encode('第一章 本地\n\n本地导入书实体。'),
        );

        final srcLib = LocalLibraryStore(rootDir: srcLibDir);
        final remoteBook = await srcLib.importBytes(
          remoteBytes,
          filename: 'remote.txt',
          provider: 'gutenberg',
          providerBookId: 'pg_42',
          titleOverride: '远端名著',
        );
        final localBook = await srcLib.importBytes(
          localBytes,
          filename: 'local.txt',
          provider: 'local',
          titleOverride: '本地手稿',
        );

        final srcReading = MemoryReadingStore();
        final now = DateTime.utc(2026, 12, 11, 10, 0);
        await srcReading.write(
          ReadingPosition(
            bookId: localBook.id,
            chapterIndex: 0,
            charOffset: 7,
            updatedAt: now,
          ),
        );
        await srcReading.write(
          ReadingPosition(
            bookId: remoteBook.id,
            chapterIndex: 0,
            charOffset: 5,
            updatedAt: now,
          ),
        );

        final srcBsMgr = BookSourceManager(
          registryStore: MemoryBookSourceRegistryStore(),
          userStateStore: MemoryBookSourceUserStateStore(),
          credentialStore: MemoryBookSourceCredentialStore(),
          legacyTokenStore: MemoryProviderTokenStore(),
          readStandaloneConfig: () => const StandaloneConfig(),
          dio: Dio(),
          loadBundled: () async => _sampleBundledSources(),
        );
        await srcBsMgr.ensureLoaded();

        final srcService = DataBackupService(
          libraryStore: srcLib,
          annotationStore: MemoryReadingAnnotationStore(),
          readingStore: srcReading,
          bookSourceManager: srcBsMgr,
          discoverConfigStore: MemoryDiscoverConfigStore(),
          readConfig: () => const StandaloneConfig(),
          applyDiscoverConfig: ({configUrl, sourceId, disabledSourceIds}) async {},
          pendingRestoreStore: MemoryPendingRestoreStore(),
          exportDirOverride: srcExportDir,
        );

        // 1) localOnly 只打包本地导入书
        final localOnlyExp = await srcService.exportBackup(
          const BackupExportOptions(entityMode: BackupBookEntityMode.localOnly),
        );
        expect(localOnlyExp.bundledEntitiesCount, 1);

        final localOnlyZip = ZipDecoder().decodeBytes(
          await File(localOnlyExp.filePath).readAsBytes(),
        );
        expect(localOnlyZip.findFile('books/${localBook.fileHash}.txt'), isNotNull);
        expect(localOnlyZip.findFile('books/${remoteBook.fileHash}.txt'), isNull);

        final dstLib1 = LocalLibraryStore(rootDir: dstLibDir);
        final dstReading1 = MemoryReadingStore();
        final dstPending1 = MemoryPendingRestoreStore();
        final dstBsMgr1 = BookSourceManager(
          registryStore: MemoryBookSourceRegistryStore(),
          userStateStore: MemoryBookSourceUserStateStore(),
          credentialStore: MemoryBookSourceCredentialStore(),
          legacyTokenStore: MemoryProviderTokenStore(),
          readStandaloneConfig: () => const StandaloneConfig(),
          dio: Dio(),
          loadBundled: () async => _sampleBundledSources(),
        );
        await dstBsMgr1.ensureLoaded();

        final dstService1 = DataBackupService(
          libraryStore: dstLib1,
          annotationStore: MemoryReadingAnnotationStore(),
          readingStore: dstReading1,
          bookSourceManager: dstBsMgr1,
          discoverConfigStore: MemoryDiscoverConfigStore(),
          readConfig: () => const StandaloneConfig(),
          applyDiscoverConfig: ({configUrl, sourceId, disabledSourceIds}) async {},
          pendingRestoreStore: dstPending1,
        );

        final preview1 = await dstService1.inspectBackupArchive(
          filePath: localOnlyExp.filePath,
        );
        final res1 = await dstService1.importBackup(
          preview1,
          const BackupImportSelection(),
        );
        expect(res1.bundledBooksImported, 1);
        expect(res1.pendingDownloadsQueued, 1);
        expect(res1.readingPositionsRestored, 1);

        final shelfAfter1 = await dstLib1.listBooks();
        expect(shelfAfter1.single.fileHash, localBook.fileHash);
        expect((await dstReading1.read(shelfAfter1.single.id))?.charOffset, 7);

        // 2) all 模式打包全部书籍实体；导入后 0 待下载，且重复导入全部跳过
        final allExp = await srcService.exportBackup(
          const BackupExportOptions(entityMode: BackupBookEntityMode.all),
        );
        expect(allExp.bundledEntitiesCount, 2);

        final previewAll = await dstService1.inspectBackupArchive(
          filePath: allExp.filePath,
        );
        expect(previewAll.alreadyOnShelfCount, 1);
        expect(previewAll.bundledNewBooksCount, 1);

        final resAll = await dstService1.importBackup(
          previewAll,
          const BackupImportSelection(),
        );
        expect(resAll.booksSkippedExisting, 1);
        expect(resAll.bundledBooksImported, 1);
        expect(resAll.pendingDownloadsQueued, 0);
        expect((await dstLib1.listBooks()).length, 2);
      },
    );

    test(
      'rejects invalid archive/schema and ignores Zip Slip bundled_file paths',
      () async {
        final dstLib = LocalLibraryStore(rootDir: dstLibDir);
        final bsMgr = BookSourceManager(
          registryStore: MemoryBookSourceRegistryStore(),
          userStateStore: MemoryBookSourceUserStateStore(),
          credentialStore: MemoryBookSourceCredentialStore(),
          legacyTokenStore: MemoryProviderTokenStore(),
          readStandaloneConfig: () => const StandaloneConfig(),
          dio: Dio(),
          loadBundled: () async => _sampleBundledSources(),
        );
        await bsMgr.ensureLoaded();

        final svc = DataBackupService(
          libraryStore: dstLib,
          annotationStore: MemoryReadingAnnotationStore(),
          readingStore: MemoryReadingStore(),
          bookSourceManager: bsMgr,
          discoverConfigStore: MemoryDiscoverConfigStore(),
          readConfig: () => const StandaloneConfig(),
          applyDiscoverConfig: ({configUrl, sourceId, disabledSourceIds}) async {},
          pendingRestoreStore: MemoryPendingRestoreStore(),
        );

        await expectLater(
          () => svc.inspectBackupArchive(
            bytes: Uint8List.fromList(utf8.encode('not-a-zip')),
          ),
          throwsFormatException,
        );

        expect(isSafeBundledBookPath('../evil.txt'), isFalse);
        expect(isSafeBundledBookPath('books/not-sha256.epub'), isFalse);

        final evilHash = BookFileHash.ofBytes(utf8.encode('evil-book'));
        final evilManifest = <String, dynamic>{
          'schema': EchoBackupManifest.currentSchema,
          'version': 1,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'books': <Map<String, dynamic>>[
            <String, dynamic>{
              'file_hash': evilHash,
              'title': '恶意路径书',
              'format': 'txt',
              'bundled_file': '../evil.txt',
            },
          ],
        };
        final evilArchive = Archive()
          ..addFile(
            ArchiveFile(
              'manifest.json',
              utf8.encode(jsonEncode(evilManifest)).length,
              utf8.encode(jsonEncode(evilManifest)),
            ),
          )
          ..addFile(
            ArchiveFile('../evil.txt', 4, utf8.encode('evil')),
          );
        final evilZip = Uint8List.fromList(ZipEncoder().encode(evilArchive)!);

        final preview = await svc.inspectBackupArchive(bytes: evilZip);
        expect(preview.bundledBooksCount, 0);
        final res = await svc.importBackup(
          preview,
          const BackupImportSelection(),
        );
        expect(res.bundledBooksImported, 0);
        expect(await dstLib.listBooks(), isEmpty);
      },
    );

    test(
      'DataBackupController downloads pending remote books, restores position, and marks missing-auth failures',
      () async {
        final pgBytes = Uint8List.fromList(
          utf8.encode('Chapter 1\n\nRestored public domain book body.'),
        );
        final pgHash = BookFileHash.ofBytes(pgBytes);

        final libStore = LocalLibraryStore(rootDir: dstLibDir);
        final readingStore = MemoryReadingStore();
        final pendingStore = MemoryPendingRestoreStore();
        final now = DateTime.utc(2026, 12, 12, 12, 0);
        await pendingStore.writeAll(<PendingRestoreBook>[
          PendingRestoreBook(
            id: 'gutenberg::pg_1',
            fileHash: pgHash,
            title: '傲慢与偏见',
            authors: const <String>['Jane Austen'],
            format: 'txt',
            provider: 'gutenberg',
            providerBookId: 'pg_1',
            readingPosition: BackupReadingPosition(
              fileHash: pgHash,
              chapterIndex: 0,
              charOffset: 15,
              updatedAt: now,
            ),
            addedAt: now,
          ),
          PendingRestoreBook(
            id: 'zlib::z_1',
            title: '需要登录的书',
            format: 'epub',
            provider: 'zlib',
            providerBookId: 'z_1',
            addedAt: now,
          ),
        ]);

        final bsMgr = BookSourceManager(
          registryStore: MemoryBookSourceRegistryStore(),
          userStateStore: MemoryBookSourceUserStateStore(),
          credentialStore: MemoryBookSourceCredentialStore(),
          legacyTokenStore: MemoryProviderTokenStore(),
          readStandaloneConfig: () => const StandaloneConfig(),
          dio: Dio(),
          loadBundled: () async => _sampleBundledSources(),
          drivers: <BookSourceDriverType, BookSourceDriver>{
            BookSourceDriverType.opds: _StubDownloadDriver(<String, Uint8List>{
              'pg_1': pgBytes,
            }),
            BookSourceDriverType.rule: _StubDownloadDriver(const <String, Uint8List>{}),
          },
        );
        await bsMgr.ensureLoaded();

        final svc = DataBackupService(
          libraryStore: libStore,
          annotationStore: MemoryReadingAnnotationStore(),
          readingStore: readingStore,
          bookSourceManager: bsMgr,
          discoverConfigStore: MemoryDiscoverConfigStore(),
          readConfig: () => const StandaloneConfig(),
          applyDiscoverConfig: ({configUrl, sourceId, disabledSourceIds}) async {},
          pendingRestoreStore: pendingStore,
        );

        final ctrl = DataBackupController(
          service: svc,
          pendingStore: pendingStore,
          libraryStore: libStore,
          readingStore: readingStore,
          bookSourceManager: bsMgr,
          tempDirProvider: () async => tmpDlDir,
        );
        addTearDown(ctrl.dispose);

        await ctrl.refresh();
        expect(ctrl.state.pendingBooks.length, 2);

        final dlRes = await ctrl.downloadPendingBooks(<String>{
          'gutenberg::pg_1',
          'zlib::z_1',
        });
        expect(dlRes.succeeded, 1);
        expect(dlRes.failed, 1);

        // gutenberg::pg_1 已入书架、恢复阅读进度、并从待下载移除
        final books = await libStore.listBooks();
        expect(books.length, 1);
        expect(books.single.provider, 'gutenberg');
        expect(books.single.providerBookId, 'pg_1');
        expect(books.single.fileHash, pgHash);
        expect((await readingStore.read(books.single.id))?.charOffset, 15);

        // zlib::z_1 因未登录被标记为 failed 并保留在清单
        expect(ctrl.state.pendingBooks.length, 1);
        expect(ctrl.state.pendingBooks.single.status, PendingRestoreStatus.failed);
        expect(ctrl.state.pendingBooks.single.lastError, contains('登录'));
      },
    );
  });

  group('ProfilePage & DataBackupPage widgets', () {
    testWidgets(
      'navigates from ProfilePage to DataBackupPage',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(400, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        late Directory tmpDir;
        late LocalLibraryStore libStore;
        late MemoryReadingStore readingStore;
        late MemoryReadingAnnotationStore annStore;
        late MemoryPendingRestoreStore pendingStore;
        late StandaloneConfigController cfgCtrl;
        late MemoryStandaloneConfigStorage cfgStore;
        late TtsModelManager ttsMgr;
        late BookSourceManager bsMgr;
        late DataBackupService svc;
        late DataBackupController backupCtrl;

        await tester.runAsync(() async {
          tmpDir = await Directory.systemTemp.createTemp('echo_bk_prof_');
          libStore = LocalLibraryStore(rootDir: tmpDir);
          await libStore.ensureLoaded();
          readingStore = MemoryReadingStore();
          annStore = MemoryReadingAnnotationStore();
          pendingStore = MemoryPendingRestoreStore();
          const cfg = StandaloneConfig(onboardingCompleted: true);
          cfgStore = MemoryStandaloneConfigStorage(cfg);
          StandaloneConfigStore.setForTest(cfg, storage: cfgStore);
          cfgCtrl = StandaloneConfigController(cfgStore, cfg);
          ttsMgr = TtsModelManager(cfgCtrl, rootDirOverride: tmpDir);
          await ttsMgr.refresh();
          bsMgr = BookSourceManager(
            registryStore: MemoryBookSourceRegistryStore(),
            userStateStore: MemoryBookSourceUserStateStore(),
            credentialStore: MemoryBookSourceCredentialStore(),
            legacyTokenStore: MemoryProviderTokenStore(),
            readStandaloneConfig: () => cfgCtrl.state,
            dio: Dio(),
            loadBundled: () async => _sampleBundledSources(),
          );
          await bsMgr.ensureLoaded();
          svc = DataBackupService(
            libraryStore: libStore,
            annotationStore: annStore,
            readingStore: readingStore,
            bookSourceManager: bsMgr,
            discoverConfigStore: MemoryDiscoverConfigStore(),
            readConfig: () => cfgCtrl.state,
            applyDiscoverConfig: ({configUrl, sourceId, disabledSourceIds}) =>
                cfgCtrl.applyDiscoverBackup(
                  configUrl: configUrl,
                  sourceId: sourceId,
                  disabledSourceIds: disabledSourceIds,
                ),
            pendingRestoreStore: pendingStore,
            exportDirOverride: tmpDir,
          );
          backupCtrl = DataBackupController(
            service: svc,
            pendingStore: pendingStore,
            libraryStore: libStore,
            readingStore: readingStore,
            bookSourceManager: bsMgr,
          );
          await backupCtrl.refresh();
        });
        addTearDown(() async {
          if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              standaloneConfigStorageProvider.overrideWithValue(cfgStore),
              standaloneConfigProvider.overrideWith((_) => cfgCtrl),
              localLibraryStoreProvider.overrideWithValue(libStore),
              readingStoreProvider.overrideWithValue(readingStore),
              readingAnnotationStoreProvider.overrideWithValue(annStore),
              aiProviderStoreProvider.overrideWithValue(MemoryAiProviderStore()),
              discoverConfigStoreProvider.overrideWithValue(
                MemoryDiscoverConfigStore(),
              ),
              ttsModelManagerProvider.overrideWith((_) => ttsMgr),
              audioEngineProvider.overrideWithValue(FakeAudioEngine()),
              bookSourceControllerProvider.overrideWith((_) => bsMgr),
              pendingRestoreStoreProvider.overrideWithValue(pendingStore),
              dataBackupServiceProvider.overrideWithValue(svc),
              dataBackupControllerProvider.overrideWith((_) => backupCtrl),
            ],
            child: MaterialApp(
              theme: _testTheme(),
              home: const Scaffold(
                body: ProfilePage(user: EchoUser(id: 0, email: 'local')),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        final entryFinder = find.byKey(const Key('profile_data_backup'));
        await tester.scrollUntilVisible(entryFinder, 200);
        await tester.ensureVisible(entryFinder);
        await tester.pump();
        expect(entryFinder, findsOneWidget);
        await tester.tap(entryFinder);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('data_backup_page')), findsOneWidget);
      },
    );

    testWidgets(
      'DataBackupPage defaults credentials OFF, shows pending login action, and runs import preview sheet',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(400, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        late Directory tmpDir;
        late LocalLibraryStore libStore;
        late MemoryReadingStore readingStore;
        late MemoryReadingAnnotationStore annStore;
        late MemoryPendingRestoreStore pendingStore;
        late StandaloneConfigController cfgCtrl;
        late MemoryStandaloneConfigStorage cfgStore;
        late BookSourceManager bsMgr;
        late DataBackupService svc;
        late DataBackupController backupCtrl;
        late Uint8List zipBytes;

        await tester.runAsync(() async {
          tmpDir = await Directory.systemTemp.createTemp('echo_bk_widget_');
          libStore = LocalLibraryStore(rootDir: tmpDir);
          await libStore.ensureLoaded();
          readingStore = MemoryReadingStore();
          annStore = MemoryReadingAnnotationStore();
          pendingStore = MemoryPendingRestoreStore();
          final now = DateTime.utc(2026, 12, 12, 10, 0);
          await pendingStore.writeAll(<PendingRestoreBook>[
            PendingRestoreBook(
              id: 'zlib::z_77',
              title: '待登录恢复的书',
              provider: 'zlib',
              providerBookId: 'z_77',
              addedAt: now,
            ),
          ]);

          const cfg = StandaloneConfig(onboardingCompleted: true);
          cfgStore = MemoryStandaloneConfigStorage(cfg);
          StandaloneConfigStore.setForTest(cfg, storage: cfgStore);
          cfgCtrl = StandaloneConfigController(cfgStore, cfg);
          bsMgr = BookSourceManager(
            registryStore: MemoryBookSourceRegistryStore(),
            userStateStore: MemoryBookSourceUserStateStore(),
            credentialStore: MemoryBookSourceCredentialStore(),
            legacyTokenStore: MemoryProviderTokenStore(),
            readStandaloneConfig: () => cfgCtrl.state,
            dio: Dio(),
            loadBundled: () async => _sampleBundledSources(),
          );
          await bsMgr.ensureLoaded();

          svc = DataBackupService(
            libraryStore: libStore,
            annotationStore: annStore,
            readingStore: readingStore,
            bookSourceManager: bsMgr,
            discoverConfigStore: MemoryDiscoverConfigStore(),
            readConfig: () => cfgCtrl.state,
            applyDiscoverConfig: ({configUrl, sourceId, disabledSourceIds}) =>
                cfgCtrl.applyDiscoverBackup(
                  configUrl: configUrl,
                  sourceId: sourceId,
                  disabledSourceIds: disabledSourceIds,
                ),
            pendingRestoreStore: pendingStore,
            exportDirOverride: tmpDir,
          );

          final exp = await svc.exportBackup(const BackupExportOptions());
          zipBytes = await File(exp.filePath).readAsBytes();

          backupCtrl = DataBackupController(
            service: svc,
            pendingStore: pendingStore,
            libraryStore: libStore,
            readingStore: readingStore,
            bookSourceManager: bsMgr,
          );
          await backupCtrl.refresh();
        });
        addTearDown(() async {
          if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              standaloneConfigStorageProvider.overrideWithValue(cfgStore),
              standaloneConfigProvider.overrideWith((_) => cfgCtrl),
              localLibraryStoreProvider.overrideWithValue(libStore),
              readingStoreProvider.overrideWithValue(readingStore),
              readingAnnotationStoreProvider.overrideWithValue(annStore),
              discoverConfigStoreProvider.overrideWithValue(
                MemoryDiscoverConfigStore(),
              ),
              bookSourceControllerProvider.overrideWith((_) => bsMgr),
              pendingRestoreStoreProvider.overrideWithValue(pendingStore),
              dataBackupServiceProvider.overrideWithValue(svc),
              dataBackupControllerProvider.overrideWith((_) => backupCtrl),
            ],
            child: MaterialApp(
              theme: _testTheme(),
              home: DataBackupPage(
                pickBackupArchive: () async => (path: null, bytes: zipBytes),
                shareBackupFile: (_) async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final credSwitch = tester.widget<SwitchListTile>(
          find.byKey(const Key('backup_include_credentials_switch')),
        );
        expect(credSwitch.value, isFalse);

        // 待恢复书源书籍展示了「去登录」按钮
        await tester.scrollUntilVisible(
          find.byKey(const Key('pending_login_z_77')),
          200,
        );
        expect(find.byKey(const Key('pending_login_z_77')), findsOneWidget);

        await tester.scrollUntilVisible(
          find.byKey(const Key('backup_import_button')),
          200,
        );
        await tester.tap(find.byKey(const Key('backup_import_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('backup_import_preview_sheet')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('backup_confirm_import_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('backup_import_preview_sheet')),
          findsNothing,
        );
      },
    );
  });
}
