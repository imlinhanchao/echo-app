import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'backup_models.dart';

/// 导入备份后「待重新下载的书源书籍」持久化接口。
abstract class PendingRestoreStore {
  Future<List<PendingRestoreBook>> readAll();
  Future<void> writeAll(List<PendingRestoreBook> items);
  Future<void> clear();
}

/// 基于应用文档目录 `echo_pending_restore_books.json` 的持久化待恢复书单。
///
/// 写操作串行排队并通过 `.tmp` 临时文件原子替换落盘；在无平台路径权限的
/// 单元测试环境下自动降级为内存存储。
class PersistentPendingRestoreStore implements PendingRestoreStore {
  PersistentPendingRestoreStore({Directory? rootDirOverride})
    : _rootDirOverride = rootDirOverride;

  static const String _fileName = 'echo_pending_restore_books.json';

  final Directory? _rootDirOverride;
  List<PendingRestoreBook> _memoryFallback = const <PendingRestoreBook>[];
  Directory? _cachedRoot;
  bool _useMemoryFallback = false;
  Future<void> _opChain = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _opChain = _opChain.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<Directory?> _ensureRoot() async {
    if (_useMemoryFallback) return null;
    if (_cachedRoot != null) return _cachedRoot;
    try {
      final dir = _rootDirOverride ?? await getApplicationDocumentsDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cachedRoot = dir;
      return dir;
    } catch (_) {
      _useMemoryFallback = true;
      return null;
    }
  }

  File _file(Directory root) => File(p.join(root.path, _fileName));

  @override
  Future<List<PendingRestoreBook>> readAll() {
    return _serialized(() async {
      final root = await _ensureRoot();
      if (root == null) return _memoryFallback;
      final file = _file(root);
      if (!await file.exists()) return const <PendingRestoreBook>[];
      try {
        final raw = await file.readAsString();
        if (raw.trim().isEmpty) return const <PendingRestoreBook>[];
        final decoded = jsonDecode(raw);
        if (decoded is! List) return const <PendingRestoreBook>[];
        final list = decoded
            .whereType<Map>()
            .map((e) => PendingRestoreBook.fromJson(e.cast<String, dynamic>()))
            .where(
              (item) =>
                  item.id.isNotEmpty &&
                  item.provider.isNotEmpty &&
                  item.providerBookId.isNotEmpty,
            )
            .toList(growable: false);
        return List<PendingRestoreBook>.unmodifiable(list);
      } catch (_) {
        return const <PendingRestoreBook>[];
      }
    });
  }

  @override
  Future<void> writeAll(List<PendingRestoreBook> items) {
    return _serialized(() async {
      final snapshot = List<PendingRestoreBook>.unmodifiable(items);
      final root = await _ensureRoot();
      if (root == null) {
        _memoryFallback = snapshot;
        return;
      }
      final file = _file(root);
      if (snapshot.isEmpty) {
        if (await file.exists()) {
          await file.delete();
        }
        return;
      }
      final tmp = File('${file.path}.tmp');
      final payload = jsonEncode(
        snapshot.map((e) => e.toJson()).toList(growable: false),
      );
      await tmp.writeAsString(payload, flush: true);
      try {
        await tmp.rename(file.path);
      } on FileSystemException {
        if (await file.exists()) {
          await file.delete();
        }
        await tmp.rename(file.path);
      }
    });
  }

  @override
  Future<void> clear() => writeAll(const <PendingRestoreBook>[]);
}

/// 纯内存待恢复书单（单元测试用）。
class MemoryPendingRestoreStore implements PendingRestoreStore {
  List<PendingRestoreBook> _items = const <PendingRestoreBook>[];

  @override
  Future<List<PendingRestoreBook>> readAll() async => _items;

  @override
  Future<void> writeAll(List<PendingRestoreBook> items) async {
    _items = List<PendingRestoreBook>.unmodifiable(items);
  }

  @override
  Future<void> clear() async {
    _items = const <PendingRestoreBook>[];
  }
}
