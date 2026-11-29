import 'package:flutter/widgets.dart';
import 'package:fquery_core/fquery_core.dart';

/// This can be used to provide a [QueryCache] throughout the application.
class CacheProvider extends InheritedWidget {
  final QueryCache cache;

  /// Creates a new [CacheProvider] instance.
  CacheProvider({
    super.key,
    required this.cache,
    required super.child,
  });

  // Cache is `final` so no dependencies change and we're only
  // using inherited widget to provide the cache throughout the widget tree
  @override
  bool updateShouldNotify(InheritedWidget oldWidget) => false;

  /// Returns the nearest ancestor [QueryCache] from [context], asserting if none is found.
  static QueryCache get(BuildContext context) {
    final CacheProvider? result =
        context.dependOnInheritedWidgetOfExactType<CacheProvider>();
    assert(result != null, 'QueryClientProvider not found');
    return result!.cache;
  }

  /// Returns the nearest ancestor [QueryCache] from [context], or `null` if absent.
  static QueryCache? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<CacheProvider>()?.cache;
  }
}
