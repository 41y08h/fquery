import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:fquery_core/fquery_core.dart';
import 'cache_provider.dart';
import 'safe_set_state.dart';

/// Builder widget for mutations
class MutationBuilder<TData, TError extends Exception, TVariables, TContext>
    extends StatefulWidget {
  /// The builder function which receives the [BuildContext] along with the [MutationResult]
  final Widget Function(BuildContext, MutationResult<TData, TError, TVariables>)
      builder;

  /// The function that performs the mutation.
  final Future<TData> Function(TVariables) mutationFn;

  /// Called before the mutation function is executed.
  final FutureOr<TContext>? Function(TVariables)? onMutate;

  /// Called when the mutation is successful.
  final void Function(TData, TVariables, TContext?)? onSuccess;

  /// Called when the mutation results in an error.
  final void Function(TError, TVariables, TContext?)? onError;

  /// Called when the mutation is either successful or results in an error.
  final void Function(TData?, TError?, TVariables, TContext?)? onSettled;

  /// Optional label displayed in DevTools inspectors for this mutation.
  final String? debugLabel;

  /// Creates a new [MutationBuilder] instance.
  MutationBuilder(
    this.mutationFn, {
    super.key,
    required this.builder,
    this.onMutate,
    this.onSuccess,
    this.onError,
    this.onSettled,
    this.debugLabel,
  });

  @override
  State<MutationBuilder<TData, TError, TVariables, TContext>> createState() =>
      _MutationBuilderState<TData, TError, TVariables, TContext>();
}

class _MutationBuilderState<TData, TError extends Exception, TVariables,
        TContext>
    extends State<MutationBuilder<TData, TError, TVariables, TContext>>
    with SafeSetStateMixin {
  late final QueryCache cache;
  late final MutationObserver<TData, TError, TVariables, TContext> observer;
  bool initialized = false;

  // Initialization of the observer
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (initialized) return;
    initialized = true;

    cache = CacheProvider.get(context);

    observer = MutationObserver<TData, TError, TVariables, TContext>(
      cache: cache,
      debugLabel: widget.debugLabel,
      options: MutationOptions(
        mutationFn: widget.mutationFn,
        onMutate: widget.onMutate,
        onSuccess: widget.onSuccess,
        onError: widget.onError,
        onSettled: widget.onSettled,
      ),
    )..subscribe(hashCode, () => safeSetState());
  }

  @override
  void dispose() {
    observer.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(
      covariant MutationBuilder<TData, TError, TVariables, TContext>
          oldWidget) {
    super.didUpdateWidget(oldWidget);
    observer.options = MutationOptions(
      mutationFn: widget.mutationFn,
      onMutate: widget.onMutate,
      onSuccess: widget.onSuccess,
      onError: widget.onError,
      onSettled: widget.onSettled,
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(
      context,
      MutationResult(
        data: observer.mutation.data,
        error: observer.mutation.error,
        status: observer.mutation.status,
        mutate: observer.mutate,
        mutateAsync: observer.mutateAsync,
        submittedAt: observer.mutation.submittedAt,
        reset: observer.reset,
        variables: observer.vars,
      ),
    );
  }
}
