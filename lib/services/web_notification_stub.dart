/// Stub for non-web platforms — all calls are no-ops.

void showWebNotification({
  required String title,
  required String body,
  Map<String, dynamic> data = const {},
  void Function(Map<String, dynamic> data)? onTap,
}) {}
