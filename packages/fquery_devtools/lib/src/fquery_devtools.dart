import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:fquery/devtools.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_devtools/src/devtools_panel.dart';
import 'package:fquery_devtools/src/models.dart';
import 'package:fquery_devtools/src/ui_primitives.dart';

/// In-app DevTools overlay that renders a floating toggle badge and an
/// expandable query inspector over [child].
///
/// Place inside [CacheProvider] (or pass [cache] explicitly):
/// ```dart
/// CacheProvider(
///   cache: queryCache,
///   child: FqueryDevtools(
///     child: MyApp(),
///   ),
/// )
/// ```
class FqueryDevtools extends StatefulWidget {
  /// The application widget tree rendered beneath the DevTools overlay.
  final Widget child;

  /// Optional [QueryCache] instance to inspect. When omitted, [CacheProvider.get]
  /// is used automatically.
  final QueryCache? cache;

  /// Whether the DevTools overlay is active. Defaults to [kDebugMode].
  final bool enabled;

  /// Whether the inspector panel starts expanded on mount.
  final bool initialOpen;

  /// Initial corner where the floating toggle button docks.
  final FqueryDevtoolsPosition initialPosition;

  /// Custom color palette for the DevTools overlay. Defaults to
  /// [FqueryDevtoolsTheme.dark].
  final FqueryDevtoolsTheme? theme;

  /// Optional serializer used by the data explorer to inspect custom Dart
  /// model objects that do not implement `toMap()` or `toJson()`.
  final FqueryDataSerializer? dataSerializer;

  /// Optional deserializer used when saving inline-edited JSON back into a
  /// typed query cache entry.
  final FqueryDataDeserializer? dataDeserializer;

  /// Initial panel height as a fraction of the available viewport height.
  final double initialHeightFraction;

  /// Creates an [FqueryDevtools] overlay wrapper.
  const FqueryDevtools({
    super.key,
    required this.child,
    this.cache,
    this.enabled = kDebugMode,
    this.initialOpen = false,
    this.initialPosition = FqueryDevtoolsPosition.bottomRight,
    this.theme,
    this.dataSerializer,
    this.dataDeserializer,
    this.initialHeightFraction = 0.52,
  });

  @override
  State<FqueryDevtools> createState() => _FqueryDevtoolsState();
}

