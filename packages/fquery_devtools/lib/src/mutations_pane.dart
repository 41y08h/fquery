import 'package:flutter/widgets.dart';
import 'package:fquery_core/devtools.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:fquery_devtools/src/data_tree_view.dart';
import 'package:fquery_devtools/src/formatters.dart';
import 'package:fquery_devtools/src/models.dart';
import 'package:fquery_devtools/src/ui_primitives.dart';

/// Displays active and recent tracked mutations along with variables, results,
/// and error details.
class MutationsPane extends StatefulWidget {
  /// Cache providing tracked mutation entries and cleanup action.
  final QueryCache cache;

  /// Current mutation snapshots to inspect.
  final List<MutationCacheEntry> mutations;

  /// Reference timestamp for relative time labels.
  final DateTime now;

  /// Theme palette for the mutations view.
  final FqueryDevtoolsTheme theme;

  /// Optional serializer for inspecting typed variable/result objects.
  final FqueryDataSerializer? serializer;

  /// Creates a [MutationsPane].
  const MutationsPane({
    super.key,
    required this.cache,
    required this.mutations,
    required this.now,
    required this.theme,
    this.serializer,
  });

  @override
  State<MutationsPane> createState() => _MutationsPaneState();
}

class _MutationsPaneState extends State<MutationsPane> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  MutationStatus? _statusFilter;
  String _searchQuery = '';
  int? _selectedMutationId;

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

    final filtered = widget.mutations.where((m) {
      if (_statusFilter != null && m.status != _statusFilter) return false;
      if (queryLower.isEmpty) return true;
      return m.displayLabel.toLowerCase().contains(queryLower) ||
          (m.variables?.toString().toLowerCase().contains(queryLower) ?? false);
    }).toList();

    MutationCacheEntry? selected;
    if (_selectedMutationId != null) {
      for (final m in widget.mutations) {
        if (m.id == _selectedMutationId) {
          selected = m;
          break;
        }
      }
    }

    final hasInactive = widget.mutations.any((m) => !m.isActive);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DevtoolsSearchField(
                      inputKey:
                          const ValueKey('fquery_devtools_mutations_search'),
                      clearKey: const ValueKey(
                        'fquery_devtools_clear_mutations_search',
                      ),
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      theme: theme,
                      hintText: 'Filter mutations by label or variables...',
                      onChanged: (v) => setState(() => _searchQuery = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DevtoolsActionButton(
                    key: const ValueKey('fquery_devtools_clear_mutations'),
                    theme: theme,
                    onTap: hasInactive ? widget.cache.clearMutations : null,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Text(
                      'Clear Inactive',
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
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _buildFilterChip(
                    key: const ValueKey('fquery_devtools_mut_filter_all'),
                    label: 'All (${widget.mutations.length})',
                    color: theme.accent,
                    isSelected: _statusFilter == null,
                    onTap: () => setState(() => _statusFilter = null),
                  ),
                  for (final status in MutationStatus.values)
                    _buildFilterChip(
                      key: ValueKey('fquery_devtools_mut_filter_${status.name}'),
                      label:
                          '${status.label} (${widget.mutations.where((m) => m.status == status).length})',
                      color: theme.colorForMutationStatus(status),
                      isSelected: _statusFilter == status,
                      onTap: () => setState(() => _statusFilter = status),
                    ),
                ],
              ),
            ],
          ),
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
                      child: _buildListPane(filtered, selected),
                    ),
                    Container(width: 1, color: theme.border),
                    Expanded(
                      child: selected == null
                          ? Center(
                              child: Text(
                                'Select a mutation to inspect variables and result.',
                                style: TextStyle(
                                  color: theme.textSecondary,
                                  fontSize: 12,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            )
                          : _MutationDetailsPane(
                              entry: selected,
                              now: widget.now,
                              theme: theme,
                              serializer: widget.serializer,
                            ),
                    ),
                  ],
                );
              }

              if (selected != null) {
                return _MutationDetailsPane(
                  entry: selected,
                  now: widget.now,
                  theme: theme,
                  serializer: widget.serializer,
                  onBack: () => setState(() => _selectedMutationId = null),
                );
              }

              return _buildListPane(filtered, null);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip({
    required Key key,
    required String label,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return DevtoolsActionButton(
      key: key,
      theme: widget.theme,
      isSelected: isSelected,
      selectedColor: color,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      child: Text(
        label,
        style: TextStyle(
          color: isSelected ? color : widget.theme.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }

  Widget _buildListPane(
    List<MutationCacheEntry> entries,
    MutationCacheEntry? selected,
  ) {
    final theme = widget.theme;
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            widget.mutations.isEmpty
                ? 'No tracked mutations yet.'
                : 'No mutations match the active filter.',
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
        final item = entries[index];
        final color = theme.colorForMutationStatus(item.status);
        final isSelected = selected?.id == item.id;

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _selectedMutationId = item.id),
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
                          item.displayLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: theme.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${item.isActive ? 'active' : 'disposed'} · ${formatRelativeTime(item.submittedAt, widget.now)}',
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
                    label: item.status.label,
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

class _MutationDetailsPane extends StatelessWidget {
  final MutationCacheEntry entry;
  final DateTime now;
  final FqueryDevtoolsTheme theme;
  final FqueryDataSerializer? serializer;
  final VoidCallback? onBack;

  const _MutationDetailsPane({
    required this.entry,
    required this.now,
    required this.theme,
    this.serializer,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = theme.colorForMutationStatus(entry.status);

    return ListView(
      key: const ValueKey('fquery_devtools_mutation_details_scroll'),
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            if (onBack != null) ...[
              DevtoolsActionButton(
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
                entry.displayLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: theme.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            const SizedBox(width: 8),
            DevtoolsPill(label: entry.status.label, color: statusColor),
          ],
        ),
        if (entry.error != null) ...[
          const SizedBox(height: 10),
          DevtoolsErrorCard(
            title: 'Mutation Error',
            error: entry.error!,
            theme: theme,
          ),
        ],
        const SizedBox(height: 10),
        DevtoolsSectionCard(
          title: 'Mutation Details',
          theme: theme,
          child: Column(
            children: [
              DevtoolsMetadataRow(
                label: 'ID',
                value: '#${entry.id}',
                theme: theme,
              ),
              DevtoolsMetadataRow(
                label: 'Lifecycle',
                value: entry.isActive ? 'Active (mounted)' : 'Disposed',
                theme: theme,
              ),
              DevtoolsMetadataRow(
                label: 'Submitted At',
                value: entry.submittedAt == null
                    ? 'Never'
                    : '${formatClockTime(entry.submittedAt)} (${formatRelativeTime(entry.submittedAt, now)})',
                theme: theme,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        DevtoolsSectionCard(
          title: 'Variables',
          theme: theme,
          child: DataTreeView(
            value: entry.variables,
            isEmptyState: entry.submittedAt == null && entry.variables == null,
            theme: theme,
            serializer: serializer,
          ),
        ),
        if (entry.data != null || entry.status == MutationStatus.success) ...[
          const SizedBox(height: 10),
          DevtoolsSectionCard(
            title: 'Result Data',
            theme: theme,
            child: DataTreeView(
              value: entry.data,
              theme: theme,
              serializer: serializer,
            ),
          ),
        ],
      ],
    );
  }
}
