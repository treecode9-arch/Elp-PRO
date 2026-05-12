// HTTP-based Places Autocomplete — used on mobile (Android / iOS).
// Works fine on native platforms where CORS restrictions do not apply.
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/env.dart';

class PlaceSuggestion {
  final String placeId;
  final String description;

  PlaceSuggestion({required this.placeId, required this.description});
}

Future<List<PlaceSuggestion>> fetchPlaceSuggestions(
  String input, {
  String country = 'sn',
}) async {
  final apiKey = Env.googlePlacesApiKey;
  if (apiKey.isEmpty) {
    debugPrint('[AddressAutocomplete] API key is empty!');
    return [];
  }

  final uri = Uri.https(
    'maps.googleapis.com',
    '/maps/api/place/autocomplete/json',
    {
      'input': input,
      'components': 'country:${country.toLowerCase()}',
      'language': 'fr',
      'key': apiKey,
    },
  );

  try {
    debugPrint('[AddressAutocomplete] Fetching: $input');
    final response = await http.get(uri);
    debugPrint('[AddressAutocomplete] Status: ${response.statusCode}');

    if (response.statusCode == 200) {
      final data = json.decode(response.body) as Map<String, dynamic>;
      final status = data['status'] as String?;

      if (status != 'OK' && status != 'ZERO_RESULTS') {
        debugPrint(
          '[AddressAutocomplete] API error: $status - ${data['error_message']}',
        );
        return [];
      }

      final predictions = data['predictions'] as List<dynamic>? ?? [];
      return predictions
          .map(
            (p) => PlaceSuggestion(
              placeId: p['place_id'] as String,
              description: p['description'] as String,
            ),
          )
          .toList();
    }
  } catch (e) {
    debugPrint('[AddressAutocomplete] Exception: $e');
  }
  return [];
}
