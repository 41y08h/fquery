/// Formats [timestamp] relative to [now] (for example, `5s ago` or `Never`).
String formatRelativeTime(DateTime? timestamp, DateTime now) {
  if (timestamp == null) return 'Never';
  final diff = now.difference(timestamp);
  if (diff.isNegative || diff.inSeconds < 1) return 'just now';
  if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  return '${diff.inDays}d ago';
}

/// Formats [timestamp] as local wall-clock `HH:MM:SS.mmm`, or `—` if null.
String formatClockTime(DateTime? timestamp) {
  if (timestamp == null) return '—';
  final local = timestamp.toLocal();
  final h = local.hour.toString().padLeft(2, '0');
  final m = local.minute.toString().padLeft(2, '0');
  final s = local.second.toString().padLeft(2, '0');
  final ms = local.millisecond.toString().padLeft(3, '0');
  return '$h:$m:$s.$ms';
}

/// Formats a [Duration] concisely for cache/stale metadata display.
String formatDurationShort(Duration duration) {
  if (duration == Duration.zero) return '0ms';
  if (duration.inMilliseconds < 1000) return '${duration.inMilliseconds}ms';
  if (duration.inSeconds < 60) {
    final remMs = duration.inMilliseconds % 1000;
    return remMs == 0
        ? '${duration.inSeconds}s'
        : '${(duration.inMilliseconds / 1000).toStringAsFixed(1)}s';
  }
  if (duration.inMinutes < 60) {
    final remSec = duration.inSeconds % 60;
    return remSec == 0
        ? '${duration.inMinutes}m'
        : '${duration.inMinutes}m ${remSec}s';
  }
  final remMin = duration.inMinutes % 60;
  return remMin == 0
      ? '${duration.inHours}h'
      : '${duration.inHours}h ${remMin}m';
}
