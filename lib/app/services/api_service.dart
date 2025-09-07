import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// A service to stream text-to-image generations from Gemini Flash Image.
class NanoBananaImageService {
  // Replace with your key via --dart-define or hardcode (not recommended)
  static const String _envKey = 'AIzaSyC2VEojsGLL-1WpE-o1yglXyxc6LXustTA';
  static const String _model = 'gemini-2.5-flash-image-preview';

  /// Streams images generated from [prompt]. Fires [onImage] for each image
  /// chunk received. Completes when the generation SSE stream ends.
  static Future<void> generateImages({
    required String prompt,
    String? apiKey,
    void Function(Uint8List bytes, String mimeType)? onImage,
    void Function(Object error)? onError,
    void Function()? onDone,
  }) async {
    final key = (apiKey ?? _envKey).trim();
    if (key.isEmpty) {
      throw Exception('GEMINI_API_KEY is not set.');
    }

    // Build SSE URI
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$_model:streamGenerateContent?key=$key',
    );

    // Request body: only IMAGE modality requested
    final body = jsonEncode({
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt},
          ],
        }
      ],
      'generationConfig': {
        'responseModalities': ['IMAGE'],
      },
    });

    // Initialize HTTP request for SSE
    final request = http.Request('POST', uri)
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Accept': 'text/event-stream',
      })
      ..body = body;

    try {
      final streamed = await http.Client().send(request);

      // Parse line-delimited SSE
      await streamed.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .forEach((line) {
        line = line.trim();
        if (line.isEmpty || !line.startsWith('data:')) return;
        final payload = line.substring(5).trim();
        if (payload == '[DONE]') return;

        final Map<String, dynamic> jsonResp = jsonDecode(payload);
        final candidates = (jsonResp['candidates'] as List?) ?? [];
        if (candidates.isEmpty) return;

        final parts = (candidates.first['content']['parts'] as List?) ?? [];
        for (final part in parts) {
          if (part is Map<String, dynamic>) {
            final inline = part['inlineData'] as Map<String, dynamic>?;
            if (inline != null) {
              final dataB64 = inline['data'] as String?;
              final mimeType = inline['mimeType'] as String? ?? 'image/png';
              if (dataB64 != null && onImage != null) {
                try {
                  final bytes = base64Decode(dataB64);
                  onImage(bytes, mimeType);
                } catch (e) {
                  // ignore decode errors
                }
              }
            }
          }
        }
      });
      onDone?.call();
    } catch (e) {
      onError?.call(e);
    }
  }
}
