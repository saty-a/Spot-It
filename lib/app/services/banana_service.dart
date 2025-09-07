import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';

import '../data/models/difference.dart';
import '../data/models/spot_data.dart';

class BaananaService {
  final model = FirebaseAI.googleAI().generativeModel(
    model: 'gemini-2.5-flash-image-preview',
    // Configure the model to respond with text and images (required)
    generationConfig:  GenerationConfig(
      responseModalities: [ResponseModalities.text, ResponseModalities.image],
    ),
  );

  Future<Uint8List> generateImage({required String prompt}) async {
    final inputPrompt = [Content.text(prompt)];
    try {
      final response = await model.generateContent(inputPrompt);
      if (response.inlineDataParts.isNotEmpty) {
        final imageBytes = response.inlineDataParts.first.bytes;
        return imageBytes;
      } else {
        // Handle the case where no images were generated
        throw Exception('no images were generated');
      }
    } on FirebaseAIException catch (e) {
      throw Exception(e.message);
    }
  }

  /// More reliable flow: 1) ask for JSON only, 2) generate BASE image, 3) generate MODIFIED image.
  /// This avoids depending on multi-image responses in a single call.
  Future<SpotData> generatePuzzleTwoStep({
    required String theme,
    required String difficulty,
    required int desiredDiffs,
  }) async {
    // Compose a concise textual description seed to ensure both images are coherent
    final sceneHint = 'a coherent, single-scene wide composition suitable for spot-the-difference';

    // 1) Generate BASE image only
    final basePrompt =
        'Create the BASE image for a spot-the-difference puzzle with theme "$theme" and difficulty "$difficulty".\n'
        'The image should depict $sceneHint.\n'
        'Return an IMAGE part only.';
    final baseResp = await model.generateContent([Content.text(basePrompt)]);
    if (baseResp.inlineDataParts.isEmpty) {
      throw Exception('Base image was not generated.');
    }
    final baseImage = baseResp.inlineDataParts.first.bytes;
    final baseMime = _guessMimeType(baseImage);

    // 2) Ask for differences JSON based on the actual BASE image
    Map<String, dynamic>? meta;
    for (var attempt = 1; attempt <= 2; attempt++) {
      final jsonPrompt =
          'You are creating a spot-the-difference puzzle from the provided BASE image.\n'
          '- Theme hint: $theme. Difficulty: $difficulty.\n'
          '- Propose exactly $desiredDiffs differences that could be applied to THIS image.\n'
          '- Output ONLY a JSON object with key "differences": [ {"x": <0..1>, "y": <0..1>, "radius": <0..1>} , ... ].\n'
          '- No extra words, no images, just JSON.';
      final jsonResp = await model.generateContent([
        Content.text(jsonPrompt),
        Content.inlineData(baseMime, baseImage),
      ]);
      final rawText = jsonResp.text ?? '';
      debugPrint('[BaananaService] JSON-from-base step (attempt $attempt) text length: ${rawText.length}');
      meta = _extractDifferencesJson(rawText);
      if (meta != null) break;
    }
    if (meta == null) {
      debugPrint('[BaananaService] Falling back to single-call generatePuzzle due to JSON parse failure');
      return generatePuzzle(theme: theme, difficulty: difficulty, desiredDiffs: desiredDiffs);
    }

    final diffsRaw = meta['differences'];
    if (diffsRaw is! List) {
      throw Exception('Invalid differences payload in JSON.');
    }
    final parsedDiffs = diffsRaw.map<Difference>((e) {
      final x = ((e['x'] as num).toDouble()).clamp(0.0, 1.0);
      final y = ((e['y'] as num).toDouble()).clamp(0.0, 1.0);
      final rRaw = ((e['radius'] as num).toDouble()).clamp(0.0, 1.0);
      final r = rRaw < 0.03 ? 0.03 : rRaw; // enforce a minimum radius
      return Difference(x: x, y: y, radius: r);
    }).toList(growable: false);

    // 3) Generate MODIFIED image only, applying the differences to the BASE image
    final diffsJson = jsonEncode({'differences': diffsRaw});
    final modPrompt =
        'Create the MODIFIED image corresponding to the provided BASE image for a spot-the-difference puzzle.\n'
        'Theme: $theme, Difficulty: $difficulty.\n'
        'Apply exactly these normalized differences (x,y,radius in 0..1) to the scene while preserving overall composition: $diffsJson\n'
        'Keep composition, layout, camera angle, and lighting the same.\n'
        'Return an IMAGE part only.';
    final modResp = await model.generateContent([
      Content.text(modPrompt),
      Content.inlineData(baseMime, baseImage),
    ]);
    if (modResp.inlineDataParts.isEmpty) {
      throw Exception('Modified image was not generated.');
    }
    final modImage = modResp.inlineDataParts.first.bytes;

    return SpotData(leftImage: baseImage, rightImage: modImage, differences: parsedDiffs);
  }

