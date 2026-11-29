import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Provides [safeSetState] for builder [State] classes to guard against calling
/// [setState] after disposal or while the widget tree is building or locked.
mixin SafeSetStateMixin<T extends StatefulWidget> on State<T> {
  /// Triggers a rebuild via [setState] immediately when safe, or defers it to
  /// a post-frame callback when called during [SchedulerPhase.persistentCallbacks]
  /// (such as build, layout, paint, or [BuildOwner.finalizeTree]) or while
  /// [BuildOwner.debugBuilding] is true.
  void safeSetState([VoidCallback? fn]) {
    if (!mounted) return;

    final scheduler = SchedulerBinding.instance;
    final inPersistentCallbacks =
        scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks;
    final isBuilding =
        WidgetsBinding.instance.buildOwner?.debugBuilding ?? false;

    if (inPersistentCallbacks || isBuilding) {
      scheduler.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(fn ?? () {});
      });
      if (!inPersistentCallbacks) {
        scheduler.ensureVisualUpdate();
      }
      return;
    }

    setState(fn ?? () {});
  }
}
