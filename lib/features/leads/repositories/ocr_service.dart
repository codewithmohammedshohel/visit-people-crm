import 'dart:convert';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ocr_service.g.dart';

// Replace with your actual API Key or handle via env variables
const String _apiKey = 'YOUR_GEMINI_API_KEY';

@riverpod
class OcrService extends _$OcrService {
  late final GenerativeModel _model;

  @override
  void build() {
    final categorySchema = Schema.enumString(
      enumValues: ['Restaurant', 'Grocery', 'Pharmacy', 'Retail', 'Other'],
    );
    final cardSchema = Schema.object(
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
        'business_category': categorySchema,
      },
    );

    _model = GenerativeModel(
      model: 'gemini-2.5-flash',
      apiKey: _apiKey,
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        responseSchema: cardSchema,
      ),
    );
  }

  Future<Map<String, dynamic>> processVisitingCard(List<int> imageBytes) async {
    try {
      const prompt = TextPart(
        'Extract the contact details from this visiting card image. '
        'Return only the structured JSON described by the schema. '
        'If a field is not present, return an empty string or empty list.',
      );
      final image = DataPart('image/jpeg', imageBytes);

      final response = await _model.generateContent([
        Content.multi([prompt, image]),
      ]);

      final text = response.text;
      if (text == null || text.trim().isEmpty) {
        throw const FormatException('Empty response from OCR service.');
      }
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('OCR response was not a JSON object.');
      }
      return decoded;
    } on FormatException {
      rethrow;
    } catch (e) {
      throw Exception('Failed to extract data from image: $e');
    }
  }
}
