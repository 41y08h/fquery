import 'package:flutter/widgets.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:fquery_devtools/src/data_tree_view.dart';
import 'package:fquery_devtools/src/formatters.dart';
import 'package:fquery_devtools/src/models.dart';
import 'package:fquery_devtools/src/ui_primitives.dart';

/// Displays metadata, error details, and an interactive data tree for [entry].
class QueryDetailsPane extends StatelessWidget {
  /// Cache entry being inspected.
  final QueryCacheEntry entry;

  /// Current reference timestamp for freshness and relative-time labels.
  final DateTime now;

  /// Theme palette for the details view.
  final FqueryDevtoolsTheme theme;

  /// Optional serializer forwarded to [DataTreeView].
  final FqueryDataSerializer? serializer;

  /// Optional back callback shown on compact single-pane layouts.
  final VoidCallback? onBack;

  /// Creates a [QueryDetailsPane] for [entry].
  const QueryDetailsPane({
    super.key,
    required this.entry,
    required this.now,
    required this.theme,
    this.serializer,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final query = entry.query;
    final status = classifyEntry(entry, now);
    final statusColor = theme.colorForStatus(status);
    final staleText = entry.staleDuration == null
        ? '— (inactive)'
        : formatDurationShort(entry.staleDuration!);

    return ListView(
      key: const ValueKey('fquery_devtools_details_scroll'),
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            if (onBack != null) ...[
              DevtoolsActionButton(
                key: const ValueKey('fquery_devtools_details_back'),
                theme: theme,
                onTap: onBack,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DevtoolsVectorIcon.back(color: theme.textPrimary, size: 12),
                    const SizedBox(width: 4),
                    Text(
                      'Back',
                      style: TextStyle(
                        color: theme.textPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                entry.key.serialized,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: theme.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'monospace',
                  fontFamilyFallback: const ['monospace', 'Consolas', 'Menlo'],
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            const SizedBox(width: 8),
            DevtoolsPill(label: status.label, color: statusColor),
            const SizedBox(width: 6),
            DevtoolsCopyButton(
              text: entry.key.serialized,
              label: 'Copy Key',
              theme: theme,
            ),
          ],
        ),
        if (query.error != null) ...[
          const SizedBox(height: 10),
          _SectionCard(
            title: query.isRefetchError
                ? 'Error Explorer (Refetch Error)'
                : 'Error Explorer',
            accentColor: theme.errorColor,
            theme: theme,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        query.error.runtimeType.toString(),
                        style: TextStyle(
                          color: theme.errorColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    DevtoolsCopyButton(
                      text: query.error.toString(),
                      label: 'Copy Error',
                      theme: theme,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.errorColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: theme.errorColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    query.error.toString(),
                    style: TextStyle(
                      color: theme.textPrimary,
                      fontSize: 12,
                      height: 1.4,
                      fontFamily: 'monospace',
                      fontFamilyFallback: const [
                        'monospace',
                        'Consolas',
                        'Menlo',
                      ],
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        _SectionCard(
          title: 'Query Details',
          theme: theme,
          child: Column(
            children: [
              _MetadataRow(
                label: 'Observers',
                value:
                    '${entry.observerCount} active (${entry.enabledObserverCount} enabled)',
                theme: theme,
              ),
              _MetadataRow(
                label: 'Status',
                value: query.status.name,
                theme: theme,
              ),
              _MetadataRow(
                label: 'Flags',
                value: _formatFlags(query),
                theme: theme,
              ),
              _MetadataRow(
                label: 'Last Updated',
                value: query.dataUpdatedAt == null
                    ? 'Never'
                    : '${formatClockTime(query.dataUpdatedAt)} (${formatRelativeTime(query.dataUpdatedAt, now)})',
                theme: theme,
              ),
              if (query.errorUpdatedAt != null)
                _MetadataRow(
                  label: 'Error Updated',
                  value:
                      '${formatClockTime(query.errorUpdatedAt)} (${formatRelativeTime(query.errorUpdatedAt, now)})',
                  theme: theme,
                ),
              _MetadataRow(
                label: 'Stale Duration',
                value: staleText,
                theme: theme,
              ),
              _MetadataRow(
                label: 'Cache Duration',
                value:
                    '${formatDurationShort(entry.cacheDuration)}${entry.isGcScheduled ? ' (GC scheduled)' : ''}',
                theme: theme,
              ),
              if (query.fetchMeta != null)
                _MetadataRow(
                  label: 'Fetch Direction',
                  value: query.fetchMeta!.direction.name,
                  theme: theme,
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _SectionCard(
          title: 'Data Explorer',
          theme: theme,
          child: query.data == null && query.dataUpdatedAt == null
              ? Text(
                  'No data cached yet.',
                  style: TextStyle(
                    color: theme.textSecondary,
                    fontSize: 12,
                    decoration: TextDecoration.none,
                  ),
                )
              : DataTreeView(
                  value: query.data,
                  theme: theme,
                  serializer: serializer,
                ),
        ),
      ],
    );
  }

  String _formatFlags(Query query) {
    final flags = <String>[
      if (query.isFetching) 'isFetching',
      if (query.isInvalidated) 'isInvalidated',
      if (query.isRefetchError) 'isRefetchError',
    ];
    return flags.isEmpty ? 'none' : flags.join(', ');
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final FqueryDevtoolsTheme theme;
  final Color? accentColor;

  const _SectionCard({
    required this.title,
    required this.child,
    required this.theme,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: accentColor?.withValues(alpha: 0.45) ?? theme.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: accentColor ?? theme.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  final String label;
  final String value;
  final FqueryDevtoolsTheme theme;

  const _MetadataRow({
    required this.label,
    required this.value,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: TextStyle(
                color: theme.textSecondary,
                fontSize: 12,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: theme.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
