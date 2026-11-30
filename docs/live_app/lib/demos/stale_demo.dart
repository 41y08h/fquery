import 'package:flutter/cupertino.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_live_demos/mock_api.dart';

class StaleDemoScreen extends StatefulWidget {
  const StaleDemoScreen({super.key});

  @override
  State<StaleDemoScreen> createState() => _StaleDemoScreenState();
}

class _StaleDemoScreenState extends State<StaleDemoScreen> {
  bool isMounted = true;
  int staleSeconds = 6;
  bool failNextRefresh = false;

  @override
  Widget build(BuildContext context) {
    final cache = CacheProvider.get(context);
    final api = LiveMockApi.instance;
    api.failNextStaleRefresh = failNextRefresh;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      children: [
        Row(
          children: [
            Expanded(
              child: CupertinoButton.filled(
                padding: const EdgeInsets.symmetric(vertical: 10),
                onPressed: () => setState(() => isMounted = !isMounted),
                child: Text(
                  isMounted ? 'Unmount Screen' : 'Re-mount Screen',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
            const SizedBox(width: 8),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: CupertinoColors.systemGrey5,
              onPressed: () {
                cache.invalidateQueries<List<String>, Exception>(
                  ['stale-todos'],
                );
                setState(() {});
              },
              child: const Text(
                'Invalidate',
                style: TextStyle(fontSize: 13, color: CupertinoColors.label),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: CupertinoColors.systemBackground.resolveFrom(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: CupertinoColors.separator.resolveFrom(context),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'staleDuration:',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CupertinoSlidingSegmentedControl<int>(
                      groupValue: staleSeconds,
                      children: const {
                        0: Text('0s', style: TextStyle(fontSize: 12)),
                        6: Text('6s', style: TextStyle(fontSize: 12)),
                      },
                      onValueChanged: (v) {
                        if (v != null) setState(() => staleSeconds = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Fail next background refresh',
                    style: TextStyle(fontSize: 13),
                  ),
                  CupertinoSwitch(
                    key: const ValueKey('stale_fail_switch'),
                    value: failNextRefresh,
                    onChanged: (v) {
                      setState(() {
                        failNextRefresh = v;
                        api.failNextStaleRefresh = v;
                      });
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!isMounted)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: CupertinoColors.systemBackground.resolveFrom(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: CupertinoColors.separator.resolveFrom(context),
              ),
            ),
            child: const Text(
              'Widget unmounted — cached data remains stored in QueryCache. Tap "Re-mount Screen" to see instant render vs background refresh.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: CupertinoColors.secondaryLabel,
              ),
            ),
          )
        else
          _StaleTodosSubscriber(
            staleDuration: Duration(seconds: staleSeconds),
            onSettledUi: () {
              if (mounted && failNextRefresh != api.failNextStaleRefresh) {
                setState(() => failNextRefresh = api.failNextStaleRefresh);
              }
            },
          ),
      ],
    );
  }
}

class _StaleTodosSubscriber extends HookWidget {
  final Duration staleDuration;
  final VoidCallback onSettledUi;

  const _StaleTodosSubscriber({
    required this.staleDuration,
    required this.onSettledUi,
  });

  @override
  Widget build(BuildContext context) {
    final api = LiveMockApi.instance;
    final todos = useQuery<List<String>, Exception>(
      ['stale-todos'],
      () async {
        try {
          return await api.fetchStaleTodos();
        } finally {
          Future<void>.microtask(onSettledUi);
        }
      },
      context: context,
      staleDuration: staleDuration,
      retryCount: 0,
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CupertinoColors.systemBackground.resolveFrom(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: CupertinoColors.separator.resolveFrom(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Todos Observer',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              if (todos.isFetching) ...[
                const CupertinoActivityIndicator(radius: 7),
                const SizedBox(width: 6),
              ],
              Text(
                'Calls: ${api.staleFetchCount}',
                style: const TextStyle(
                  fontSize: 12,
                  color: CupertinoColors.secondaryLabel,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (todos.isLoading && todos.data == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (todos.isError && todos.data == null)
            Text(
              '${todos.error}',
              style: const TextStyle(
                fontSize: 13,
                color: CupertinoColors.systemRed,
              ),
            )
          else ...[
            if (todos.isRefetchError)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Refresh failed (stale data preserved): ${todos.error}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: CupertinoColors.systemOrange,
                  ),
                ),
              ),
            for (final item in todos.data ?? const <String>[])
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('• $item', style: const TextStyle(fontSize: 14)),
              ),
          ],
        ],
      ),
    );
  }
}
