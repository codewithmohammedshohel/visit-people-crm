import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart' as mlkit;
import 'package:path_provider/path_provider.dart';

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

  /// Build a best-effort result from raw OCR text when no Gemini API key is
  /// available. On-device text recognition is free and needs no credentials.
  factory CardScanResult.fromText(String text) {
    final email = RegExp(r'[\w.+-]+@[\w-]+\.[\w.]+').firstMatch(text)?.group(0) ?? '';
    final phoneMatch = RegExp(r'(\+?\d[\d\s().-]{7,}\d)').firstMatch(text);
    final phones = <String>[];
    if (phoneMatch != null) {
      phones.add(phoneMatch.group(0)!.replaceAll(RegExp(r'[^0-9+]'), ''));
    }
    final website = RegExp(r'https?://[^\s]+|www\.[^\s]+').firstMatch(text)?.group(0) ?? '';
    final lines = text.split(RegExp(r'\r?\n'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final businessName = lines.isNotEmpty ? lines.first : '';
    return CardScanResult(
      contactPersonName: '',
      designation: '',
      businessName: businessName,
      phoneNumbers: phones,
      email: email,
      website: website,
      fullAddress: lines.length > 1 ? lines.sublist(1).join(', ') : '',
      businessCategory: _inferCategory(text),
    );
  }

  static String _inferCategory(String text) {
    final t = text.toLowerCase();
    if (t.contains('restaurant') || t.contains('restaurent') || t.contains('food')) return 'Restaurant';
    if (t.contains('grocery') || t.contains('supermarket') || t.contains('mart')) return 'Grocery';
    if (t.contains('pharmacy') || t.contains('medicine') || t.contains('drug')) return 'Pharmacy';
    if (t.contains('shop') || t.contains('store') || t.contains('retail')) return 'Retail';
    return 'Other';
  }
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

  /// Supported stable Gemini vision models, tried in order. `gemini-1.5-pro`
  /// is preferred; `gemini-1.5-flash` is a stable fallback. The `:generateContent`
  /// method is appended to the model resource name exactly once.
  static const List<String> _candidateModels = [
    'gemini-1.5-pro',
    'gemini-1.5-flash',
    'gemini-1.5-pro-latest',
    'gemini-1.5-flash-latest',
  ];

  String _urlForModel(String model) =>
      '$_host/$_apiVersion/models/$model:generateContent';

  Future<CardScanResult> extractCard(
    List<int> imageBytes, {
    required String apiKey,
  }) =>
      extractCardMulti([imageBytes], apiKey: apiKey);

  /// Scans both sides of a visiting card. [images] = [front, back] (either may
  /// be omitted). With a Gemini key, both images are sent in one multimodal
  /// request; without a key, free on-device OCR reads both and merges text.
  Future<CardScanResult> extractCardMulti(
    List<List<int>> images, {
    required String apiKey,
  }) async {
    final usable = images.where((bytes) => bytes.isNotEmpty).toList();
    if (usable.isEmpty) {
      return const CardScanResult(
        contactPersonName: '',
        designation: '',
        businessName: '',
        phoneNumbers: [],
        email: '',
        website: '',
        fullAddress: '',
        businessCategory: 'Other',
      );
    }

    if (apiKey.trim().isEmpty) {
      return _extractOnDeviceMulti(usable);
    }

    final body = _buildRequestBodyMulti(usable);

    // Discover models actually enabled for this key/project; fall back to a
    // hard-coded list of stable supported models if listing fails.
    final candidates = await _resolveCandidateModels(apiKey.trim());

    DioException? last404;
    for (final model in candidates) {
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

    throw _wrapDioException(
      last404!,
      _urlForModel(candidates.isNotEmpty ? candidates.first : _candidateModels.first),
      candidates.isNotEmpty ? candidates.first : _candidateModels.first,
    );
  }

  Future<CardScanResult> _extractOnDevice(List<int> imageBytes) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/card_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await file.writeAsBytes(imageBytes);
    try {
      final recognizer = mlkit.TextRecognizer(script: mlkit.TextRecognitionScript.latin);
      final recognized = await recognizer.processImage(mlkit.InputImage.fromFilePath(file.path));
      await recognizer.close();
      return CardScanResult.fromText(recognized.text);
    } on Exception {
      // Last-resort: let the user fill the form manually; never block scanning.
      return const CardScanResult(
        contactPersonName: '',
        designation: '',
        businessName: '',
        phoneNumbers: [],
        email: '',
        website: '',
        fullAddress: '',
        businessCategory: 'Other',
      );
    } finally {
      try { await file.delete(); } on Exception { /* ignore */ }
    }
  }

  Future<CardScanResult> _extractOnDeviceMulti(List<List<int>> images) async {
    final texts = <String>[];
    for (final bytes in images) {
      final text = await _recognizeText(bytes);
      if (text.trim().isNotEmpty) texts.add(text);
    }
    if (texts.isEmpty) {
      return const CardScanResult(
        contactPersonName: '',
        designation: '',
        businessName: '',
        phoneNumbers: [],
        email: '',
        website: '',
        fullAddress: '',
        businessCategory: 'Other',
      );
    }
    return CardScanResult.fromText(texts.join('\n'));
  }

  Future<String> _recognizeText(List<int> imageBytes) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/card_${DateTime.now().microsecondsSinceEpoch}.jpg');
    await file.writeAsBytes(imageBytes);
    try {
      final recognizer = mlkit.TextRecognizer(script: mlkit.TextRecognitionScript.latin);
      final recognized = await recognizer.processImage(mlkit.InputImage.fromFilePath(file.path));
      await recognizer.close();
      return recognized.text;
    } on Exception {
      return '';
    } finally {
      try { await file.delete(); } on Exception { /* ignore */ }
    }
  }

  Future<List<String>> _resolveCandidateModels(String apiKey) async {
    final supported = await _listSupportedModels(apiKey);
    if (supported.isEmpty) return _candidateModels;

    final ordered = <String>[];
    // Prefer known stable models that are also reported as supported.
    for (final candidate in _candidateModels) {
      if (supported.contains(candidate) && !ordered.contains(candidate)) {
        ordered.add(candidate);
      }
    }
    // Then add any other supported Gemini vision-capable models.
    for (final name in supported) {
      if (name.startsWith('gemini-') &&
          (name.contains('pro') || name.contains('flash')) &&
          !ordered.contains(name)) {
        ordered.add(name);
      }
    }
    return ordered.isEmpty ? _candidateModels : ordered;
  }

  Future<List<String>> _listSupportedModels(String apiKey) async {
    try {
      final response = await _dio.get(
        '$_host/$_apiVersion/models',
        options: Options(
          headers: {'x-goog-api-key': apiKey, 'Content-Type': 'application/json'},
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      final models = response.data['models'] as List<dynamic>? ?? [];
      return models
          .whereType<Map<String, dynamic>>()
          .where((m) {
            final methods =
                (m['supportedGenerationMethods'] as List<dynamic>? ?? [])
                    .map((e) => '$e')
                    .toList();
            return methods.contains('generateContent');
          })
          .map((m) {
            final name = '${m['name'] ?? ''}';
            return name.startsWith('models/') ? name.substring(7) : name;
          })
          .where((name) => name.isNotEmpty)
          .toList();
    } on Exception {
      return [];
    }
  }

  Map<String, dynamic> _buildRequestBody(List<int> imageBytes) =>
      _buildRequestBodyMulti([imageBytes]);

  Map<String, dynamic> _buildRequestBodyMulti(List<List<int>> images) {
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
              'text': 'Read BOTH SIDES of this visiting card (front and back). '
                  'Merge details from every image into one contact record. '
                  'Return only the structured JSON defined by the schema. '
                  'Use an empty string or empty list when a field is missing.',
            },
            ...images.map(
              (imageBytes) => {
                'inline_data': {
                  'mime_type': 'image/jpeg',
                  'data': base64Encode(imageBytes),
                },
              },
            ),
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
