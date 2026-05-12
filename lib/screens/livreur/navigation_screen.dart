import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_compass/flutter_compass.dart';
import '../../config/app_constants.dart';
import '../../services/maps_service.dart' as maps_web;

class NavigationScreen extends StatefulWidget {
  final String deliveryAddress;
  final String clientName;

  const NavigationScreen({
    super.key,
    required this.deliveryAddress,
    required this.clientName,
  });

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  GoogleMapController? _mapController;
  Position? _currentPosition;
  LatLng? _destination;
  List<LatLng> _routePoints = [];
  String _distance = '';
  String _duration = '';
  bool _isLoading = true;
  String? _error;
  StreamSubscription<Position>? _positionStream;
  StreamSubscription<CompassEvent>? _compassSubscription;
  // ValueNotifier évite de rebuilder tout le widget tree à chaque événement boussole
  final _headingNotifier = ValueNotifier<double>(0.0);
  bool _compassMode = true;

  static const LatLng _dakar = LatLng(14.6937, -17.4441);

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    _compassSubscription?.cancel();
    _mapController?.dispose();
    _headingNotifier.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    try {
      await _requestPermission();
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (!mounted) return;
      setState(() => _currentPosition = pos);

      final dest = await _geocodeAddress(widget.deliveryAddress);
      if (!mounted) return;
      if (dest == null) {
        setState(() {
          _error = 'Adresse introuvable. Vérifiez l\'adresse de livraison.';
          _isLoading = false;
        });
        return;
      }
      setState(() => _destination = dest);

      await _fetchRoute(LatLng(pos.latitude, pos.longitude), dest);

      _positionStream =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 15,
            ),
          ).listen((p) {
            if (!mounted) return;
            setState(() => _currentPosition = p);
            if (_compassMode) {
              _mapController?.animateCamera(
                CameraUpdate.newCameraPosition(
                  CameraPosition(
                    target: LatLng(p.latitude, p.longitude),
                    bearing: _headingNotifier.value,
                    zoom: 17.0,
                    tilt: 45.0,
                  ),
                ),
              );
            }
          });

      // Compass not available on web
      if (!kIsWeb) {
        _compassSubscription = FlutterCompass.events?.listen((
          CompassEvent event,
        ) {
          final h = event.heading;
          if (h == null || !mounted) return;

          // Ignorer les micro-changements < 1° pour éviter le tremblement
          if ((_headingNotifier.value - h).abs() < 1.0) return;

          // ValueNotifier : seul le ValueListenableBuilder de l'icône se rebuild
          _headingNotifier.value = h;
          if (_compassMode && _currentPosition != null) {
            // moveCamera (instantané) au lieu de animateCamera (animé)
            // pour suivre la boussole sans délai
            _mapController?.moveCamera(
              CameraUpdate.newCameraPosition(
                CameraPosition(
                  target: LatLng(
                    _currentPosition!.latitude,
                    _currentPosition!.longitude,
                  ),
                  bearing: h,
                  zoom: 17.0,
                  tilt: 45.0,
                ),
              ),
            );
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _requestPermission() async {
    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever) {
      throw Exception(
        'Permission de localisation refusée. Activez-la dans les paramètres.',
      );
    }
  }

  Future<LatLng?> _geocodeAddress(String address) async {
    final fullAddress = '$address, Dakar, Sénégal';

    // 1) On web: use JS SDK Geocoder (avoids CORS)
    if (kIsWeb) {
      try {
        final result = await maps_web.geocodeAddressWeb(fullAddress);
        if (result != null) {
          return LatLng(result.lat, result.lng);
        }
      } catch (_) {}
    }

    // 2) On native: try device geocoder (no API key required)
    if (!kIsWeb) {
      try {
        final candidates = await locationFromAddress(fullAddress);
        if (candidates.isNotEmpty) {
          return LatLng(candidates.first.latitude, candidates.first.longitude);
        }
      } catch (_) {}
    }

    // 3) Fallback: Google Geocoding HTTP API (native only — blocked by CORS on web)
    if (!kIsWeb) {
      try {
        final apiKey = AppConstants.googleMapsApiKey;
        if (apiKey == 'YOUR_MAPS_API_KEY') return null;
        final encoded = Uri.encodeComponent(fullAddress);
        final url =
            'https://maps.googleapis.com/maps/api/geocode/json'
            '?address=$encoded'
            '&key=$apiKey';
        final res = await http.get(Uri.parse(url));
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['status'] == 'OK') {
          final loc =
              (data['results'] as List)[0]['geometry']['location']
                  as Map<String, dynamic>;
          return LatLng(loc['lat'] as double, loc['lng'] as double);
        }
      } catch (_) {}
    }

    return null;
  }

  Future<void> _fetchRoute(LatLng origin, LatLng dest) async {
    try {
      // On web: use JS SDK DirectionsService (avoids CORS)
      if (kIsWeb) {
        final result = await maps_web.fetchRouteWeb(
          origin.latitude,
          origin.longitude,
          dest.latitude,
          dest.longitude,
        );
        if (result != null && mounted) {
          setState(() {
            _routePoints = result.points
                .map((p) => LatLng(p.lat, p.lng))
                .toList();
            _distance = result.distance;
            _duration = result.duration;
            _isLoading = false;
          });
          await Future.delayed(const Duration(milliseconds: 400));
          _mapController?.animateCamera(
            CameraUpdate.newLatLngBounds(_boundsFromLatLngs([origin, dest]), 80),
          );
          return;
        }
      }

      // On native: use Directions HTTP API
      final url =
          'https://maps.googleapis.com/maps/api/directions/json'
          '?origin=${origin.latitude},${origin.longitude}'
          '&destination=${dest.latitude},${dest.longitude}'
          '&key=${AppConstants.googleMapsApiKey}';
      final res = await http.get(Uri.parse(url));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (data['status'] == 'OK') {
        final route = (data['routes'] as List)[0] as Map<String, dynamic>;
        final leg = (route['legs'] as List)[0] as Map<String, dynamic>;
        final points = _decodePolyline(
          route['overview_polyline']['points'] as String,
        );
        if (!mounted) return;
        setState(() {
          _routePoints = points;
          _distance = leg['distance']['text'] as String;
          _duration = leg['duration']['text'] as String;
          _isLoading = false;
        });
        await Future.delayed(const Duration(milliseconds: 400));
        _mapController?.animateCamera(
          CameraUpdate.newLatLngBounds(_boundsFromLatLngs([origin, dest]), 80),
        );
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<LatLng> _decodePolyline(String encoded) {
    final List<LatLng> points = [];
    int index = 0;
    final int len = encoded.length;
    int lat = 0, lng = 0;
    while (index < len) {
      int b, shift = 0, result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      points.add(LatLng(lat / 1e5, lng / 1e5));
    }
    return points;
  }

  LatLngBounds _boundsFromLatLngs(List<LatLng> points) {
    double minLat = points[0].latitude, maxLat = points[0].latitude;
    double minLng = points[0].longitude, maxLng = points[0].longitude;
    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    return LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );
  }

  void _toggleCompassMode() {
    setState(() => _compassMode = !_compassMode);
    if (!_compassMode && _currentPosition != null && _destination != null) {
      _mapController?.animateCamera(
        CameraUpdate.newLatLngBounds(
          _boundsFromLatLngs([
            LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
            _destination!,
          ]),
          80,
        ),
      );
    } else if (_compassMode && _currentPosition != null) {
      _mapController?.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: LatLng(
              _currentPosition!.latitude,
              _currentPosition!.longitude,
            ),
            bearing: _headingNotifier.value,
            zoom: 17.0,
            tilt: 45.0,
          ),
        ),
      );
    }
  }

  Future<void> _recalculate() async {
    if (_currentPosition == null || _destination == null) return;
    setState(() {
      _isLoading = true;
      _routePoints = [];
    });
    await _fetchRoute(
      LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
      _destination!,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Navigation avec boussole non disponible sur web
    if (kIsWeb) {
      return Scaffold(
        backgroundColor: const Color(0xFFF2F2F7),
        appBar: AppBar(title: const Text('Navigation')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.explore_off, size: 28, color: AppColors.warning),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Navigation non disponible sur web',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: AppColors.label),
                ),
                const SizedBox(height: 8),
                const Text(
                  'La navigation avec boussole et magnétisme n\'est disponible que sur les applications mobiles Android et iOS.\n\nUtilisez l\'application mobile pour une expérience de navigation optimale.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: AppColors.tertiaryLabel),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final currentPos = _currentPosition;
    final dest = _destination;

    final markers = <Marker>{};
    if (currentPos != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('livreur'),
          position: LatLng(currentPos.latitude, currentPos.longitude),
          infoWindow: const InfoWindow(title: 'Ma position'),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueAzure,
          ),
        ),
      );
    }
    if (dest != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('destination'),
          position: dest,
          infoWindow: InfoWindow(
            title: widget.clientName,
            snippet: widget.deliveryAddress,
          ),
        ),
      );
    }

    final polylines = _routePoints.isNotEmpty
        ? {
            Polyline(
              polylineId: const PolylineId('route'),
              points: _routePoints,
              color: const Color(0xFF1565C0),
              width: 5,
            ),
          }
        : <Polyline>{};

    final initialCamera = currentPos != null
        ? CameraPosition(
            target: LatLng(currentPos.latitude, currentPos.longitude),
            zoom: 14,
          )
        : const CameraPosition(target: _dakar, zoom: 12);

    if (_error != null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF2F2F7),
        appBar: AppBar(title: Text(widget.clientName)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.error_outline, size: 28, color: AppColors.error),
                ),
                const SizedBox(height: 16),
                Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: AppColors.label)),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.clientName, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: Icon(
              _compassMode ? Icons.explore : Icons.explore_off,
              color: _compassMode ? Colors.lightBlueAccent : null,
            ),
            tooltip: _compassMode ? 'Désactiver boussole' : 'Activer boussole',
            onPressed: _toggleCompassMode,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Recalculer',
            onPressed: _recalculate,
          ),
        ],
      ),
      body: Stack(
        children: [
          GoogleMap(
            onMapCreated: (c) => _mapController = c,
            initialCameraPosition: initialCamera,
            markers: markers,
            polylines: polylines,
            myLocationEnabled: false,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: true,
            mapToolbarEnabled: false,
            rotateGesturesEnabled: true,
          ),
          // Indicateur boussole
          if (_compassMode)
            Positioned(
              top: 12,
              right: 12,
              child: GestureDetector(
                onTap: _toggleCompassMode,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: const [
                      BoxShadow(blurRadius: 6, color: Color(0x33000000)),
                    ],
                  ),
                  child: ValueListenableBuilder<double>(
                    valueListenable: _headingNotifier,
                    builder: (_, heading, child) => Transform.rotate(
                      angle: -heading * (3.141592653589793 / 180),
                      child: child,
                    ),
                    child: const Icon(
                      Icons.navigation,
                      color: Color(0xFF1565C0),
                      size: 28,
                    ),
                  ),
                ),
              ),
            ),
          if (_isLoading)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0x66FFFFFF),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
          // Bottom info panel
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                boxShadow: [
                  BoxShadow(blurRadius: 12, color: Color(0x18000000)),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: AppColors.error.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Icon(Icons.location_on, color: AppColors.error, size: 16),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.deliveryAddress,
                          style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15, letterSpacing: -0.41),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (_distance.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const SizedBox(width: 40),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.route_outlined, size: 14, color: AppColors.primary),
                              const SizedBox(width: 4),
                              Text(
                                '$_distance · $_duration',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
