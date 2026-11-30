import 'package:flutter/cupertino.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_live_demos/mock_api.dart';

final infiniteDemoOptions = InfiniteQueryOptions<DemoPage, Exception, int>(
  queryKey: QueryKey(['infinite-feed']),
  queryFn: LiveMockApi.instance.fetchPage,
  initialPageParam: 5,
  maxPages: 3,
  getNextPageParam: (lastPage, allPages, lastPageParam, allPageParams) {
    return lastPage.hasMore ? lastPageParam + 1 : null;
  },
  getPreviousPageParam:
      (firstPage, allPages, firstPageParam, allPageParams) {
    return firstPage.hasPrevious ? firstPageParam - 1 : null;
  },
  refetchOnMount: RefetchOnMount.never,
);

class InfiniteDemoScreen extends StatefulWidget {
  const InfiniteDemoScreen({super.key});

  @override
  State<InfiniteDemoScreen> createState() => _InfiniteDemoScreenState();
}

class _InfiniteDemoScreenState extends State<InfiniteDemoScreen> {
  @override
  Widget build(BuildContext context) {
    final api = LiveMockApi.instance;

    return InfiniteQueryBuilder<DemoPage, Exception, int>(
      infiniteDemoOptions,
      builder: (context, items) {
        final pageParams = items.data?.pageParams ?? const <int>[];
        final contents = items.data?.pages
                .map((p) => p.items)
                .expand((e) => e)
                .toList() ??
            const <String>[];

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Loaded pages: ${pageParams.isEmpty ? 'none' : pageParams.join(', ')} (max 3)',
                          style: const TextStyle(
                            fontSize: 13,
                            color: CupertinoColors.secondaryLabel,
                          ),
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(24, 24),
                        onPressed: () {
                          setState(() => api.failNextPage = !api.failNextPage);
                        },
                        child: Icon(
                          api.failNextPage
                              ? CupertinoIcons.exclamationmark_circle_fill
                              : CupertinoIcons.exclamationmark_circle,
                          size: 18,
                          color: api.failNextPage
                              ? CupertinoColors.systemRed
                              : CupertinoColors.secondaryLabel,
                        ),
                      ),
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(24, 24),
                        onPressed: items.isFetching ? null : items.refetch,
                        child: const Icon(CupertinoIcons.refresh, size: 17),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: CupertinoButton(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          color: CupertinoColors.systemGrey5,
                          onPressed: items.hasPreviousPage &&
                                  !items.isFetchingPreviousPage
                              ? items.fetchPreviousPage
                              : null,
                          child: Text(
                            items.hasPreviousPage
                                ? '← Page ${pageParams.first - 1}'
                                : 'At Min Page',
                            style: const TextStyle(
                              fontSize: 13,
                              color: CupertinoColors.label,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: CupertinoButton(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          color: CupertinoColors.activeBlue,
                          onPressed: items.hasNextPage &&
                                  !items.isFetchingNextPage
                              ? items.fetchNextPage
                              : null,
                          child: Text(
                            items.hasNextPage && pageParams.isNotEmpty
                                ? 'Page ${pageParams.last + 1} →'
                                : (items.hasNextPage ? 'Next →' : 'At Max Page'),
                            style: const TextStyle(
                              fontSize: 13,
                              color: CupertinoColors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (items.isError && items.error != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${items.error}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: CupertinoColors.systemRed,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: items.isLoading
                  ? const Center(child: CupertinoActivityIndicator())
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 72),
                      itemCount: contents.length,
                      itemBuilder: (context, index) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          decoration: BoxDecoration(
                            color: CupertinoColors.systemBackground
                                .resolveFrom(context),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: CupertinoListTile(
                            title: Text(
                              contents[index],
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
