// Conditional export: stub on mobile, JS interop on web.
export 'maps_stub_service.dart'
    if (dart.library.js_interop) 'maps_web_service.dart';
