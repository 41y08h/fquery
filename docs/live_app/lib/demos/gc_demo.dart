import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_live_demos/mock_api.dart';

class GcDemoScreen extends StatefulWidget {
  const GcDemoScreen({super.key});

  @override
  State<GcDemoScreen> createState() => _GcDemoScreenState();
}

class _GcDemoScreenState extends State<GcDemoScreen> {
  bool mountA = true;
  bool mountB = true;
  Timer? pollTimer;

  @override
  void initState() {
    super.initState();
    pollTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    pollTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cache = CacheProvider.get(context);
    final queryKey = QueryKey<String, Exception>(['gc-profile']);
    final cached = cache.getQueryData<String, Exception>(['gc-profile']);
    final existsInCache = cache.queries.containsKey(queryKey);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      children: [
        Row(
          children: [
            Expanded(
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(vertical: 10),
                color: mountA
                    ? CupertinoColors.activeBlue
                    : CupertinoColors.systemGrey5,
                onPressed: () => setState(() => mountA = !mountA),
                child: Text(
                  mountA ? 'Unmount A (4s)' : 'Mount A (4s)',
                  style: TextStyle(
                    fontSize: 12,
                    color: mountA
                        ? CupertinoColors.white
                        : CupertinoColors.label,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(vertical: 10),
                color: mountB
                    ? CupertinoColors.activeBlue
                    : CupertinoColors.systemGrey5,
                onPressed: () => setState(() => mountB = !mountB),
                child: Text(
                  mountB ? 'Unmount B (8s)' : 'Mount B (8s)',
                  style: TextStyle(
                    fontSize: 12,
                    color: mountB
                        ? CupertinoColors.white
                        : CupertinoColors.label,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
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
                    'QueryCache Slot ["gc-profile"]',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  Text(
                    existsInCache ? 'In Memory' : 'Purged by GC',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: existsInCache
                          ? CupertinoColors.systemGreen
                          : CupertinoColors.systemGrey,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Cached data: ${cached ?? 'null'}',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(
                !mountA && !mountB && existsInCache
                    ? 'No active observers — waiting for 8s GC timer (re-mount before expiry to cancel!).'
                    : existsInCache
                        ? 'Pinned while at least one observer stays mounted (longest duration 8s wins).'
                        : 'Entry removed cleanly after cacheDuration elapsed.',
                style: const TextStyle(
                  fontSize: 12,
                  color: CupertinoColors.secondaryLabel,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (mountA)
          const _GcObserverTile(
            label: 'Observer A',
            cacheDuration: Duration(seconds: 4),
          ),
        if (mountA && mountB) const SizedBox(height: 8),
        if (mountB)
          const _GcObserverTile(
            label: 'Observer B',
            cacheDuration: Duration(seconds: 8),
          ),
      ],
    );
  }
}

class _GcObserverTile extends HookWidget {
  final String label;
  final Duration cacheDuration;

  const _GcObserverTile({
    required this.label,
    required this.cacheDuration,
  });

  @override
  Widget build(BuildContext context) {
    final profile = useQuery<String, Exception>(
      ['gc-profile'],
      LiveMockApi.instance.fetchGcProfile,
      context: context,
      cacheDuration: cacheDuration,
      staleDuration: const Duration(seconds: 30),
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CupertinoColors.systemBackground.resolveFrom(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: CupertinoColors.separator.resolveFrom(context),
        ),
      ),
      child: Row(
        children: [
          Text(
            '$label (${cacheDuration.inSeconds}s)',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          if (profile.isFetching)
            const CupertinoActivityIndicator(radius: 7)
          else
            Text(
              profile.data ?? 'Idle',
              style: const TextStyle(fontSize: 12),
            ),
        ],
      ),
    );
  }
}
