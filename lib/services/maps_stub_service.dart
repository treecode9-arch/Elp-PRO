// Stub for non-web platforms — returns null so callers fall through to HTTP.

Future<({double lat, double lng})?> geocodeAddressWeb(String address) async {
  return null;
}

Future<({List<({double lat, double lng})> points, String distance, String duration})?> fetchRouteWeb(
  double originLat,
  double originLng,
  double destLat,
  double destLng,
) async {
  return null;
}
