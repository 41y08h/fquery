import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:fquery_devtools/src/data_serializer.dart';
import 'package:fquery_devtools/src/models.dart';
import 'package:fquery_devtools/src/ui_primitives.dart';

/// Interactive collapsible JSON / object tree view with optional inline editing.
class DataTreeView extends StatefulWidget {
  /// Cached value rendered as an expandable tree.
  final Object? value;

  /// Query key passed to [deserializer] when saving edited JSON.
  final QueryKey? queryKey;

  /// Whether [value] represents an uninitialized cache slot with no data yet.
  final bool isEmptyState;

  /// Color palette used for syntax highlighting and container framing.
  final FqueryDevtoolsTheme theme;

  /// Optional custom serializer for non-JSON Dart model instances.
  final FqueryDataSerializer? serializer;

  /// Optional custom deserializer used when saving edited JSON back to cache.
  final FqueryDataDeserializer? deserializer;

  /// Optional callback to save edited JSON values. Returning a non-null string
  /// displays that validation error inside the inline editor.
  final String? Function(Object? value)? onSave;

  /// Creates an interactive [DataTreeView] for [value].
  const DataTreeView({
    super.key,
    required this.value,
    required this.theme,
    this.queryKey,
    this.isEmptyState = false,
    this.serializer,
    this.deserializer,
    this.onSave,
  });

  @override
  State<DataTreeView> createState() => _DataTreeViewState();
}

class _DataTreeViewState extends State<DataTreeView> {
  static const _rootPath = r'$';
  static const _monoFallbacks = ['monospace', 'Consolas', 'Menlo'];

  final Set<String> _expandedPaths = {_rootPath};
  final TextEditingController _editController = TextEditingController();
  final FocusNode _editFocusNode = FocusNode();

  Object? _normalized;
  bool _isEditing = false;
  String? _editError;

  @override
  void initState() {
    super.initState();
    _recompute();
  }

