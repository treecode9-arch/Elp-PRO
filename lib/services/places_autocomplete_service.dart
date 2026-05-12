// Conditional export: uses HTTP on mobile, JS interop on web.
export 'places_autocomplete_http.dart'
    if (dart.library.js_interop) 'places_autocomplete_web.dart';
