// pubspec.yaml: fquery, flutter_hooks
// Run: flutter run
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:fquery/fquery.dart';

class FeedPage {
  final int page;
  final bool hasMore;
  final bool hasPrevious;
  final List<String> items;
  const FeedPage({
    required this.page,
    required this.hasMore,
    required this.hasPrevious,
    required this.items,
  });
}

class MockFeedApi {
  Future<FeedPage> fetchPage(int page) async {
    await Future<void>.delayed(const Duration(milliseconds: 450));
    final start = (page - 1) * 4 + 1;
    return FeedPage(
      page: page,
      hasPrevious: page > 1,
      hasMore: page < 10,
      items: List<String>.generate(4, (i) => 'Page $page · Item #${start + i}'),
    );
  }
}

final queryCache = QueryCache();
final api = MockFeedApi();

void main() {
  runApp(
    CacheProvider(
      cache: queryCache,
      child: const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: InfiniteHooksPage(),
      ),
    ),
  );
}

class InfiniteHooksPage extends HookWidget {
  const InfiniteHooksPage({super.key});

  @override
  Widget build(BuildContext context) {
    final items = useInfiniteQuery<FeedPage, Exception, int>(
      ['infinite-feed'],
      api.fetchPage,
      context: context,
      initialPageParam: 5,
      maxPages: 3,
      getNextPageParam: (lastPage, _, lastParam, __) =>
          lastPage.hasMore ? lastParam + 1 : null,
      getPreviousPageParam: (firstPage, _, firstParam, __) =>
          firstPage.hasPrevious ? firstParam - 1 : null,
      refetchOnMount: RefetchOnMount.never,
    );

    final pages = items.data?.pageParams ?? const <int>[];
    final rows =
        items.data?.pages.expand((p) => p.items).toList() ?? const <String>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Infinite Scroll (maxPages: 3)')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                OutlinedButton(
                  onPressed: items.hasPreviousPage && !items.isFetchingPreviousPage
                      ? items.fetchPreviousPage
                      : null,
                  child: Text(
                    items.hasPreviousPage ? '← Page ${pages.first - 1}' : 'Min',
                  ),
                ),
                const Spacer(),
                Text('Pages: ${pages.join(', ')}'),
                const Spacer(),
                FilledButton(
                  onPressed: items.hasNextPage && !items.isFetchingNextPage
                      ? items.fetchNextPage
                      : null,
                  child: Text(
                    items.hasNextPage && pages.isNotEmpty
                        ? 'Page ${pages.last + 1} →'
                        : 'Max',
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: items.isLoading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, i) => ListTile(title: Text(rows[i])),
                  ),
          ),
        ],
      ),
    );
  }
}