  @override
  void didUpdateWidget(covariant DataTreeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.value, widget.value) ||
        oldWidget.serializer != widget.serializer) {
      _recompute();
    }
    if (oldWidget.queryKey != widget.queryKey) {
      _isEditing = false;
      _editError = null;
    }
  }

  @override
  void dispose() {
    _editController.dispose();
    _editFocusNode.dispose();
    super.dispose();
  }

  void _recompute() {
    _normalized = normalizeForInspection(
      widget.value,
      serializer: widget.serializer,
    );
  }

  void _collectAllPaths(Object? node, String path, Set<String> out) {
    if (node is Map && node.isNotEmpty) {
      out.add(path);
      node.forEach((key, val) {
        _collectAllPaths(val, '$path.$key', out);
      });
    } else if (node is List && node.isNotEmpty) {
      out.add(path);
      for (var i = 0; i < node.length; i++) {
        _collectAllPaths(node[i], '$path[$i]', out);
      }
    }
  }

  void _expandAll() {
    final all = <String>{};
    _collectAllPaths(_normalized, _rootPath, all);
    setState(() {
      _expandedPaths
        ..clear()
        ..addAll(all);
    });
  }

  void _collapseAll() {
    setState(() {
      _expandedPaths.clear();
    });
  }

  void _togglePath(String path) {
    setState(() {
      if (!_expandedPaths.remove(path)) {
        _expandedPaths.add(path);
      }
    });
  }

  void _startEditing() {
    final initial = widget.isEmptyState
        ? '{}'
        : formatInspectableText(widget.value, serializer: widget.serializer);
    _editController.text = initial;
    setState(() {
      _isEditing = true;
      _editError = null;
    });
    _editFocusNode.requestFocus();
  }

  void _cancelEditing() {
    setState(() {
      _isEditing = false;
      _editError = null;
    });
  }

  void _saveEdits() {
    final onSave = widget.onSave;
    if (onSave == null) return;

    final rawText = _editController.text.trim();
    Object? decoded;
    try {
      decoded = jsonDecode(rawText);
    } on FormatException catch (e) {
      setState(() {
        _editError =
            'Invalid JSON (${e.message}). Wrap strings in quotes, or use {}, [], numbers, booleans, or null.';
      });
      return;
    }

    final deserialized = (widget.deserializer != null && widget.queryKey != null)
        ? widget.deserializer!(widget.queryKey!, decoded)
        : decoded;
    final err = onSave(deserialized);
    if (err != null) {
      setState(() {
        _editError = err;
      });
      return;
    }

    setState(() {
      _isEditing = false;
      _editError = null;
    });
  }

  TextStyle _monoStyle(Color color, {FontWeight weight = FontWeight.w400}) {
    return TextStyle(
      color: color,
      fontSize: 12,
      height: 1.45,
      fontWeight: weight,
      fontFamily: 'monospace',
      fontFamilyFallback: _monoFallbacks,
      decoration: TextDecoration.none,
    );
  }

  Widget _buildNodes(Object? node, String path, int depth, {String? label}) {
    final indent = depth * 14.0;
    final isExpandable =
        (node is Map && node.isNotEmpty) || (node is List && node.isNotEmpty);

    if (!isExpandable) {
      return Padding(
        padding: EdgeInsets.only(left: indent + 16, top: 2, bottom: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (label != null) ...[
              Text(
                '$label: ',
                style: _monoStyle(widget.theme.jsonKeyColor),
              ),
            ],
            Expanded(
              child: _buildLeafValue(node),
            ),
          ],
        ),
      );
    }

    final isExpanded = _expandedPaths.contains(path);
    final summary = node is Map
        ? '{${node.length} ${node.length == 1 ? 'key' : 'keys'}}'
        : '[${(node as List).length} ${(node).length == 1 ? 'item' : 'items'}]';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _togglePath(path),
          child: Padding(
            padding: EdgeInsets.only(left: indent, top: 2, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                isExpanded
                    ? DevtoolsVectorIcon.chevronDown(
                        color: widget.theme.textSecondary,
                        size: 12,
                      )
                    : DevtoolsVectorIcon.chevronRight(
                        color: widget.theme.textSecondary,
                        size: 12,
                      ),
                const SizedBox(width: 4),
                if (label != null) ...[
                  Text(
                    '$label: ',
                    style: _monoStyle(widget.theme.jsonKeyColor),
                  ),
                ],
                Text(
                  summary,
                  style: _monoStyle(
                    widget.theme.textSecondary,
                    weight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (isExpanded) ..._buildChildren(node!, path, depth + 1),
      ],
    );
  }

  List<Widget> _buildChildren(Object node, String path, int nextDepth) {
    if (node is Map) {
      return node.entries
          .map(
            (e) => _buildNodes(
              e.value,
              '$path.${e.key}',
              nextDepth,
              label: e.key.toString(),
            ),
          )
          .toList();
    }
    if (node is List) {
      return List<Widget>.generate(
        node.length,
        (index) => _buildNodes(
          node[index],
          '$path[$index]',
          nextDepth,
          label: '[$index]',
        ),
      );
    }
    return const [];
  }

  Widget _buildLeafValue(Object? value) {
    if (value == null) {
      return Text('null', style: _monoStyle(widget.theme.jsonNullColor));
    }
    if (value is bool) {
      return Text(
        value.toString(),
        style: _monoStyle(widget.theme.jsonBooleanColor),
      );
    }
    if (value is num) {
      return Text(
        value.toString(),
        style: _monoStyle(widget.theme.jsonNumberColor),
      );
    }
    if (value is Map) {
      return Text('{}', style: _monoStyle(widget.theme.textSecondary));
    }
    if (value is List) {
      return Text('[]', style: _monoStyle(widget.theme.textSecondary));
    }
    final str = value.toString();
    final display = value is String ? '"$str"' : str;
    return Text(
      display,
      style: _monoStyle(widget.theme.jsonStringColor),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prettyText = formatInspectableText(
      widget.value,
      serializer: widget.serializer,
    );
    final isCollection =
        (_normalized is Map && (_normalized as Map).isNotEmpty) ||
            (_normalized is List && (_normalized as List).isNotEmpty);

    if (_isEditing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              DevtoolsActionButton(
                key: const ValueKey('fquery_devtools_save_data'),
                theme: widget.theme,
                isSelected: true,
                selectedColor: widget.theme.freshColor,
                onTap: _saveEdits,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(
                  'Save',
                  style: TextStyle(
                    color: widget.theme.freshColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              DevtoolsActionButton(
                key: const ValueKey('fquery_devtools_cancel_edit'),
                theme: widget.theme,
                onTap: _cancelEditing,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(
                  'Cancel',
                  style: TextStyle(
                    color: widget.theme.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _editFocusNode.requestFocus(),
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 84),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: widget.theme.background,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: _editError != null
                      ? widget.theme.errorColor
                      : widget.theme.accent,
                ),
              ),
              child: EditableText(
                key: const ValueKey('fquery_devtools_data_editor_input'),
                controller: _editController,
                focusNode: _editFocusNode,
                maxLines: null,
                minLines: 4,
                style: _monoStyle(widget.theme.textPrimary),
                cursorColor: widget.theme.accent,
                backgroundCursorColor: widget.theme.surfaceElevated,
                selectionColor: widget.theme.accent.withValues(alpha: 0.3),
                contextMenuBuilder: null,
              ),
            ),
          ),
          if (_editError != null) ...[
            const SizedBox(height: 6),
            Text(
              _editError!,
              style: TextStyle(
                color: widget.theme.errorColor,
                fontSize: 11,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (!widget.isEmptyState && isCollection) ...[
              DevtoolsActionButton(
                key: const ValueKey('fquery_devtools_expand_all'),
                theme: widget.theme,
                onTap: _expandAll,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  'Expand all',
                  style: TextStyle(
                    color: widget.theme.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              DevtoolsActionButton(
                key: const ValueKey('fquery_devtools_collapse_all'),
                theme: widget.theme,
                onTap: _collapseAll,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  'Collapse all',
                  style: TextStyle(
                    color: widget.theme.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
            if (!widget.isEmptyState)
              DevtoolsCopyButton(
                text: prettyText,
                label: 'Copy JSON',
                theme: widget.theme,
              ),
            if (widget.onSave != null)
              DevtoolsActionButton(
                key: const ValueKey('fquery_devtools_edit_data'),
                theme: widget.theme,
                onTap: _startEditing,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  widget.isEmptyState ? 'Set JSON' : 'Edit JSON',
                  style: TextStyle(
                    color: widget.theme.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (widget.isEmptyState)
          Text(
            'No data cached yet.',
            style: TextStyle(
              color: widget.theme.textSecondary,
              fontSize: 12,
              decoration: TextDecoration.none,
            ),
          )
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: widget.theme.background,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: widget.theme.border),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 220, maxWidth: 900),
                child: _buildNodes(
                  _normalized,
                  _rootPath,
                  0,
                  label: 'data',
                ),
              ),
            ),
          ),
      ],
    );
  }
}
