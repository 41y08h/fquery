import 'package:flutter/cupertino.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_live_demos/mock_api.dart';

class DependentDemoScreen extends StatefulWidget {
  const DependentDemoScreen({super.key});

  @override
  State<DependentDemoScreen> createState() => _DependentDemoScreenState();
}

class _DependentDemoScreenState extends State<DependentDemoScreen> {
  int tab = 0;
  int? selectedUserId;

  @override
  Widget build(BuildContext context) {
    final cache = CacheProvider.get(context);
    final api = LiveMockApi.instance;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      children: [
        CupertinoSlidingSegmentedControl<int>(
          groupValue: tab,
          children: const {
            0: Text('Deduplication', style: TextStyle(fontSize: 12)),
            1: Text('Dependent (enabled)', style: TextStyle(fontSize: 12)),
          },
          onValueChanged: (v) {
            if (v != null) setState(() => tab = v);
          },
        ),
        const SizedBox(height: 12),
        if (tab == 0) ...[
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
                    const Expanded(
                      child: Text(
                        'Two sibling observers sharing ["shared-user"]',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      color: CupertinoColors.systemGrey5,
                      onPressed: () {
                        cache.invalidateQueries<String, Exception>(
                          ['shared-user'],
                          exact: true,
                        );
                      },
                      child: const Text(
                        'Refetch Both',
                        style: TextStyle(
                          fontSize: 12,
                          color: CupertinoColors.label,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const _SharedObserverCard(title: 'Widget A (Header)'),
                const SizedBox(height: 8),
                const _SharedObserverCard(title: 'Widget B (Card)'),
              ],
            ),
          ),
        ] else ...[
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
                const Text(
                  'Pick a user to unlock the dependent tasks query:',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                QueryBuilder<List<DemoUser>, Exception>(
                  options: QueryOptions(
                    queryKey: QueryKey(['demo-users']),
                    queryFn: api.fetchUsers,
                    staleDuration: const Duration(minutes: 2),
                  ),
                  builder: (context, usersQuery) {
                    if (usersQuery.isLoading) {
                      return const CupertinoActivityIndicator();
                    }
                    final users = usersQuery.data ?? const <DemoUser>[];
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _ChoiceChip(
                          label: 'None',
                          active: selectedUserId == null,
                          onTap: () => setState(() => selectedUserId = null),
                        ),
                        for (final u in users)
                          _ChoiceChip(
                            label: u.name,
                            active: selectedUserId == u.id,
                            onTap: () => setState(() => selectedUserId = u.id),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                _DependentNotesCard(userId: selectedUserId),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SharedObserverCard extends HookWidget {
  final String title;

  const _SharedObserverCard({required this.title});

  @override
  Widget build(BuildContext context) {
    final user = useQuery<String, Exception>(
      ['shared-user'],
      LiveMockApi.instance.fetchSharedUser,
      context: context,
      staleDuration: Duration.zero,
    );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: CupertinoColors.secondarySystemGroupedBackground,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          if (user.isFetching)
            const CupertinoActivityIndicator(radius: 7)
          else
            Text(
              user.data ?? 'Idle',
              style: const TextStyle(fontSize: 12),
            ),
        ],
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ChoiceChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      minimumSize: const Size(24, 24),
      color: active ? CupertinoColors.activeBlue : CupertinoColors.systemGrey5,
      onPressed: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: active ? CupertinoColors.white : CupertinoColors.label,
        ),
      ),
    );
  }
}

class _DependentNotesCard extends HookWidget {
  final int? userId;

  const _DependentNotesCard({required this.userId});

  @override
  Widget build(BuildContext context) {
    final id = userId;
    final notes = useQuery<List<String>, Exception>(
      ['user-notes', id ?? 'none'],
      () => LiveMockApi.instance.fetchNotesForUser(id ?? 0),
      context: context,
      enabled: id != null,
      staleDuration: const Duration(seconds: 20),
    );

    if (id == null) {
      return const Text(
        'Paused (enabled: false) — waiting for user selection.',
        style: TextStyle(fontSize: 13, color: CupertinoColors.secondaryLabel),
      );
    }

    if (notes.isLoading && notes.isFetching) {
      return const CupertinoActivityIndicator();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in notes.data ?? const <String>[])
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('• $item', style: const TextStyle(fontSize: 13)),
          ),
      ],
    );
  }
}
