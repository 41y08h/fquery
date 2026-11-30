import 'package:flutter/cupertino.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_live_demos/mock_api.dart';

class RetryDemoScreen extends StatefulHookWidget {
  const RetryDemoScreen({super.key});

  @override
  State<RetryDemoScreen> createState() => _RetryDemoScreenState();
}

class _RetryDemoScreenState extends State<RetryDemoScreen> {
  bool isEnabled = true;

  @override
  Widget build(BuildContext context) {
    final api = LiveMockApi.instance;
    final query = useQuery<String, Exception>(
      ['retry-flaky'],
      api.fetchFlakyData,
      context: context,
      enabled: isEnabled,
      retryCount: 2,
      retryDelay: const Duration(milliseconds: 1100),
      refetchOnMount: RefetchOnMount.never,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      children: [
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
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Observer enabled (cancel mid-retry if off)',
                    style: TextStyle(fontSize: 13),
                  ),
                  CupertinoSwitch(
                    key: const ValueKey('retry_enabled_switch'),
                    value: isEnabled,
                    onChanged: (v) => setState(() => isEnabled = v),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  CupertinoButton.filled(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    onPressed: () {
                      setState(() {
                        isEnabled = true;
                        api.flakyFailuresRemaining = 2;
                      });
                      query.refetch();
                    },
                    child: const Text(
                      'Simulate 2 Errors -> Recover',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    color: CupertinoColors.systemGrey5,
                    onPressed: () {
                      setState(() {
                        isEnabled = true;
                        api.flakyFailuresRemaining = 5;
                      });
                      query.refetch();
                    },
                    child: const Text(
                      'Exhaust Retries',
                      style: TextStyle(
                        fontSize: 12,
                        color: CupertinoColors.label,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (query.isFetching) ...[
                    const CupertinoActivityIndicator(radius: 7),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      !isEnabled
                          ? 'Observer paused/cancelled (enabled: false)'
                          : query.isFetching
                              ? 'RetryResolver active (server calls: ${api.retryAttemptCounter})...'
                              : query.isError
                                  ? '${query.error}'
                                  : (query.data ?? 'Ready'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: query.isError
                            ? CupertinoColors.systemRed
                            : CupertinoColors.label,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
