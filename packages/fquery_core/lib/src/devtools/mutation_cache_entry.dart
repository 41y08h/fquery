import 'package:fquery_core/src/mutation.dart';

/// Read-only inspection snapshot of a [MutationObserver] tracked by [QueryCache].
class MutationCacheEntry {
  /// Unique identifier assigned to the tracked mutation observer.
  final int id;

  /// Optional human-readable label configured for this mutation.
  final String? label;

  /// Current execution status of the mutation.
  final MutationStatus status;

  /// Variables passed to the most recent mutation invocation, if any.
  final Object? variables;

  /// Data returned by the most recent successful mutation, if any.
  final Object? data;

  /// Error thrown by the most recent failed mutation, if any.
  final Object? error;

  /// Timestamp when the most recent mutation was submitted, if any.
  final DateTime? submittedAt;

  /// Whether the underlying [MutationObserver] is still active (not disposed).
  final bool isActive;

  /// Creates an immutable [MutationCacheEntry].
  const MutationCacheEntry({
    required this.id,
    required this.label,
    required this.status,
    required this.variables,
    required this.data,
    required this.error,
    required this.submittedAt,
    required this.isActive,
  });

  /// Display title falling back to `Mutation #<id>` when [label] is omitted.
  String get displayLabel =>
      (label != null && label!.trim().isNotEmpty) ? label! : 'Mutation #$id';
}
