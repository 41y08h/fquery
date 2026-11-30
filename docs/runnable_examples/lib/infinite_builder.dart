// pubspec.yaml: fquery
// Run: flutter run
import 'package:flutter/material.dart';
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

final feedOptions = InfiniteQueryOptions<FeedPage, Exception, int>(
  queryKey: QueryKey(['infinite-feed']),
  queryFn: api.fetchPage,
  initialPageParam: 5,
  maxPages: 3,
  getNextPageParam: (lastPage, _, lastParam, __) =>
      lastPage.hasMore ? lastParam + 1 : null,
  getPreviousPageParam: (firstPage, _, firstParam, __) =>
      firstPage.hasPrevious ? firstParam - 1 : null,
  refetchOnMount: RefetchOnMount.never,
);

void main() {
  runApp(
    CacheProvider(
      cache: queryCache,
      child: const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: InfiniteBuilderPage(),
      ),
    ),
  );
}

class InfiniteBuilderPage extends StatelessWidget {
  const InfiniteBuilderPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Infinite Scroll (maxPages: 3)')),
      body: InfiniteQueryBuilder<FeedPage, Exception, int>(
        feedOptions,
        builder: (context, items) {
          final pages = items.data?.pageParams ?? const <int>[];
          final rows = items.data?.pages.expand((p) => p.items).toList() ??
              const <String>[];
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    OutlinedButton(
                      onPressed:
                          items.hasPreviousPage && !items.isFetchingPreviousPage
                              ? items.fetchPreviousPage
                              : null,
                      child: Text(
                        items.hasPreviousPage
                            ? '← Page ${pages.first - 1}'
                            : 'Min',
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
          );
        },
      ),
    );
  }
}
