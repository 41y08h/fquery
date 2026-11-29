import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:fquery_devtools/src/models.dart';

/// Rounded status pill with optional leading colored dot.
class DevtoolsPill extends StatelessWidget {
  /// Text displayed inside the pill.
  final String label;

  /// Foreground accent color used for text, dot, and default border/tint.
  final Color color;

  /// Optional custom pill fill color.
  final Color? backgroundColor;

  /// Optional custom pill border color.
  final Color? borderColor;

  /// Whether to render the small circular status dot before [label].
  final bool showDot;

  /// Label font size in logical pixels.
  final double fontSize;

  /// Creates a [DevtoolsPill].
  const DevtoolsPill({
    super.key,
    required this.label,
    required this.color,
    this.backgroundColor,
    this.borderColor,
    this.showDot = true,
    this.fontSize = 11,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: borderColor ?? color.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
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
            label,
            style: TextStyle(
              color: color,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              height: 1.2,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

/// Interactive button chip with hover feedback built purely on `widgets.dart`.
class DevtoolsActionButton extends StatefulWidget {
  /// Content displayed inside the button.
  final Widget child;

  /// Tap callback; null renders an inactive button.
  final VoidCallback? onTap;

  /// Theme palette providing surface and border colors.
  final FqueryDevtoolsTheme theme;

  /// Whether the button is currently active/selected.
  final bool isSelected;

  /// Highlight color used when [isSelected] is true.
  final Color? selectedColor;

  /// Inner padding around [child].
  final EdgeInsetsGeometry padding;

  /// Creates a [DevtoolsActionButton].
  const DevtoolsActionButton({
    super.key,
    required this.child,
    required this.theme,
    this.onTap,
    this.isSelected = false,
    this.selectedColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
  });

  @override
  State<DevtoolsActionButton> createState() => _DevtoolsActionButtonState();
}

class _DevtoolsActionButtonState extends State<DevtoolsActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final activeAccent = widget.selectedColor ?? widget.theme.accent;
    final bgColor = !enabled
        ? widget.theme.background
        : widget.isSelected
            ? activeAccent.withValues(alpha: 0.16)
            : (_hovered ? widget.theme.surfaceElevated : widget.theme.surface);
    final borderColor = !enabled
        ? widget.theme.border.withValues(alpha: 0.5)
        : widget.isSelected
            ? activeAccent.withValues(alpha: 0.65)
            : widget.theme.border;

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.45,
          child: Container(
            padding: widget.padding,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: borderColor),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Clipboard copy button showing temporary feedback after copying [text].
class DevtoolsCopyButton extends StatefulWidget {
  /// Text copied to the system clipboard when tapped.
  final String text;

  /// Idle button label before copying.
  final String label;

  /// Theme palette for styling.
  final FqueryDevtoolsTheme theme;

  /// Creates a [DevtoolsCopyButton].
  const DevtoolsCopyButton({
    super.key,
    required this.text,
    required this.label,
    required this.theme,
  });

  @override
  State<DevtoolsCopyButton> createState() => _DevtoolsCopyButtonState();
}

class _DevtoolsCopyButtonState extends State<DevtoolsCopyButton> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    setState(() => _copied = true);
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return DevtoolsActionButton(
      theme: widget.theme,
      isSelected: _copied,
      selectedColor: widget.theme.freshColor,
      onTap: _copy,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(
        _copied ? 'Copied' : widget.label,
        style: TextStyle(
          color: _copied ? widget.theme.freshColor : widget.theme.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

/// Pure `widgets.dart` search input field so DevTools requires no `Material` ancestor.
class DevtoolsSearchField extends StatefulWidget {
  /// Controller managing the filter text.
  final TextEditingController controller;

  /// Focus node for keyboard focus tracking.
  final FocusNode focusNode;

  /// Theme palette for borders, cursor, and text.
  final FqueryDevtoolsTheme theme;

  /// Placeholder text displayed when empty.
  final String hintText;

  /// Callback fired when the search text changes.
  final ValueChanged<String> onChanged;

  /// Optional key attached to the inner [EditableText].
  final Key? inputKey;

  /// Optional key attached to the clear icon button.
  final Key? clearKey;

  /// Creates a [DevtoolsSearchField].
  const DevtoolsSearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.theme,
    required this.hintText,
    required this.onChanged,
    this.inputKey,
    this.clearKey,
  });

  @override
  State<DevtoolsSearchField> createState() => _DevtoolsSearchFieldState();
}

class _DevtoolsSearchFieldState extends State<DevtoolsSearchField> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant DevtoolsSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocusChange);
      widget.focusNode.addListener(_onFocusChange);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChange);
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted) {
      setState(() => _focused = widget.focusNode.hasFocus);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.focusNode.requestFocus(),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: widget.theme.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: _focused ? widget.theme.accent : widget.theme.border,
          ),
        ),
        child: Row(
          children: [
            DevtoolsVectorIcon.search(
              color: widget.theme.textSecondary,
              size: 13,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  if (widget.controller.text.isEmpty)
                    IgnorePointer(
                      child: Text(
                        widget.hintText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.theme.textSecondary,
                          fontSize: 12,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  EditableText(
                    key: widget.inputKey ??
                        const ValueKey('fquery_devtools_search_input'),
                    controller: widget.controller,
                    focusNode: widget.focusNode,
                    style: TextStyle(
                      color: widget.theme.textPrimary,
                      fontSize: 12,
                      height: 1.3,
                      decoration: TextDecoration.none,
                    ),
                    cursorColor: widget.theme.accent,
                    backgroundCursorColor: widget.theme.surfaceElevated,
                    selectionColor: widget.theme.accent.withValues(alpha: 0.3),
                    contextMenuBuilder: null,
                    onChanged: widget.onChanged,
                  ),
                ],
              ),
            ),
            if (widget.controller.text.isNotEmpty)
              GestureDetector(
                key: widget.clearKey ??
                    const ValueKey('fquery_devtools_clear_search'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  widget.controller.clear();
                  widget.onChanged('');
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: DevtoolsVectorIcon.close(
                    color: widget.theme.textSecondary,
                    size: 12,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum _IconKind { close, back, search, chevronRight, chevronDown }

/// Lightweight painted vector icons independent of icon fonts.
class DevtoolsVectorIcon extends StatelessWidget {
  final _IconKind _kind;

  /// Stroke color of the icon.
  final Color color;

  /// Width and height of the square icon canvas.
  final double size;

  /// Close (`×`) icon.
  const DevtoolsVectorIcon.close({
    super.key,
    required this.color,
    this.size = 14,
  }) : _kind = _IconKind.close;

  /// Left-pointing back chevron icon.
  const DevtoolsVectorIcon.back({
    super.key,
    required this.color,
    this.size = 14,
  }) : _kind = _IconKind.back;

  /// Magnifying glass search icon.
  const DevtoolsVectorIcon.search({
    super.key,
    required this.color,
    this.size = 14,
  }) : _kind = _IconKind.search;

  /// Right-pointing disclosure chevron icon.
  const DevtoolsVectorIcon.chevronRight({
    super.key,
    required this.color,
    this.size = 12,
  }) : _kind = _IconKind.chevronRight;

  /// Downward-pointing disclosure chevron icon.
  const DevtoolsVectorIcon.chevronDown({
    super.key,
    required this.color,
    this.size = 12,
  }) : _kind = _IconKind.chevronDown;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _VectorIconPainter(kind: _kind, color: color),
    );
  }
}

class _VectorIconPainter extends CustomPainter {
  final _IconKind kind;
  final Color color;

  const _VectorIconPainter({required this.kind, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.4, size.width * 0.13)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;

    switch (kind) {
      case _IconKind.close:
        final inset = w * 0.22;
        canvas.drawLine(
            Offset(inset, inset), Offset(w - inset, h - inset), paint);
        canvas.drawLine(
            Offset(w - inset, inset), Offset(inset, h - inset), paint);
      case _IconKind.back:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.65, h * 0.2)
            ..lineTo(w * 0.3, h * 0.5)
            ..lineTo(w * 0.65, h * 0.8),
          paint,
        );
      case _IconKind.search:
        final radius = w * 0.28;
        final center = Offset(w * 0.43, h * 0.43);
        canvas.drawCircle(center, radius, paint);
        canvas.drawLine(
          Offset(center.dx + radius * 0.72, center.dy + radius * 0.72),
          Offset(w * 0.86, h * 0.86),
          paint,
        );
      case _IconKind.chevronRight:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.36, h * 0.22)
            ..lineTo(w * 0.68, h * 0.5)
            ..lineTo(w * 0.36, h * 0.78),
          paint,
        );
      case _IconKind.chevronDown:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.22, h * 0.36)
            ..lineTo(w * 0.5, h * 0.68)
            ..lineTo(w * 0.78, h * 0.36),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _VectorIconPainter oldDelegate) {
    return oldDelegate.kind != kind || oldDelegate.color != color;
  }
}

