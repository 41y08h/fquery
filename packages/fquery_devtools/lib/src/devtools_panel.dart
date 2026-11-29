import 'package:flutter/widgets.dart';
import 'package:fquery_core/devtools.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:fquery_devtools/src/formatters.dart';
import 'package:fquery_devtools/src/models.dart';
import 'package:fquery_devtools/src/mutations_pane.dart';
import 'package:fquery_devtools/src/query_details_pane.dart';
import 'package:fquery_devtools/src/timeline_pane.dart';
import 'package:fquery_devtools/src/ui_primitives.dart';

/// Docked inspector panel containing top tabs (`Queries`, `Mutations`,
/// `Timeline`), filtering, list views, and detail/data/error explorers.
class DevtoolsPanel extends StatelessWidget {
  /// Cache being inspected and manipulated.
  final QueryCache cache;

  /// Current cache entries to inspect.
  final List<QueryCacheEntry> entries;

  /// Current tracked mutation entries.
  final List<MutationCacheEntry> mutations;

  /// Current recorded timeline events.
  final List<QueryCacheEvent> events;

  /// Reference timestamp for status badges and relative timestamps.
  final DateTime now;

  /// Color palette for the panel.
  final FqueryDevtoolsTheme theme;

  /// Active top-level tab inside DevTools.
  final DevtoolsTab activeTab;

  /// Invoked when the user switches tabs.
  final ValueChanged<DevtoolsTab> onTabChanged;

  /// Currently selected status filter tab.
  final DevtoolsQueryFilter activeFilter;

  /// Invoked when the user switches filter tabs.
  final ValueChanged<DevtoolsQueryFilter> onFilterChanged;

  /// Controller backing the key search field.
  final TextEditingController searchController;

  /// Focus node attached to the key search field.
  final FocusNode searchFocusNode;

  /// Current search query substring.
  final String searchQuery;

  /// Invoked whenever the key search text changes.
  final ValueChanged<String> onSearchChanged;

  /// Currently selected query key, if any.
  final QueryKey? selectedKey;

  /// Invoked when the user selects or clears a query.
  final ValueChanged<QueryKey?> onSelectKey;

  /// Invoked when tapping a query event from the timeline tab.
  final ValueChanged<QueryKey> onJumpToQuery;

  /// Invoked when the close button is pressed.
  final VoidCallback onClose;

  /// Invoked when dragging the top handle vertically to resize the panel.
  final GestureDragUpdateCallback onResizeDrag;

  /// Optional serializer forwarded to data explorers.
  final FqueryDataSerializer? serializer;

  /// Optional deserializer forwarded to the inline JSON editor.
  final FqueryDataDeserializer? deserializer;

