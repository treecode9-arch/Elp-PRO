// Web-based Places Autocomplete — uses Google Maps JavaScript SDK via JS interop.
// Uses the new AutocompleteSuggestion API (recommended since March 2025).
// Falls back to legacy AutocompleteService if new API is unavailable.
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:flutter/foundation.dart';

class PlaceSuggestion {
  final String placeId;
  final String description;

  PlaceSuggestion({required this.placeId, required this.description});
}

Future<List<PlaceSuggestion>> fetchPlaceSuggestions(
  String input, {
  String country = 'sn',
}) async {
  try {
    // Verify the Places library is loaded
    final google = globalContext['google'] as JSObject?;
    if (google == null) {
      debugPrint('[AddressAutocomplete Web] google is not defined – is the Maps JS SDK loaded?');
      return [];
    }

    // Try new API first (AutocompleteSuggestion)
    final newApiResult = await _fetchWithNewApi(input, country);
    if (newApiResult != null) return newApiResult;

    // Fallback to legacy API
    return _fetchWithLegacyApi(input, country);
  } catch (e) {
    debugPrint('[AddressAutocomplete Web] Exception: $e');
    return [];
  }
}

// ── New API: google.maps.places.AutocompleteSuggestion ──

Future<List<PlaceSuggestion>?> _fetchWithNewApi(String input, String country) async {
  try {
    final places = _getPlacesNamespace();
    if (places == null) return null;

    final autocompleteSuggestion = places['AutocompleteSuggestion'] as JSObject?;
    if (autocompleteSuggestion == null) {
      debugPrint('[AddressAutocomplete Web] AutocompleteSuggestion not available, using fallback');
      return null;
    }

    final request = JSObject()
      ..['input'] = input.toJS
      ..['language'] = 'fr'.toJS
      ..['includedRegionCodes'] = [country.toLowerCase().toJS].toJS;

    final fetchFn = autocompleteSuggestion['fetchAutocompleteSuggestions'] as JSFunction?;
    if (fetchFn == null) return null;

    final promise = fetchFn.callAsFunction(autocompleteSuggestion, request) as JSPromise;
    final response = await promise.toDart;

    if (response == null) return [];

    final responseObj = response as JSObject;
    final suggestions = responseObj['suggestions'] as JSArray?;
    if (suggestions == null) return [];

    final results = <PlaceSuggestion>[];
    for (var i = 0; i < suggestions.length; i++) {
      final suggestion = suggestions[i] as JSObject;
      final placePrediction = suggestion['placePrediction'] as JSObject?;
      if (placePrediction == null) continue;

      final placeId = (placePrediction['placeId'] as JSString?)?.toDart ?? '';
      final text = placePrediction['text'] as JSObject?;
      final description = (text?['text'] as JSString?)?.toDart ?? '';

      if (placeId.isNotEmpty && description.isNotEmpty) {
        results.add(PlaceSuggestion(placeId: placeId, description: description));
      }
    }

    return results;
  } catch (e) {
    debugPrint('[AddressAutocomplete Web] New API error: $e – falling back');
    return null;
  }
}

// ── Legacy API: google.maps.places.AutocompleteService ──

Future<List<PlaceSuggestion>> _fetchWithLegacyApi(String input, String country) async {
  try {
    final service = _LegacyAutocompleteService();

    final componentRestrictions = JSObject()..['country'] = country.toLowerCase().toJS;

    final request = JSObject()
      ..['input'] = input.toJS
      ..['componentRestrictions'] = componentRestrictions
      ..['language'] = 'fr'.toJS;

    final completer = Completer<List<PlaceSuggestion>>();

    void onResult(JSAny? predictionsRaw, JSAny? statusRaw) {
      final status = (statusRaw as JSString?)?.toDart ?? '';

      if (status != 'OK') {
        completer.complete([]);
        return;
      }

      if (predictionsRaw == null) {
        completer.complete([]);
        return;
      }

      final predictions = predictionsRaw as JSArray;
      final results = <PlaceSuggestion>[];

      for (var i = 0; i < predictions.length; i++) {
        final p = predictions[i] as JSObject;
        final placeId = (p['place_id'] as JSString?)?.toDart ?? '';
        final description = (p['description'] as JSString?)?.toDart ?? '';
        if (placeId.isNotEmpty) {
          results.add(PlaceSuggestion(placeId: placeId, description: description));
        }
      }

      completer.complete(results);
    }

    service.getPlacePredictions(request, onResult.toJS);

    return completer.future;
  } catch (e) {
    debugPrint('[AddressAutocomplete Web] Legacy API error: $e');
    return [];
  }
}

// ── Helpers ──

JSObject? _getPlacesNamespace() {
  final google = globalContext['google'] as JSObject?;
  final maps = google?['maps'] as JSObject?;
  return maps?['places'] as JSObject?;
}

@JS('google.maps.places.AutocompleteService')
extension type _LegacyAutocompleteService._(JSObject _) implements JSObject {
  external _LegacyAutocompleteService();
  external void getPlacePredictions(
    JSObject request,
    JSFunction callback,
  );
}
