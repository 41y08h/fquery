part of '../observer.dart';

/// Internal DevTools hooks for toggling observer fetching state.
extension ObserverDevtoolsInternal on Observer {
  /// Updates [Observer.enabled] from DevTools inspection controls and either
  /// triggers initialization/refetch timers or cancels active fetches.
  void setEnabledFromDevtools(bool nextEnabled) {
    if (isDisposed || enabled == nextEnabled) return;
    enabled = nextEnabled;
    if (enabled) {
      if (refetchInterval != null) {
        _scheduleRefetch();
      }
      initialize();
    } else {
      _cancelFetchesFromDevtools();
    }
    notifyObservers();
  }
}
