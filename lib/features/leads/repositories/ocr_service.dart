import 'dart:convert';
import 'dart:developer' as developer;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Gemini Flash OCR client using the public REST `generateContent` endpoint.
///
/// * Model names are kept in [_candidateModels]; the first supported model wins.
/// * API version path is `v1beta`.
/// * The key is sent via the `x-goog-api-key` header, NOT in the URL, so it is
///   never leaked in logs, error messages or stack traces.
/// * The request body uses the documented `contents[].parts[].inline_data`
///   structure and `generationConfig.responseMimeType` / `responseSchema`.
class OcrService {
  OcrService(this._dio);
  final Dio _dio;

  static const _host = 'https://generativelanguage.googleapis.com';
  static const _apiVersion = 'v1beta';

  /// Supported Gemini vision models, tried in order. `gemini-2.5-flash` is
  /// preferred; `gemini-1.5-flash` is a stable fallback if `2.5` is not
  /// enabled for a given API key/project.
  static const List<String> _candidateModels = [
    'gemini-2.5-flash',
    'gemini-1.5-flash',
  ];

  String _urlForModel(String model) =>
      '$_host/$_apiVersion/models/$model:generateContent';

  Future<CardScanResult> extractCard(
    List<int> imageBytes, {
    required String apiKey,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw StateError(
        'Gemini API key is missing. Open Settings → API keys to add one.',
      );
    }

    final body = _buildRequestBody(imageBytes);

    DioException? last404;
    for (final model in _candidateModels) {
      final url = _urlForModel(model);
      try {
        return await _postAndParse(url, apiKey.trim(), body, model);
      } on DioException catch (e) {
        if (e.response?.statusCode == 404) {
          // Model not found / not enabled for this key — try next supported model.
          last404 = e;
          developer.log(
            'Gemini model "$model" returned 404; trying next model',
            name: 'OcrService',
          );
          continue;
        }
        throw _wrapDioException(e, url, model);
      }
    }

    throw _wrapDioException(last404!, _urlForModel(_candidateModels.first), _candidateModels.first);
  }

  Map<String, dynamic> _buildRequestBody(List<int> imageBytes) {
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

    return {
      'contents': [
        {
          'parts': [
            {
              'text': 'Read this visiting card and extract all contact details. '
                  'Return only the structured JSON defined by the schema. '
                  'Use an empty string or empty list when a field is missing.',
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
  }

  Future<CardScanResult> _postAndParse(
    String url,
    String apiKey,
    Map<String, dynamic> body,
    String model,
  ) async {
    final response = await _dio.post(
      url,
      data: body,
      // `x-goog-api-key` header per Gemini REST docs; never put key in URL.
      options: Options(
        contentType: 'application/json',
        headers: {
          'x-goog-api-key': apiKey,
          'Content-Type': 'application/json',
        },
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
    final firstPart = parts.isNotEmpty ? parts.first : null;
    final text = firstPart is Map<String, dynamic>
        ? '${firstPart['text'] ?? ''}'
        : '';
    if (text.trim().isEmpty) {
      throw const FormatException('Gemini returned an empty response.');
    }
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Gemini response was not a JSON object.');
    }
    return CardScanResult.fromJson(decoded);
  }

  GeminiException _wrapDioException(DioException e, String url, String model) {
    final status = e.response?.statusCode;
    final responseBody = _stringifyBody(e.response?.data);
    // Log URL without query params; key is header-only, never logged.
    developer.log(
      'Gemini request failed model=$model status=$status url=$url '
      'type=${e.type.name} body=$responseBody message=${e.message}',
      name: 'OcrService',
    );
    return GeminiException(
      statusCode: status,
      url: url,
      model: model,
      responseBody: responseBody,
      message: e.message ?? e.type.name,
    );
  }

  String _stringifyBody(Object? data) {
    if (data == null) return '';
    try {
      return data is String ? data : jsonEncode(data);
    } on Object {
      return '$data';
    }
  }
}

class GeminiException implements Exception {
  const GeminiException({
    required this.statusCode,
    required this.url,
    required this.model,
    required this.responseBody,
    required this.message,
  });

  final int? statusCode;
  final String url;
  final String model;
  final String responseBody;
  final String message;

  @override
  String toString() {
    final body = responseBody.trim();
    return 'Gemini API error'
        '${statusCode != null ? ' (HTTP $statusCode)' : ''} '
        'on model "$model" at $url: $message'
        '${body.isNotEmpty ? ' — response: $body' : ''}';
  }
}

final ocrServiceProvider = Provider<OcrService>((ref) {
  return OcrService(Dio());
});
