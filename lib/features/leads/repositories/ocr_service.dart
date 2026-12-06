import 'dart:convert';
import 'dart:typed_data';

import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ocr_service.g.dart';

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
    final allowed = ['Restaurant', 'Grocery', 'Pharmacy', 'Retail', 'Other'];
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

@riverpod
class OcrService extends _$OcrService {
  @override
  void build() {}

  Future<CardScanResult> extractCard(List<int> imageBytes) async {
    if (kGeminiApiKey.isEmpty) {
      throw StateError(
        'Gemini API key is missing. Rebuild with --dart-define=GEMINI_API_KEY=...',
      );
    }
    final schema = Schema.object(
      requiredProperties: [
        'contact_person_name',
        'designation',
        'business_name',
        'phone_numbers',
        'email',
        'website',
        'full_address',
        'business_category',
      ],
      properties: {
        'contact_person_name': Schema.string(),
        'designation': Schema.string(),
        'business_name': Schema.string(),
        'phone_numbers': Schema.array(items: Schema.string()),
        'email': Schema.string(),
        'website': Schema.string(),
        'full_address': Schema.string(),
        'business_category': Schema.enumString(
          enumValues: ['Restaurant', 'Grocery', 'Pharmacy', 'Retail', 'Other'],
        ),
      },
    );

    final model = GenerativeModel(
      model: 'gemini-2.5-flash',
      apiKey: kGeminiApiKey,
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        responseSchema: schema,
      ),
    );

    final prompt = TextPart(
      'Read this visiting card. Extract every field accurately. '
      'Use empty string or empty list when information is missing.',
    );
    final bytes = imageBytes is Uint8List ? imageBytes : Uint8List.fromList(imageBytes);
    final response = await model.generateContent([
      Content.multi([prompt, DataPart('image/jpeg', bytes)]),
    ]);
    final text = response.text;
    if (text == null || text.trim().isEmpty) {
      throw const FormatException('OCR returned an empty response.');
    }
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('OCR did not return a JSON object.');
    }
    return CardScanResult.fromJson(decoded);
  }
}
