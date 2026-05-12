int parseFirestoreInt(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  // Int64 from fixnum is not supported by dart2js (web).
  // It exposes toInt() — use it before falling back to toString().
  try {
    return (value as dynamic).toInt() as int;
  } catch (_) {}
  return int.tryParse(value.toString()) ?? fallback;
}

double parseFirestoreDouble(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  // Int64 from fixnum is not supported by dart2js (web).
  try {
    return (value as dynamic).toDouble() as double;
  } catch (_) {}
  return double.tryParse(value.toString()) ?? fallback;
}
