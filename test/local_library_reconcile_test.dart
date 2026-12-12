import 'dart:convert';
import 'dart:io';

import 'package:echo/core/books/local_library_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('首次加载把被中断的转换任务标为 failed，避免永远「转换中 0%」', () async {
    final tmp = await Directory.systemTemp.createTemp('echo_reconcile_');
    addTearDown(() => tmp.delete(recursive: true));
    final index = File(p.join(tmp.path, 'index.json'));
    await index.writeAsString(
      jsonEncode(<String, dynamic>{
        'next_book_id': 2,
        'next_audiobook_id': 2,
        'books': <dynamic>[],
        'audiobooks': <dynamic>[
          <String, dynamic>{
            'id': 1,
            'book_id': 1,
            'book_title': '测试书',
            'model': 'melo',
            'voice': 'v',
            'speed': 1.0,
            'status': 'running',
            'progress': 0,
            'error': '',
            'format': 'm4a',
            'duration_s': 0,
            'size_bytes': 0,
            'segments': 0,
            'chars': 0,
            'audio_url': '',
            'srt_url': '',
            'chapters_url': '',
          },
        ],
      }),
    );

    final store = LocalLibraryStore(rootDir: tmp);
    await store.ensureLoaded();
    final audiobooks = await store.listAudiobooks();
    expect(audiobooks, hasLength(1));
    expect(audiobooks.single.status, 'failed');
    expect(audiobooks.single.error, isNotEmpty);

    // 再次加载不应重复改写
    final store2 = LocalLibraryStore(rootDir: tmp);
    await store2.ensureLoaded();
    expect((await store2.listAudiobooks()).single.status, 'failed');
  });
}
