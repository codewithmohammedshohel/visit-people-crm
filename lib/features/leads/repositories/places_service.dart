import 'package:dio/dio.dart';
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
    if (input.trim().length < 3 || _apiKey.trim().isEmpty) return [];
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
    if (_apiKey.trim().isEmpty) return null;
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
    if (_apiKey.trim().isEmpty) return [];
    try {
      final response = await _dio.get(
        '$_base/nearbysearch/json',
        queryParameters: {
          'location': '$lat,$lng',
          'radius': radius,
          'key': _apiKey.trim(),
          'language': 'en',
        },
        options: Options(receiveTimeout: const Duration(seconds: 10)),
      );
      final results = response.data['results'] as List<dynamic>? ?? [];
      return results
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