  /// Generates a full spot-the-difference puzzle in one go.
  /// Expects the model to return exactly two IMAGE parts (base, modified)
  /// and one TEXT part containing a JSON object { "differences": [ {x,y,radius}, ... ] }.
  Future<SpotData> generatePuzzle({
    required String theme,
    required String difficulty,
    required int desiredDiffs,
  }) async {
    final prompt =
        'Create a spot-the-difference puzzle with the following constraints:\n'
        '- Theme: $theme.\n'
        '- Difficulty: $difficulty.\n'
        '- Produce exactly two IMAGE parts (base first, then modified).\n'
        '- Also output a single TEXT part that contains only a JSON object with key "differences" which is an array of objects, each having normalized fields x, y, radius (0..1). No extra prose.\n'
        '- The JSON must be valid and parseable. If using code fences, the content inside must be pure JSON.\n'
        '- Aim for exactly $desiredDiffs differences.';

    try {
      final response = await model.generateContent([Content.text(prompt)]);

      // Collect images
      final images = response.inlineDataParts.map((p) => p.bytes).toList(growable: false);

      // Collect text
      final text = response.text ?? '';

      if (images.length < 2) {
        throw Exception('Model did not return two images.');
      }

      final meta = _extractDifferencesJson(text) ??
          // Sometimes models may attach JSON as a file-like text part; try concatenating any text parts if supported by SDK in future
          _extractDifferencesJson(text);

      if (meta == null) {
        throw Exception('Missing or invalid differences JSON from model.');
      }

      final diffsRaw = meta['differences'];
      if (diffsRaw is! List) {
        throw Exception('Invalid differences payload in JSON.');
      }

      final parsedDiffs = diffsRaw.map<Difference>((e) {
        final x = (e['x'] as num).toDouble();
        final y = (e['y'] as num).toDouble();
        final r = (e['radius'] as num).toDouble();
        return Difference(x: x, y: y, radius: r);
      }).toList(growable: false);

      return SpotData(leftImage: images[0], rightImage: images[1], differences: parsedDiffs);
    } on FirebaseAIException catch (e) {
      throw Exception(e.message);
    }
  }

  Map<String, dynamic>? _extractDifferencesJson(String text) {
    // Try whole text as JSON first
    try {
      final dynamic parsed = jsonDecode(_stripCodeFences(text).trim());
      if (parsed is Map<String, dynamic> && parsed['differences'] is List) {
        return parsed;
      }
    } catch (_) {}

    // Fallback: find an object containing "differences"
    final regex = RegExp(r'\{[^}]*"differences"[^}]*\}[\s\S]*?');
    final match = regex.firstMatch(text);
    if (match != null) {
      final candidate = match.group(0);
      if (candidate != null) {
        try {
          final dynamic parsed = jsonDecode(_stripCodeFences(candidate));
          if (parsed is Map<String, dynamic> && parsed['differences'] is List) {
            return parsed;
          }
        } catch (_) {}
      }
    }
    return null;
  }

  String _stripCodeFences(String s) {
    final fence = RegExp(r'^```[a-zA-Z]*\n([\s\S]*?)\n```\s*$', multiLine: false);
    final m = fence.firstMatch(s.trim());
    if (m != null) {
      return m.group(1) ?? s;
    }
    return s;
  }

  // Best-effort guess of common image MIME types from magic bytes
  String _guessMimeType(Uint8List bytes) {
    if (bytes.length >= 8) {
      // PNG signature
      if (bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) {
        return 'image/png';
      }
      // JPEG signature
      if (bytes[0] == 0xFF && bytes[1] == 0xD8) {
        return 'image/jpeg';
      }
      // GIF
      if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) {
        return 'image/gif';
      }
      // WebP: "RIFF"...."WEBP"
      if (bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46) {
        return 'image/webp';
      }
    }
    return 'image/png';
  }
}
