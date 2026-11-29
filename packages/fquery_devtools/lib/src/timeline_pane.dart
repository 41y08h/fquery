import 'package:flutter/widgets.dart';
import 'package:fquery_core/devtools.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:fquery_devtools/src/formatters.dart';
import 'package:fquery_devtools/src/models.dart';
import 'package:fquery_devtools/src/ui_primitives.dart';

/// Live chronological event stream of cache, query, simulation, and mutation events.
class TimelinePane extends StatefulWidget {
  /// Cache providing timeline events and clear action.
  final QueryCache cache;

  /// Recorded events ordered newest first.
  final List<QueryCacheEvent> events;

  /// Theme palette for the timeline view.
  final FqueryDevtoolsTheme theme;

  /// Optional callback invoked when tapping a query event to jump to its details.
  final ValueChanged<QueryKey>? onSelectQueryKey;

  /// Creates a [TimelinePane].
  const TimelinePane({
    super.key,
    required this.cache,
    required this.events,
    required this.theme,
    this.onSelectQueryKey,
  });

  @override
  State<TimelinePane> createState() => _TimelinePaneState();
}

class _TimelinePaneState extends State<TimelinePane> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  bool _errorsOnly = false;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final queryLower = _searchQuery.trim().toLowerCase();

    final filtered = widget.events.where((event) {
      if (_errorsOnly && !event.isError) return false;
      if (queryLower.isEmpty) return true;
      final target = event.queryKey?.serialized ?? event.mutationLabel ?? '';
      return event.type.label.toLowerCase().contains(queryLower) ||
          target.toLowerCase().contains(queryLower) ||
          (event.summary?.toLowerCase().contains(queryLower) ?? false);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: DevtoolsSearchField(
                  inputKey: const ValueKey('fquery_devtools_timeline_search'),
                  clearKey:
                      const ValueKey('fquery_devtools_clear_timeline_search'),
                  controller: _searchController,
                  focusNode: _searchFocusNode,
                  theme: theme,
                  hintText: 'Filter timeline events...',
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
              const SizedBox(width: 8),
              DevtoolsActionButton(
                key: const ValueKey('fquery_devtools_timeline_errors_only'),
                theme: theme,
                isSelected: _errorsOnly,
                selectedColor: theme.errorColor,
                onTap: () => setState(() => _errorsOnly = !_errorsOnly),
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                child: Text(
                  'Errors only',
                  style: TextStyle(
                    color: _errorsOnly ? theme.errorColor : theme.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              DevtoolsActionButton(
                key: const ValueKey('fquery_devtools_clear_timeline'),
                theme: theme,
                onTap: widget.events.isNotEmpty ? widget.cache.clearEvents : null,
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                child: Text(
                  'Clear',
                  style: TextStyle(
                    color: theme.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(height: 1, color: theme.border),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      widget.events.isEmpty
                          ? 'No cache events recorded yet.'
                          : 'No events match the current filter.',
                      style: TextStyle(
                        color: theme.textSecondary,
                        fontSize: 12,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final event = filtered[index];
                    final color = theme.colorForEventType(event.type);
                    final target = event.queryKey?.serialized ??
                        event.mutationLabel ??
                        'Cache';
                    final canJump = event.queryKey != null &&
                        widget.onSelectQueryKey != null;

                    return MouseRegion(
                      cursor: canJump
                          ? SystemMouseCursors.click
                          : SystemMouseCursors.basic,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: canJump
                            ? () => widget.onSelectQueryKey!(event.queryKey!)
                            : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: theme.surface,
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: event.isError
                                  ? theme.errorColor.withValues(alpha: 0.45)
                                  : theme.border,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                formatClockTime(event.timestamp),
                                style: TextStyle(
                                  color: theme.textSecondary,
                                  fontSize: 11,
                                  fontFamily: 'monospace',
                                  fontFamilyFallback: const [
                                    'monospace',
                                    'Consolas',
                                    'Menlo',
                                  ],
                                  decoration: TextDecoration.none,
                                ),
                              ),
                              const SizedBox(width: 8),
                              DevtoolsPill(
                                label: event.type.label,
                                color: color,
                                showDot: false,
                                fontSize: 10,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      target,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: theme.textPrimary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: 'monospace',
                                        fontFamilyFallback: const [
                                          'monospace',
                                          'Consolas',
                                          'Menlo',
                                        ],
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                    if (event.summary != null &&
                                        event.summary!.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        event.summary!,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: event.isError
                                              ? theme.errorColor
                                              : theme.textSecondary,
                                          fontSize: 11,
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
