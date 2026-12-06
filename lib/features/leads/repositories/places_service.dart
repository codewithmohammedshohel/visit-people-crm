import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/config_service.dart';

class PlacePrediction {
  const PlacePrediction({
    required this.placeId,
    required this.description,
    required this.mainText,
  });
  final String placeId;
  final String description;
  final String mainText;
}

class NearbyPlace {
  const NearbyPlace({
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    required this.phone,
    required this.category,
  });
  final String name;
  final String address;
  final double lat;
  final double lng;
  final String phone;

  /// Extracted from Place types: restaurant, grocery, pharmacy, etc.
  final String category;
}

class PlaceDetails {
  const PlaceDetails({
    required this.name,
    required this.address,
    required this.phone,
    required this.website,
    required this.lat,
    required this.lng,
    required this.category,
  });
  final String name;
  final String address;
  final String phone;
  final String website;
  final double lat;
  final double lng;
  final String category;
}

class PlacesService {
  PlacesService(this._dio, this._apiKey);

  final Dio _dio;
  final String _apiKey;

  static const _base = 'https://maps.googleapis.com/maps/api/place';

  Future<List<PlacePrediction>> autocomplete(String input) async {
    if (input.trim().length < 3) return [];
    if (_apiKey.trim().isEmpty) {
      // Free no-credential fallback: OpenStreetMap Nominatim.
      return _nominatimAutocomplete(input);
    }
    try {
      final response = await _dio.get(
        '$_base/autocomplete/json',
        queryParameters: {
          'input': input,
          'key': _apiKey.trim(),
          'components': 'country:bd',
          'language': 'en',
        },
        options: Options(receiveTimeout: const Duration(seconds: 8)),
      );
      final predictions = response.data['predictions'] as List<dynamic>? ?? [];
      return predictions
          .whereType<Map<String, dynamic>>()
          .map((p) {
            final structure = p['structured_formatting'] as Map<String, dynamic>? ?? {};
            return PlacePrediction(
              placeId: '${p['place_id'] ?? ''}',
              description: '${p['description'] ?? ''}',
              mainText: '${structure['main_text'] ?? p['description'] ?? ''}',
            );
          })
          .where((p) => p.placeId.isNotEmpty)
          .toList();
    } on Exception {
      return [];
    }
  }

  Future<PlaceDetails?> details(String placeId) async {
    if (_apiKey.trim().isEmpty) {
      return _nominatimDetails(placeId);
    }
    try {
      final response = await _dio.get(
        '$_base/details/json',
        queryParameters: {
          'place_id': placeId,
          'key': _apiKey.trim(),
          'fields': 'name,formatted_address,formatted_phone_number,website,geometry,types',
          'language': 'en',
        },
        options: Options(receiveTimeout: const Duration(seconds: 8)),
      );
      final result = response.data['result'] as Map<String, dynamic>?;
      if (result == null) return null;
      final geometry = result['geometry'] as Map<String, dynamic>? ?? {};
      final location = geometry['location'] as Map<String, dynamic>? ?? {};
      final types = (result['types'] as List<dynamic>? ?? []).map((e) => '$e').toList();
      return PlaceDetails(
        name: '${result['name'] ?? ''}',
        address: '${result['formatted_address'] ?? ''}',
        phone: '${result['formatted_phone_number'] ?? ''}',
        website: '${result['website'] ?? ''}',
        lat: (location['lat'] as num?)?.toDouble() ?? 0,
        lng: (location['lng'] as num?)?.toDouble() ?? 0,
        category: _categoryFromTypes(types),
      );
    } on Exception {
      return null;
    }
  }

  Future<List<NearbyPlace>> nearby(double lat, double lng, {int radius = 1000}) async {
    if (_apiKey.trim().isEmpty) {
      // Free no-credential fallback: Overpass API.
      return _overpassNearby(lat, lng, radius);
    }
    final query = {
      'location': '$lat,$lng',
      'radius': '$radius',
      'key': _apiKey.trim(),
      'language': 'en',
    };
    final safeQuery = {...query, 'key': '<redacted>'};
    debugPrint('Places Nearby request: $_base/nearbysearch/json $safeQuery');
    try {
      final response = await _dio.get(
        '$_base/nearbysearch/json',
        queryParameters: query,
        options: Options(receiveTimeout: const Duration(seconds: 10)),
      );
      debugPrint(
        'Places Nearby response: HTTP ${response.statusCode} body=${response.data}',
      );
      final data = response.data as Map<String, dynamic>? ?? {};
      final status = '${data['status'] ?? ''}';
      if (status.isNotEmpty && status != 'OK') {
        debugPrint(
          'Places Nearby error status=$status '
          'error_message=${data['error_message'] ?? ''}',
        );
        if (status == 'REQUEST_DENIED' || status == 'INVALID_REQUEST' || status == 'OVER_QUERY_LIMIT') {
          // Fall back to free OpenStreetMap data if Google Places isn't enabled.
          final fallback = await _overpassNearby(lat, lng, radius);
          if (fallback.isNotEmpty) return fallback;
          return kDebugMode ? _developmentFallback(lat, lng) : [];
        }
        return kDebugMode ? _developmentFallback(lat, lng) : [];
      }
      final results = data['results'] as List<dynamic>? ?? [];
      final places = results
          .whereType<Map<String, dynamic>>()
          .map((r) {
            final location = (r['geometry'] as Map<String, dynamic>? ?? {})['location']
                as Map<String, dynamic>? ?? {};
            final types = (r['types'] as List<dynamic>? ?? []).map((e) => '$e').toList();
            return NearbyPlace(
              name: '${r['name'] ?? ''}',
              address: '${r['vicinity'] ?? ''}',
              lat: (location['lat'] as num?)?.toDouble() ?? 0,
              lng: (location['lng'] as num?)?.toDouble() ?? 0,
              phone: '',
              category: _categoryFromTypes(types),
            );
          })
          .where((p) => p.name.isNotEmpty)
          .toList();
      if (places.isEmpty && kDebugMode) return _developmentFallback(lat, lng);
      return places;
    } on Exception catch (e) {
      debugPrint('Places Nearby exception: $e');
      final fallback = await _overpassNearby(lat, lng, radius);
      if (fallback.isNotEmpty) return fallback;
      return kDebugMode ? _developmentFallback(lat, lng) : [];
    }
  }