class _FqueryDevtoolsState extends State<FqueryDevtools> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  QueryCache? _attachedCache;
  late bool _isOpen;
  DevtoolsTab _activeTab = DevtoolsTab.queries;
  DevtoolsQueryFilter _activeFilter = DevtoolsQueryFilter.all;
  String _searchQuery = '';
  QueryKey? _selectedKey;
  double? _panelHeight;
  Timer? _freshnessTicker;

  @override
  void initState() {
    super.initState();
    _isOpen = widget.initialOpen;
    if (widget.enabled && _isOpen) {
      _startFreshnessTicker();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncCacheSubscription();
  }

  @override
  void didUpdateWidget(covariant FqueryDevtools oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled ||
        !identical(oldWidget.cache, widget.cache)) {
      _syncCacheSubscription();
      if (!widget.enabled) {
        _stopFreshnessTicker();
      } else if (_isOpen) {
        _startFreshnessTicker();
      }
    }
  }

  @override
  void dispose() {
    _detachCacheListener();
    _stopFreshnessTicker();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _syncCacheSubscription() {
    if (!widget.enabled) {
      _detachCacheListener();
      return;
    }

    final resolved = widget.cache ?? _maybeCacheFromProvider(context);
    if (identical(resolved, _attachedCache)) return;

    _detachCacheListener();
    _attachedCache = resolved;
    _attachedCache?.addInspectionListener(_onCacheChanged);
  }

  QueryCache? _maybeCacheFromProvider(BuildContext context) {
    final provider =
        context.dependOnInheritedWidgetOfExactType<CacheProvider>();
    if (provider == null) {
      throw FlutterError(
        'FqueryDevtools requires either a [cache] parameter or an ancestor [CacheProvider].',
      );
    }
    return provider.cache;
  }

  void _detachCacheListener() {
    _attachedCache?.removeInspectionListener(_onCacheChanged);
    _attachedCache = null;
  }

  void _onCacheChanged() {
    if (!mounted) return;
    final scheduler = SchedulerBinding.instance;
    final inPersistentCallbacks =
        scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks;
    final isBuilding =
        WidgetsBinding.instance.buildOwner?.debugBuilding ?? false;

    if (inPersistentCallbacks || isBuilding) {
      scheduler.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      if (!inPersistentCallbacks) {
        scheduler.ensureVisualUpdate();
      }
      return;
    }

    setState(() {});
  }

  void _startFreshnessTicker() {
    _freshnessTicker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _isOpen) {
        setState(() {});
      }
    });
  }

  void _stopFreshnessTicker() {
    _freshnessTicker?.cancel();
    _freshnessTicker = null;
  }

  void _setOpen(bool open) {
    setState(() {
      _isOpen = open;
    });
    if (open && widget.enabled) {
      _startFreshnessTicker();
    } else {
      _stopFreshnessTicker();
    }
  }

  EdgeInsets _resolveSafePadding(BuildContext context) {
    final mqPadding = MediaQuery.maybePaddingOf(context);
    if (mqPadding != null) return mqPadding;
    final view = View.maybeOf(context);
    if (view == null) return EdgeInsets.zero;
    final dpr = view.devicePixelRatio;
    return EdgeInsets.fromLTRB(
      view.padding.left / dpr,
      view.padding.top / dpr,
      view.padding.right / dpr,
      view.padding.bottom / dpr,
    );
  }

  Widget _wrapOverlayDependencies(BuildContext context, Widget overlay) {
    Widget current = overlay;

    if (Localizations.maybeLocaleOf(context) == null) {
      current = Localizations(
        locale: const Locale('en', 'US'),
        delegates: const [DefaultWidgetsLocalizations.delegate],
        child: current,
      );
    }

    if (MediaQuery.maybeOf(context) == null) {
      final view = View.maybeOf(context);
      if (view != null) {
        current = MediaQuery.fromView(view: view, child: current);
      }
    }

    if (Directionality.maybeOf(context) == null) {
      current = Directionality(
        textDirection: TextDirection.ltr,
        child: current,
      );
    }

    return current;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return widget.child;
    }

    final cache = _attachedCache;
    if (cache == null) {
      return widget.child;
    }

    final theme = widget.theme ?? const FqueryDevtoolsTheme.dark();
    final entries = cache.entries;
    final now = clock.now();
    final padding = _resolveSafePadding(context);

    final overlayLayer = _wrapOverlayDependencies(
      context,
      LayoutBuilder(
        builder: (context, constraints) {
          final maxHeight = constraints.maxHeight;
          final defaultHeight =
              (maxHeight * widget.initialHeightFraction).clamp(220.0, maxHeight);
          final resolvedHeight =
              (_panelHeight ?? defaultHeight).clamp(220.0, maxHeight * 0.9);

          return Stack(
            children: [
              if (!_isOpen)
                _buildPositionedToggle(
                  entries: entries,
                  padding: padding,
                  theme: theme,
                ),
              if (_isOpen)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: resolvedHeight,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: padding.bottom),
                    child: DevtoolsPanel(
                      cache: cache,
                      entries: entries,
                      mutations: cache.mutations,
                      events: cache.events,
                      now: now,
                      theme: theme,
                      activeTab: _activeTab,
                      onTabChanged: (tab) {
                        setState(() => _activeTab = tab);
                      },
                      activeFilter: _activeFilter,
                      onFilterChanged: (filter) {
                        setState(() => _activeFilter = filter);
                      },
                      searchController: _searchController,
                      searchFocusNode: _searchFocusNode,
                      searchQuery: _searchQuery,
                      onSearchChanged: (value) {
                        setState(() => _searchQuery = value);
                      },
                      selectedKey: _selectedKey,
                      onSelectKey: (key) {
                        setState(() => _selectedKey = key);
                      },
                      onJumpToQuery: (key) {
                        setState(() {
                          _activeTab = DevtoolsTab.queries;
                          _activeFilter = DevtoolsQueryFilter.all;
                          _searchQuery = '';
                          _searchController.clear();
                          _selectedKey = key;
                        });
                      },
                      onClose: () => _setOpen(false),
                      onResizeDrag: (details) {
                        setState(() {
                          _panelHeight = (resolvedHeight - details.delta.dy)
                              .clamp(220.0, maxHeight * 0.9);
                        });
                      },
                      serializer: widget.dataSerializer,
                      deserializer: widget.dataDeserializer,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );

    return Directionality(
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
      child: Stack(
        alignment: Alignment.topLeft,
        children: [
          widget.child,
          Positioned.fill(child: overlayLayer),
        ],
      ),
    );
  }

  Widget _buildPositionedToggle({
    required List<QueryCacheEntry> entries,
    required EdgeInsets padding,
    required FqueryDevtoolsTheme theme,
  }) {
    const gap = 12.0;
    final isBottom = widget.initialPosition == FqueryDevtoolsPosition.bottomLeft ||
        widget.initialPosition == FqueryDevtoolsPosition.bottomRight;
    final isRight = widget.initialPosition == FqueryDevtoolsPosition.bottomRight ||
        widget.initialPosition == FqueryDevtoolsPosition.topRight;

    return Positioned(
      top: isBottom ? null : padding.top + gap,
      bottom: isBottom ? padding.bottom + gap : null,
      left: isRight ? null : padding.left + gap,
      right: isRight ? padding.right + gap : null,
      child: _DevtoolsToggleBadge(
        entries: entries,
        theme: theme,
        onTap: () => _setOpen(true),
      ),
    );
  }
}

class _DevtoolsToggleBadge extends StatefulWidget {
  final List<QueryCacheEntry> entries;
  final FqueryDevtoolsTheme theme;
  final VoidCallback onTap;

  const _DevtoolsToggleBadge({
    required this.entries,
    required this.theme,
    required this.onTap,
  });

  @override
  State<_DevtoolsToggleBadge> createState() => _DevtoolsToggleBadgeState();
}

class _DevtoolsToggleBadgeState extends State<_DevtoolsToggleBadge> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fetchingCount =
        widget.entries.where((e) => e.query.isFetching).length;
    final errorCount = widget.entries
        .where((e) => e.query.isError || e.query.isRefetchError)
        .length;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: const ValueKey('fquery_devtools_toggle'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: _hovered
                ? widget.theme.surfaceElevated
                : widget.theme.background,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: widget.theme.border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: fetchingCount > 0
                      ? widget.theme.fetchingColor
                      : (errorCount > 0
                          ? widget.theme.errorColor
                          : widget.theme.accent),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                'fquery',
                style: TextStyle(
                  color: widget.theme.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(width: 6),
              DevtoolsPill(
                label: '${widget.entries.length}',
                color: widget.theme.accent,
                showDot: false,
                fontSize: 10,
              ),
              if (fetchingCount > 0) ...[
                const SizedBox(width: 4),
                DevtoolsPill(
                  label: '$fetchingCount',
                  color: widget.theme.fetchingColor,
                  fontSize: 10,
                ),
              ],
              if (errorCount > 0) ...[
                const SizedBox(width: 4),
                DevtoolsPill(
                  label: '$errorCount',
                  color: widget.theme.errorColor,
                  fontSize: 10,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
