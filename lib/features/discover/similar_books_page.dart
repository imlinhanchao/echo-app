import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models.dart';
import '../../core/book_sources/book_source_manager.dart';
import '../../core/discover/discover_models.dart';
import '../../design/book_cover.dart';
import '../../design/echo_ambient.dart';
import '../../design/echo_metrics.dart';
import '../../design/echo_tokens.dart';
import 'discover_book_detail_sheet.dart';

/// 打开基于指定图书的 Z-Recommended 相似推荐页。
Future<void> openSimilarBooksPage(
  BuildContext context, {
  required String providerId,
  required String seedRef,
  required String seedTitle,
  String seedAuthor = '',
  Map<String, String> imageHeaders = const <String, String>{},
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => SimilarBooksPage(
        providerId: providerId,
        seedRef: seedRef,
        seedTitle: seedTitle,
        seedAuthor: seedAuthor,
        imageHeaders: imageHeaders,
      ),
    ),
  );
}

/// 基于单本书的 Z-Recommended 相似推荐列表页。
class SimilarBooksPage extends ConsumerStatefulWidget {
  const SimilarBooksPage({
    super.key,
    required this.providerId,
    required this.seedRef,
    required this.seedTitle,
    this.seedAuthor = '',
    this.imageHeaders = const <String, String>{},
  });

  final String providerId;
  final String seedRef;
  final String seedTitle;
  final String seedAuthor;
  final Map<String, String> imageHeaders;

  @override
  ConsumerState<SimilarBooksPage> createState() => _SimilarBooksPageState();
}

class _SimilarBooksPageState extends ConsumerState<SimilarBooksPage> {
  bool _loading = true;
  String? _error;
  List<SearchBook> _books = const <SearchBook>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final books = await ref
          .read(bookSourceControllerProvider.notifier)
          .getSimilarBooks(
            providerId: widget.providerId,
            ref: widget.seedRef,
          );
      if (!mounted) return;
      setState(() {
        _books = books;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '获取相似推荐失败：$e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Z-Recommended 相似推荐'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: EchoAmbientBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            EchoMetrics.pagePadding,
            EchoMetrics.space1,
            EchoMetrics.pagePadding,
            EchoMetrics.space3,
          ),
          children: [
            _SurfaceBox(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '基于以下图书推荐',
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.seedTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (widget.seedAuthor.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.seedAuthor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: EchoMetrics.space2),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              _SurfaceBox(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      _error!,
                      style: textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('重试'),
                    ),
                  ],
                ),
              )
            else if (_books.isEmpty)
              _SurfaceBox(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    '暂无相关推荐图书',
                    style: textTheme.bodyMedium?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              )
            else
              for (final b in _books) ...[
                _SimilarBookCard(
                  book: b,
                  providerId: widget.providerId,
                  imageHeaders: widget.imageHeaders,
                ),
                const SizedBox(height: EchoMetrics.space1),
              ],
          ],
        ),
      ),
    );
  }
}

class _SurfaceBox extends StatelessWidget {
  const _SurfaceBox({
    required this.child,
    this.padding = EdgeInsets.zero,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    return Material(
      color: tokens.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: echoHairlineColor(context), width: 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class _SimilarBookCard extends StatelessWidget {
  const _SimilarBookCard({
    required this.book,
    required this.providerId,
    required this.imageHeaders,
  });

  final SearchBook book;
  final String providerId;
  final Map<String, String> imageHeaders;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<EchoTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    final author = book.authors.join(' / ');
    final meta = <String>[
      if (book.format.isNotEmpty) book.format.toUpperCase(),
      if (book.size.isNotEmpty) book.size,
      if (book.year.isNotEmpty) book.year,
    ].join(' · ');

    return _SurfaceBox(
      onTap: () {
        openDiscoverBookDetailPage(
          context,
          book: DiscoverBook(
            title: book.title,
            author: author,
            publisher: book.publisher,
            year: book.year,
            meta: meta,
            summary: book.description,
            isbn: book.isbn,
            coverUrl: book.coverUrl,
            detailUrl: book.sourceUrl,
            sourceId: 'book_source:$providerId',
            bookSourceId: providerId,
            bookRef: book.ref,
            format: book.format,
            size: book.size,
            imageHeaders: imageHeaders,
          ),
          searchAvailable: true,
        );
      },
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BookCover(
            url: book.coverUrl,
            headers: imageHeaders,
            title: book.title,
            author: author,
            width: 56,
            height: 80,
            borderRadius: 8,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    color: tokens.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (author.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            color: tokens.textSecondary,
          ),
        ],
      ),
    );
  }
}
