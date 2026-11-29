import 'package:flutter/widgets.dart';
import 'package:fquery_core/devtools.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:fquery_devtools/src/data_tree_view.dart';
import 'package:fquery_devtools/src/formatters.dart';
import 'package:fquery_devtools/src/models.dart';
import 'package:fquery_devtools/src/ui_primitives.dart';

/// Displays actions, metadata, error details, and an interactive data tree
/// for a cached query [entry].
class QueryDetailsPane extends StatefulWidget {
  /// Cache backing query actions, simulations, and data updates.
  final QueryCache cache;

  /// Cache entry being inspected.
  final QueryCacheEntry entry;

  /// Current reference timestamp for freshness and relative-time labels.
  final DateTime now;

  /// Theme palette for the details view.
  final FqueryDevtoolsTheme theme;

  /// Optional serializer forwarded to [DataTreeView].
  final FqueryDataSerializer? serializer;

  /// Optional deserializer forwarded to [DataTreeView] for inline edits.
  final FqueryDataDeserializer? deserializer;

  /// Optional back callback shown on compact single-pane layouts.
  final VoidCallback? onBack;

  /// Creates a [QueryDetailsPane] for [entry].
  const QueryDetailsPane({
    super.key,
    required this.cache,
    required this.entry,
    required this.now,
    required this.theme,
    this.serializer,
    this.deserializer,
    this.onBack,
  });

  @override
  State<QueryDetailsPane> createState() => _QueryDetailsPaneState();
}

class _QueryDetailsPaneState extends State<QueryDetailsPane> {
  String? _actionMessage;

