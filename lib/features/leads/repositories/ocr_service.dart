import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const String kGeminiApiKey = String.fromEnvironment(
  'GEMINI_API_KEY',
  defaultValue: '',
);

class CardScanResult {
  const CardScanResult({
    required this.contactPersonName,
    required this.designation,
    required this.businessName,
    required this.phoneNumbers,
    required this.email,
    required this.website,
    required this.fullAddress,
    required this.businessCategory,
  });

  final String contactPersonName;
  final String designation;
  final String businessName;
  final List<String> phoneNumbers;
  final String email;
  final String website;
  final String fullAddress;
  final String businessCategory;

  String get primaryPhone => phoneNumbers.isEmpty ? '' : phoneNumbers.first;

  factory CardScanResult.fromJson(Map<String, dynamic> json) {
    final phones = (json['phone_numbers'] as List<dynamic>? ?? [])
        .map((e) => '$e'.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final rawCategory = '${json['business_category'] ?? 'Other'}';
    const allowed = ['Restaurant', 'Grocery', 'Pharmacy', 'Retail', 'Other'];
    return CardScanResult(
      contactPersonName: '${json['contact_person_name'] ?? ''}'.trim(),
      designation: '${json['designation'] ?? ''}'.trim(),
      businessName: '${json['business_name'] ?? ''}'.trim(),
      phoneNumbers: phones,
      email: '${json['email'] ?? ''}'.trim(),
      website: '${json['website'] ?? ''}'.trim(),
      fullAddress: '${json['full_address'] ?? ''}'.trim(),
      businessCategory: allowed.contains(rawCategory) ? rawCategory : 'Other',
    );
  }

  Map<String, dynamic> toJson() => {
        'contact_person_name': contactPersonName,
        'designation': designation,
        'business_name': businessName,
        'phone_numbers': phoneNumbers,
        'email': email,
        'website': website,
        'full_address': fullAddress,
        'business_category': businessCategory,
      };
}

/// Gemini 2.5 Flash OCR client using the REST API (Dio).
class OcrService {
  OcrService(this._dio);
  final Dio _dio;

  static const _endpoint =
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent';

  Future<CardScanResult> extractCard(List<int> imageBytes) async {
    if (kGeminiApiKey.isEmpty) {
      throw StateError(
        'Gemini API key missing. Rebuild with --dart-define=GEMINI_API_KEY=...',
      );
    }

    const schema = {
      'type': 'OBJECT',
      'properties': {
        'contact_person_name': {'type': 'STRING'},
        'designation': {'type': 'STRING'},
        'business_name': {'type': 'STRING'},
        'phone_numbers': {
          'type': 'ARRAY',
          'items': {'type': 'STRING'},
        },
        'email': {'type': 'STRING'},
        'website': {'type': 'STRING'},
        'full_address': {'type': 'STRING'},
        'business_category': {
          'type': 'STRING',
          'enum': ['Restaurant', 'Grocery', 'Pharmacy', 'Retail', 'Other'],
        },
      },
      'required': [
        'contact_person_name',
        'designation',
        'business_name',
        'phone_numbers',
        'email',
        'website',
        'full_address',
        'business_category',
      ],
    };

    final body = {
      'contents': [
        {
          'parts': [
            {
              'text': 'Read this visiting card and extract all contact details. '
                  'Return only the structured JSON defined by the schema. '
                  'Use an empty string or empty list when a field is missing.'
            },
            {
              'inline_data': {
                'mime_type': 'image/jpeg',
                'data': base64Encode(imageBytes),
              },
            },
          ],
        },
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'responseSchema': schema,
      },
    };

    try {
      final response = await _dio.post(
        _endpoint,
        queryParameters: {'key': kGeminiApiKey},
        data: body,
        options: Options(
          contentType: 'application/json',
          receiveTimeout: const Duration(seconds: 45),
          sendTimeout: const Duration(seconds: 45),
        ),
      );

      final data = response.data as Map<String, dynamic>;
      final candidates = data['candidates'] as List<dynamic>? ?? [];
      if (candidates.isEmpty) {
        throw const FormatException('Gemini returned no candidates.');
      }
      final candidate = candidates.first as Map<String, dynamic>;
      final content = candidate['content'] as Map<String, dynamic>? ?? {};
      final parts = content['parts'] as List<dynamic>? ?? [];
      final text = (parts.isNotEmpty ? parts.first : null) is Map<String, dynamic>
          ? '${(parts.first as Map<String, dynamic>)['text'] ?? ''}'
          : '';
      if (text.trim().isEmpty) {
        throw const FormatException('Gemini returned an empty response.');
      }
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Gemini response was not a JSON object.');
      }
      return CardScanResult.fromJson(decoded);
    } on FormatException {
      rethrow;
    } on DioException catch (e) {
      throw Exception('Gemini request failed: ${e.message ?? e.type.name}');
    }
  }
}

final ocrServiceProvider = Provider<OcrService>((ref) {
  return OcrService(Dio());
});