/// Framed inspector section card shared by query and mutation detail views.
class DevtoolsSectionCard extends StatelessWidget {
  /// Header label displayed at the top of the card.
  final String title;

  /// Body widget rendered inside the card.
  final Widget child;

  /// Theme palette providing surface and border colors.
  final FqueryDevtoolsTheme theme;

  /// Optional accent color for title and border emphasis.
  final Color? accentColor;

  /// Creates a [DevtoolsSectionCard].
  const DevtoolsSectionCard({
    super.key,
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

/// Key-value metadata row shared across inspector detail sections.
class DevtoolsMetadataRow extends StatelessWidget {
  /// Left-column metadata label.
  final String label;

  /// Right-column metadata value.
  final String value;

  /// Theme palette providing text colors.
  final FqueryDevtoolsTheme theme;

  /// Creates a [DevtoolsMetadataRow].
  const DevtoolsMetadataRow({
    super.key,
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

/// Shared red-tinted error display card with runtime type, message, and copy action.
class DevtoolsErrorCard extends StatelessWidget {
  /// Section title (for example, `Error Explorer`).
  final String title;

  /// Error object being displayed.
  final Object error;

  /// Theme palette for error colors.
  final FqueryDevtoolsTheme theme;

  /// Creates a [DevtoolsErrorCard].
  const DevtoolsErrorCard({
    super.key,
    required this.title,
    required this.error,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return DevtoolsSectionCard(
      title: title,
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
                  error.runtimeType.toString(),
                  style: TextStyle(
                    color: theme.errorColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              DevtoolsCopyButton(
                text: error.toString(),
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
              error.toString(),
              style: TextStyle(
                color: theme.textPrimary,
                fontSize: 12,
                height: 1.4,
                fontFamily: 'monospace',
                fontFamilyFallback: const ['monospace', 'Consolas', 'Menlo'],
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