  @override
  void didUpdateWidget(covariant QueryDetailsPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.key != widget.entry.key) {
      _actionMessage = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final query = entry.query;
    final theme = widget.theme;
    final now = widget.now;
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
            if (widget.onBack != null) ...[
              DevtoolsActionButton(
                key: const ValueKey('fquery_devtools_details_back'),
                theme: theme,
                onTap: widget.onBack,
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
        const SizedBox(height: 10),
        DevtoolsSectionCard(
          title: 'Actions',
          theme: theme,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _ActionLabelButton(
                    buttonKey: const ValueKey('fquery_devtools_action_refetch'),
                    label: 'Refetch',
                    color: theme.fetchingColor,
                    theme: theme,
                    onTap: entry.enabledObserverCount > 0
                        ? () {
                            setState(() => _actionMessage = null);
                            widget.cache.refetchQuery(entry.key);
                          }
                        : null,
                  ),
                  _ActionLabelButton(
                    buttonKey:
                        const ValueKey('fquery_devtools_action_invalidate'),
                    label: 'Invalidate',
                    color: theme.staleColor,
                    theme: theme,
                    onTap: () {
                      setState(() => _actionMessage = null);
                      widget.cache.invalidateQuery(entry.key);
                    },
                  ),
                  _ActionLabelButton(
                    buttonKey: const ValueKey('fquery_devtools_action_reset'),
                    label: 'Reset',
                    color: theme.textPrimary,
                    theme: theme,
                    onTap: () {
                      setState(() => _actionMessage = null);
                      widget.cache.resetQuery(entry.key);
                    },
                  ),
                  _ActionLabelButton(
                    buttonKey: const ValueKey('fquery_devtools_action_remove'),
                    label: 'Remove',
                    color: theme.errorColor,
                    theme: theme,
                    onTap: () {
                      setState(() => _actionMessage = null);
                      widget.cache.removeQuery(entry.key);
                    },
                  ),
                  _ActionLabelButton(
                    buttonKey: const ValueKey(
                      'fquery_devtools_action_toggle_enabled',
                    ),
                    label: entry.enabledObserverCount > 0
                        ? 'Disable'
                        : 'Enable',
                    color: theme.pausedColor,
                    theme: theme,
                    isSelected:
                        entry.observerCount > 0 &&
                        entry.enabledObserverCount == 0,
                    onTap: entry.observerCount > 0
                        ? () {
                            setState(() => _actionMessage = null);
                            widget.cache.toggleQueryEnabled(entry.key);
                          }
                        : null,
                  ),
                  _ActionLabelButton(
                    buttonKey:
                        const ValueKey('fquery_devtools_action_simulate_loading'),
                    label: entry.isSimulatedLoading
                        ? 'Restore Loading'
                        : 'Trigger Loading',
                    color: theme.pausedColor,
                    theme: theme,
                    isSelected: entry.isSimulatedLoading,
                    onTap: () {
                      setState(() => _actionMessage = null);
                      widget.cache.toggleSimulateLoading(entry.key);
                    },
                  ),
                  _ActionLabelButton(
                    buttonKey:
                        const ValueKey('fquery_devtools_action_simulate_error'),
                    label: entry.isSimulatedError
                        ? 'Restore Error'
                        : 'Trigger Error',
                    color: theme.errorColor,
                    theme: theme,
                    isSelected: entry.isSimulatedError,
                    onTap: () {
                      final err = widget.cache.toggleSimulateError(entry.key);
                      setState(() => _actionMessage = err);
                    },
                  ),
                ],
              ),
              if (_actionMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _actionMessage!,
                  style: TextStyle(
                    color: theme.errorColor,
                    fontSize: 11,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (query.error != null) ...[
          const SizedBox(height: 10),
          DevtoolsErrorCard(
            title: query.isRefetchError
                ? 'Error Explorer (Refetch Error)'
                : 'Error Explorer',
            error: query.error!,
            theme: theme,
          ),
        ],
        const SizedBox(height: 10),
        DevtoolsSectionCard(
          title: 'Query Details',
          theme: theme,
          child: Column(
            children: [
              DevtoolsMetadataRow(
                label: 'Observers',
                value:
                    '${entry.observerCount} active (${entry.enabledObserverCount} enabled)',
                theme: theme,
              ),
              DevtoolsMetadataRow(
                label: 'Status',
                value: query.status.name,
                theme: theme,
              ),
              DevtoolsMetadataRow(
                label: 'Flags',
                value: _formatFlags(entry),
                theme: theme,
              ),
              DevtoolsMetadataRow(
                label: 'Last Updated',
                value: query.dataUpdatedAt == null
                    ? 'Never'
                    : '${formatClockTime(query.dataUpdatedAt)} (${formatRelativeTime(query.dataUpdatedAt, now)})',
                theme: theme,
              ),
              if (query.errorUpdatedAt != null)
                DevtoolsMetadataRow(
                  label: 'Error Updated',
                  value:
                      '${formatClockTime(query.errorUpdatedAt)} (${formatRelativeTime(query.errorUpdatedAt, now)})',
                  theme: theme,
                ),
              DevtoolsMetadataRow(
                label: 'Stale Duration',
                value: staleText,
                theme: theme,
              ),
              DevtoolsMetadataRow(
                label: 'Cache Duration',
                value:
                    '${formatDurationShort(entry.cacheDuration)}${entry.isGcScheduled ? ' (GC scheduled)' : ''}',
                theme: theme,
              ),
              if (query.fetchMeta != null)
                DevtoolsMetadataRow(
                  label: 'Fetch Direction',
                  value: query.fetchMeta!.direction.name,
                  theme: theme,
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        DevtoolsSectionCard(
          title: 'Data Explorer',
          theme: theme,
          child: DataTreeView(
            queryKey: entry.key,
            value: query.data,
            isEmptyState: query.data == null && query.dataUpdatedAt == null,
            theme: theme,
            serializer: widget.serializer,
            deserializer: widget.deserializer,
            onSave: (value) =>
                widget.cache.updateQueryDataFromInspector(entry.key, value),
          ),
        ),
      ],
    );
  }

  String _formatFlags(QueryCacheEntry entry) {
    final query = entry.query;
    final flags = <String>[
      if (entry.observerCount > 0 && entry.enabledObserverCount == 0)
        'disabled',
      if (query.isFetching) 'isFetching',
      if (query.isInvalidated) 'isInvalidated',
      if (query.isRefetchError) 'isRefetchError',
      if (entry.isSimulatedLoading) 'simulatedLoading',
      if (entry.isSimulatedError) 'simulatedError',
    ];
    return flags.isEmpty ? 'none' : flags.join(', ');
  }
}

class _ActionLabelButton extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final Color color;
  final FqueryDevtoolsTheme theme;
  final VoidCallback? onTap;
  final bool isSelected;

  const _ActionLabelButton({
    required this.buttonKey,
    required this.label,
    required this.color,
    required this.theme,
    required this.onTap,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    return DevtoolsActionButton(
      key: buttonKey,
      theme: theme,
      isSelected: isSelected,
      selectedColor: color,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      child: Text(
        label,
        style: TextStyle(
          color: isSelected ? color : theme.textPrimary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}
