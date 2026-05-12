// Web-specific geocoding and directions using Google Maps JS SDK.
// Avoids CORS issues by calling JS services directly in the browser.
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:flutter/foundation.dart';

/// Geocode an address to (lat, lng) using the JS Geocoder.
Future<({double lat, double lng})?> geocodeAddressWeb(String address) async {
  try {
    final google = globalContext['google'] as JSObject?;
    if (google == null) {
      debugPrint('[GeocoderWeb] google is not defined');
      return null;
    }

    final geocoder = _Geocoder();

    final request = JSObject()
      ..['address'] = address.toJS;

    final completer = Completer<({double lat, double lng})?>();

    void onResult(JSAny? resultsRaw, JSAny? statusRaw) {
      final status = (statusRaw as JSString?)?.toDart ?? '';
      if (status != 'OK' || resultsRaw == null) {
        debugPrint('[GeocoderWeb] Status: $status');
        completer.complete(null);
        return;
      }

      final results = resultsRaw as JSArray;
      if (results.length == 0) {
        completer.complete(null);
        return;
      }

      final first = results[0] as JSObject;
      final geometry = first['geometry'] as JSObject;
      final location = geometry['location'] as JSObject;

      // location.lat() and location.lng() are methods
      final lat = (location.callMethod('lat'.toJS) as JSNumber).toDartDouble;
      final lng = (location.callMethod('lng'.toJS) as JSNumber).toDartDouble;

      completer.complete((lat: lat, lng: lng));
    }

    geocoder.geocode(request, onResult.toJS);

    return completer.future;
  } catch (e) {
    debugPrint('[GeocoderWeb] Exception: $e');
    return null;
  }
}

/// Fetch route directions using the JS DirectionsService.
/// Returns decoded polyline points + distance/duration text.
Future<({List<({double lat, double lng})> points, String distance, String duration})?> fetchRouteWeb(
  double originLat,
  double originLng,
  double destLat,
  double destLng,
) async {
  try {
    final google = globalContext['google'] as JSObject?;
    if (google == null) {
      debugPrint('[DirectionsWeb] google is not defined');
      return null;
    }

    final service = _DirectionsService();

    final origin = _LatLng(originLat.toJS, originLng.toJS);
    final destination = _LatLng(destLat.toJS, destLng.toJS);

    // google.maps.TravelMode.DRIVING
    final maps = (google['maps'] as JSObject);
    final travelMode = (maps['TravelMode'] as JSObject)['DRIVING'] as JSAny;

    final request = JSObject()
      ..['origin'] = origin
      ..['destination'] = destination
      ..['travelMode'] = travelMode;

    final completer = Completer<({List<({double lat, double lng})> points, String distance, String duration})?>();

    void onResult(JSAny? resultRaw, JSAny? statusRaw) {
      final status = (statusRaw as JSString?)?.toDart ?? '';
      if (status != 'OK' || resultRaw == null) {
        debugPrint('[DirectionsWeb] Status: $status');
        completer.complete(null);
        return;
      }

      final result = resultRaw as JSObject;
      final routes = result['routes'] as JSArray;
      if (routes.length == 0) {
        completer.complete(null);
        return;
      }

      final route = routes[0] as JSObject;
      final legs = route['legs'] as JSArray;
      if (legs.length == 0) {
        completer.complete(null);
        return;
      }

      final leg = legs[0] as JSObject;
      final distanceText = ((leg['distance'] as JSObject)['text'] as JSString).toDart;
      final durationText = ((leg['duration'] as JSObject)['text'] as JSString).toDart;

      // Decode overview_path (array of LatLng)
      final overviewPath = route['overview_path'] as JSArray;
      final points = <({double lat, double lng})>[];
      for (var i = 0; i < overviewPath.length; i++) {
        final pt = overviewPath[i] as JSObject;
        final lat = (pt.callMethod('lat'.toJS) as JSNumber).toDartDouble;
        final lng = (pt.callMethod('lng'.toJS) as JSNumber).toDartDouble;
        points.add((lat: lat, lng: lng));
      }

      completer.complete((
        points: points,
        distance: distanceText,
        duration: durationText,
      ));
    }

    service.route(request, onResult.toJS);

    return completer.future;
  } catch (e) {
    debugPrint('[DirectionsWeb] Exception: $e');
    return null;
  }
}

// ── JS interop bindings ──

@JS('google.maps.Geocoder')
extension type _Geocoder._(JSObject _) implements JSObject {
  external _Geocoder();
  external void geocode(JSObject request, JSFunction callback);
}

@JS('google.maps.DirectionsService')
extension type _DirectionsService._(JSObject _) implements JSObject {
  external _DirectionsService();
  external void route(JSObject request, JSFunction callback);
}

@JS('google.maps.LatLng')
extension type _LatLng._(JSObject _) implements JSObject {
  external _LatLng(JSNumber lat, JSNumber lng);
}
