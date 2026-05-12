// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:js_interop';

/// JS binding for the browser Notification API.
@JS('Notification')
extension type _JSNotification._(JSObject _) implements JSObject {
  external factory _JSNotification(JSString title, [JSObject? options]);
  external set onclick(JSFunction? handler);
  external static JSString get permission;
}

/// Shows a browser Notification on web when the app is in the foreground.
void showWebNotification({
  required String title,
  required String body,
  Map<String, dynamic> data = const {},
  void Function(Map<String, dynamic> data)? onTap,
}) {
  try {
    // Check permission is granted.
    if (_JSNotification.permission.toDart != 'granted') return;

    final options = <String, dynamic>{
      'body': body,
      'icon': '/icons/Icon-192.png',
      'badge': '/icons/Icon-192.png',
    }.jsify() as JSObject;

    final notification = _JSNotification(title.toJS, options);

    if (onTap != null) {
      notification.onclick = ((JSAny? _) {
        onTap(data);
      }).toJS as JSFunction;
    }
  } catch (_) {
    // Notification API unavailable or blocked — silently ignore.
  }
}