  /// Creates a [DevtoolsPanel].
  const DevtoolsPanel({
    super.key,
    required this.cache,
    required this.entries,
    required this.mutations,
    required this.events,
    required this.now,
    required this.theme,
    required this.activeTab,
    required this.onTabChanged,
    required this.activeFilter,
    required this.onFilterChanged,
    required this.searchController,
    required this.searchFocusNode,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.selectedKey,
    required this.onSelectKey,
    required this.onJumpToQuery,
    required this.onClose,
    required this.onResizeDrag,
    this.serializer,
    this.deserializer,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.background,
        border: Border(top: BorderSide(color: theme.border, width: 1.5)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        children: [
          _ResizeHandle(theme: theme, onVerticalDragUpdate: onResizeDrag),
          _HeaderBar(
            queriesCount: entries.length,
            mutationsCount: mutations.length,
            eventsCount: events.length,
            activeTab: activeTab,
            onTabChanged: onTabChanged,
            theme: theme,
            onClose: onClose,
          ),
          Expanded(
            child: switch (activeTab) {
              DevtoolsTab.queries => _buildQueriesTab(),
              DevtoolsTab.mutations => MutationsPane(
                  cache: cache,
                  mutations: mutations,
                  now: now,
                  theme: theme,
                  serializer: serializer,
                ),
              DevtoolsTab.timeline => TimelinePane(
                  cache: cache,
                  events: events,
                  theme: theme,
                  onSelectQueryKey: onJumpToQuery,
                ),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildQueriesTab() {
    final normalizedQuery = searchQuery.trim().toLowerCase();
    final sortedEntries = List<QueryCacheEntry>.of(entries)
      ..sort((a, b) => a.key.serialized.compareTo(b.key.serialized));

    final filteredEntries = sortedEntries.where((entry) {
      if (!matchesFilter(entry, activeFilter, now)) return false;
      if (normalizedQuery.isEmpty) return true;
      return entry.key.serialized.toLowerCase().contains(normalizedQuery);
    }).toList();

    QueryCacheEntry? selectedEntry;
    if (selectedKey != null) {
      for (final entry in sortedEntries) {
        if (entry.key == selectedKey) {
          selectedEntry = entry;
          break;
        }
      }
    }

    return Column(
      children: [
        _FilterBar(
          entries: sortedEntries,
          now: now,
          theme: theme,
          activeFilter: activeFilter,
          onFilterChanged: onFilterChanged,
          searchController: searchController,
          searchFocusNode: searchFocusNode,
          onSearchChanged: onSearchChanged,
        ),
        Container(height: 1, color: theme.border),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 640;
              if (isWide) {
                return Row(
                  children: [
                    SizedBox(
                      width:
                          (constraints.maxWidth * 0.42).clamp(240.0, 360.0),
                      child: _QueryListPane(
                        entries: filteredEntries,
                        hasAnyEntries: entries.isNotEmpty,
                        now: now,
                        theme: theme,
                        selectedKey: selectedEntry?.key,
                        onSelectKey: onSelectKey,
                      ),
                    ),
                    Container(width: 1, color: theme.border),
                    Expanded(
                      child: selectedEntry == null
                          ? _EmptyDetailsPrompt(theme: theme)
                          : QueryDetailsPane(
                              cache: cache,
                              entry: selectedEntry,
                              now: now,
                              theme: theme,
                              serializer: serializer,
                              deserializer: deserializer,
                            ),
                    ),
                  ],
                );
              }

              if (selectedEntry != null) {
                return QueryDetailsPane(
                  cache: cache,
                  entry: selectedEntry,
                  now: now,
                  theme: theme,
                  serializer: serializer,
                  deserializer: deserializer,
                  onBack: () => onSelectKey(null),
                );
              }

              return _QueryListPane(
                entries: filteredEntries,
                hasAnyEntries: entries.isNotEmpty,
                now: now,
                theme: theme,
                selectedKey: null,
                onSelectKey: onSelectKey,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ResizeHandle extends StatelessWidget {
  final FqueryDevtoolsTheme theme;
  final GestureDragUpdateCallback onVerticalDragUpdate;

  const _ResizeHandle({
    required this.theme,
    required this.onVerticalDragUpdate,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeRow,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: onVerticalDragUpdate,
        child: SizedBox(
          height: 16,
          width: double.infinity,
          child: Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: theme.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  final int queriesCount;
  final int mutationsCount;
  final int eventsCount;
  final DevtoolsTab activeTab;
  final ValueChanged<DevtoolsTab> onTabChanged;
  final FqueryDevtoolsTheme theme;
  final VoidCallback onClose;

  const _HeaderBar({
    required this.queriesCount,
    required this.mutationsCount,
    required this.eventsCount,
    required this.activeTab,
    required this.onTabChanged,
    required this.theme,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          DevtoolsPill(
            label: 'fquery',
            color: theme.accent,
            showDot: false,
            fontSize: 12,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'DevTools',
                  style: TextStyle(
                    color: theme.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.none,
                  ),
                ),
                _TabButton(
                  tabKey: const ValueKey('fquery_devtools_tab_queries'),
                  label: 'Queries ($queriesCount)',
                  isSelected: activeTab == DevtoolsTab.queries,
                  theme: theme,
                  onTap: () => onTabChanged(DevtoolsTab.queries),
                ),
                _TabButton(
                  tabKey: const ValueKey('fquery_devtools_tab_mutations'),
                  label: 'Mutations ($mutationsCount)',
                  isSelected: activeTab == DevtoolsTab.mutations,
                  theme: theme,
                  onTap: () => onTabChanged(DevtoolsTab.mutations),
                ),
                _TabButton(
                  tabKey: const ValueKey('fquery_devtools_tab_timeline'),
                  label: 'Timeline ($eventsCount)',
                  isSelected: activeTab == DevtoolsTab.timeline,
                  theme: theme,
                  onTap: () => onTabChanged(DevtoolsTab.timeline),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          DevtoolsActionButton(
            key: const ValueKey('fquery_devtools_close'),
            theme: theme,
            onTap: onClose,
            padding: const EdgeInsets.all(6),
            child: DevtoolsVectorIcon.close(color: theme.textPrimary, size: 12),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  final Key tabKey;
  final String label;
  final bool isSelected;
  final FqueryDevtoolsTheme theme;
  final VoidCallback onTap;

  const _TabButton({
    required this.tabKey,
    required this.label,
    required this.isSelected,
    required this.theme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return DevtoolsActionButton(
      key: tabKey,
      theme: theme,
      isSelected: isSelected,
      selectedColor: theme.accent,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      child: Text(
        label,
        style: TextStyle(
          color: isSelected ? theme.accent : theme.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  final List<QueryCacheEntry> entries;
  final DateTime now;
  final FqueryDevtoolsTheme theme;
  final DevtoolsQueryFilter activeFilter;
  final ValueChanged<DevtoolsQueryFilter> onFilterChanged;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ValueChanged<String> onSearchChanged;

  const _FilterBar({
    required this.entries,
    required this.now,
    required this.theme,
    required this.activeFilter,
    required this.onFilterChanged,
    required this.searchController,
    required this.searchFocusNode,
    required this.onSearchChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DevtoolsSearchField(
            controller: searchController,
            focusNode: searchFocusNode,
            theme: theme,
            hintText: 'Filter queries by key...',
            onChanged: onSearchChanged,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: DevtoolsQueryFilter.values.map((filter) {
              final count =
                  entries.where((e) => matchesFilter(e, filter, now)).length;
              final color = theme.colorForFilter(filter);
              final isSelected = activeFilter == filter;
              return DevtoolsActionButton(
                key: ValueKey('fquery_devtools_filter_${filter.name}'),
                theme: theme,
                isSelected: isSelected,
                selectedColor: color,
                onTap: () => onFilterChanged(filter),
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (filter != DevtoolsQueryFilter.all) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      '${filter.label} ($count)',
                      style: TextStyle(
                        color: isSelected ? color : theme.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _QueryListPane extends StatelessWidget {
  final List<QueryCacheEntry> entries;
  final bool hasAnyEntries;
  final DateTime now;
  final FqueryDevtoolsTheme theme;
  final QueryKey? selectedKey;
  final ValueChanged<QueryKey?> onSelectKey;

  const _QueryListPane({
    required this.entries,
    required this.hasAnyEntries,
    required this.now,
    required this.theme,
    required this.selectedKey,
    required this.onSelectKey,
  });

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            hasAnyEntries
                ? 'No queries match the active filter.'
                : 'No queries in QueryCache yet.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: theme.textSecondary,
              fontSize: 12,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(8),
      itemCount: entries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final status = classifyEntry(entry, now);
        final color = theme.colorForStatus(status);
        final isSelected = selectedKey == entry.key;

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelectKey(entry.key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? theme.surfaceElevated : theme.surface,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: isSelected ? theme.accent : theme.border,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.key.serialized,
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
                        const SizedBox(height: 3),
                        Text(
                          '${entry.observerCount} obs · ${entry.query.isFetching ? 'fetching...' : formatRelativeTime(entry.query.dataUpdatedAt, now)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: theme.textSecondary,
                            fontSize: 11,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  DevtoolsPill(
                    label: status.label,
                    color: color,
                    showDot: false,
                    fontSize: 10,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EmptyDetailsPrompt extends StatelessWidget {
  final FqueryDevtoolsTheme theme;

  const _EmptyDetailsPrompt({required this.theme});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'Select a query to inspect its state and data.',
        style: TextStyle(
          color: theme.textSecondary,
          fontSize: 12,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}