  List<NearbyPlace> _developmentFallback(double lat, double lng) => [
        NearbyPlace(
          name: 'Sample Restaurant',
          address: 'Development fallback',
          lat: lat,
          lng: lng,
          phone: '',
          category: 'Restaurant',
        ),
        NearbyPlace(
          name: 'Sample Grocery',
          address: 'Development fallback',
          lat: lat,
          lng: lng,
          phone: '',
          category: 'Grocery',
        ),
      ];

  Future<List<PlacePrediction>> _nominatimAutocomplete(String input) async {
    try {
      final response = await _dio.get(
        'https://nominatim.openstreetmap.org/search',
        queryParameters: {'format': 'json', 'q': input, 'limit': 5},
        options: Options(headers: {'User-Agent': 'VisitPeopleCRM/1.0'}, receiveTimeout: const Duration(seconds: 8)),
      );
      final results = response.data as List<dynamic>? ?? [];
      return results.whereType<Map<String, dynamic>>().map((r) {
        final name = '${r['name'] ?? r['display_name'] ?? ''}';
        final display = '${r['display_name'] ?? ''}';
        final lat = r['lat']; final lon = r['lon'];
        return PlacePrediction(
          placeId: 'nominatim:$lat,$lon',
          description: display,
          mainText: name.isNotEmpty ? name : display,
        );
      }).toList();
    } on Exception {
      return [];
    }
  }

  Future<PlaceDetails?> _nominatimDetails(String placeId) async {
    try {
      final id = placeId.startsWith('nominatim:') ? placeId.substring(10) : placeId;
      final parts = id.split(',');
      if (parts.length != 2) return null;
      final response = await _dio.get(
        'https://nominatim.openstreetmap.org/reverse',
        queryParameters: {'format': 'json', 'lat': parts[0], 'lon': parts[1]},
        options: Options(headers: {'User-Agent': 'VisitPeopleCRM/1.0'}, receiveTimeout: const Duration(seconds: 8)),
      );
      final r = response.data as Map<String, dynamic>?;
      if (r == null) return null;
      return PlaceDetails(
        name: '${r['name'] ?? ''}',
        address: '${r['display_name'] ?? ''}',
        phone: '',
        website: '',
        lat: double.tryParse(parts[0]) ?? 0,
        lng: double.tryParse(parts[1]) ?? 0,
        category: 'Other',
      );
    } on Exception {
      return null;
    }
  }

  Future<List<NearbyPlace>> _overpassNearby(double lat, double lng, int radius) async {
    try {
      const query = '''[out:json][timeout:25];(node["amenity"~"restaurant|cafe|pharmacy"](around:RADIUS,LAT,LNG);node["shop"](around:RADIUS,LAT,LNG););out body;''';
      final q = query.replaceAll('RADIUS', '$radius').replaceAll('LAT', '$lat').replaceAll('LNG', '$lng');
      final response = await _dio.post(
        'https://overpass-api.de/api/interpreter',
        data: q,
        options: Options(contentType: 'text/plain', headers: {'User-Agent': 'VisitPeopleCRM/1.0'}, receiveTimeout: const Duration(seconds: 25)),
      );
      final elements = response.data['elements'] as List<dynamic>? ?? [];
      return elements.whereType<Map<String, dynamic>>().map((e) {
        final tags = e['tags'] as Map<String, dynamic>? ?? {};
        final name = '${tags['name'] ?? ''}';
        final amenity = '${tags['amenity'] ?? ''}';
        final shop = '${tags['shop'] ?? ''}';
        final type = '$amenity $shop';
        return NearbyPlace(
          name: name.isNotEmpty ? name : 'Unnamed business',
          address: '${tags['addr:street'] ?? ''} ${tags['addr:housenumber'] ?? ''}'.trim(),
          lat: (e['lat'] as num?)?.toDouble() ?? 0,
          lng: (e['lon'] as num?)?.toDouble() ?? 0,
          phone: '${tags['phone'] ?? tags['contact:phone'] ?? ''}',
          category: type.contains('pharmacy') ? 'Pharmacy' : (type.contains('restaurant') || type.contains('cafe') ? 'Restaurant' : 'Retail'),
        );
      }).where((p) => p.name.isNotEmpty).toList();
    } on Exception {
      return [];
    }
  }

  String _categoryFromTypes(List<String> types) {
    if (types.contains('restaurant') || types.contains('food')) return 'Restaurant';
    if (types.contains('grocery_or_supermarket') || types.contains('supermarket')) return 'Grocery';
    if (types.contains('pharmacy')) return 'Pharmacy';
    if (types.contains('store') || types.contains('shopping_mall')) return 'Retail';
    return 'Other';
  }
}

final placesServiceProvider = Provider<PlacesService>((ref) {
  return PlacesService(Dio(), ref.watch(configProvider).mapsKey);
});
