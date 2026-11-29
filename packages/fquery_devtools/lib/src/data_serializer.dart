import 'dart:convert';

import 'package:fquery_core/fquery_core.dart';
import 'package:fquery_devtools/src/models.dart';

/// Converts arbitrary cached query data into an inspectable hierarchy of
/// primitives, [List]s, and string-keyed [Map]s.
Object? normalizeForInspection(
  Object? value, {
  FqueryDataSerializer? serializer,
}) {
  final visited = Set<Object>.identity();
  return _normalize(value, serializer: serializer, visited: visited);
}

/// Formats a normalized or raw value into indented JSON (or string fallback)
/// suitable for copying to the clipboard.
String formatInspectableText(
  Object? value, {
  FqueryDataSerializer? serializer,
}) {
  final normalized = normalizeForInspection(value, serializer: serializer);
  if (normalized is Map || normalized is List) {
    return const JsonEncoder.withIndent('  ').convert(normalized);
  }
  return normalized?.toString() ?? 'null';
}

Object? _normalize(
  Object? value, {
  required FqueryDataSerializer? serializer,
  required Set<Object> visited,
}) {
  if (value == null || value is bool || value is num || value is String) {
    return value;
  }
  if (value is DateTime) return value.toIso8601String();
  if (value is Duration) return value.toString();
  if (value is Enum) return value.name;

  if (!visited.add(value)) {
    return '<circular ${value.runtimeType}>';
  }

  try {
    if (value is InfiniteQueryData) {
      return <String, Object?>{
        'pages': value.pages
            .map((e) => _normalize(e, serializer: serializer, visited: visited))
            .toList(),
        'pageParams': value.pageParams
            .map((e) => _normalize(e, serializer: serializer, visited: visited))
            .toList(),
      };
    }

    if (value is FetchMeta) {
      return <String, Object?>{'direction': value.direction.name};
    }

    if (value is Map) {
      return <String, Object?>{
        for (final entry in value.entries)
          entry.key.toString(): _normalize(
            entry.value,
            serializer: serializer,
            visited: visited,
          ),
      };
    }

    if (value is Iterable) {
      return value
          .map((e) => _normalize(e, serializer: serializer, visited: visited))
          .toList();
    }

    if (serializer != null) {
      final custom = serializer(value);
      if (!identical(custom, value)) {
        return _normalize(custom, serializer: serializer, visited: visited);
      }
    }

    final reflected = _tryModelSerialization(value);
    if (reflected != null && !identical(reflected, value)) {
      return _normalize(reflected, serializer: serializer, visited: visited);
    }

    return value.toString();
  } finally {
    visited.remove(value);
  }
}

Object? _tryModelSerialization(Object value) {
  // Probe common Dart data-class conventions (`toMap()` and `toJson()`).
  // `toJson()` in generated Dart models often returns a JSON-encoded String.
  try {
    final dynamic dyn = value;
    final Object? asMap = dyn.toMap();
    if (asMap is Map) return asMap;
  } on NoSuchMethodError {
    // Model does not define toMap().
  }

  try {
    final dynamic dyn = value;
    final Object? asJson = dyn.toJson();
    if (asJson is Map || asJson is List) return asJson;
    if (asJson is String) {
      final trimmed = asJson.trimLeft();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        try {
          return jsonDecode(asJson);
        } on FormatException {
          return asJson;
        }
      }
    }
    if (asJson != null && !identical(asJson, value)) return asJson;
  } on NoSuchMethodError {
    // Model does not define toJson().
  }

  return null;
}
