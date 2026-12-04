
// Readers for yusal-api JSON: times as UTC ISO-8601, enums by name.
// Field names are the models' names in snake_case.

DateTime? jsonTimeOrNull(Object? v) =>
    v == null ? null : DateTime.parse(v as String);

DateTime jsonTime(Object? v) => DateTime.parse(v! as String);

String? ts(DateTime? t) => t?.toUtc().toIso8601String();

List<String> jsonStrings(Object? v) =>
    [for (final s in v as List? ?? const []) s as String];

List<Map<String, dynamic>> jsonMaps(Object? v) =>
    [for (final m in v as List? ?? const []) m as Map<String, dynamic>];

int? jsonInt(Object? v) => (v as num?)?.toInt();

T jsonEnum<T extends Enum>(List<T> values, Object? v, T fallback) {
  for (final e in values) {
    if (e.name == v) return e;
  }
  return fallback;
}

extension JsonString on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
