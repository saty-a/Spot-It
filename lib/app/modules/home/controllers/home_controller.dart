import 'package:get/get.dart';
import 'package:flutter/widgets.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../../../data/models/difference.dart';
import '../../../data/models/spot_data.dart';
import '../../../services/banana_service.dart';
import '../../../services/spot_service.dart';

class HomeController extends GetxController {
  // Images
  final Rx<Uint8List?> leftImage = Rx<Uint8List?>(null);
  final Rx<Uint8List?> rightImage = Rx<Uint8List?>(null);

  // Differences (normalized positions and radius)
  final RxList<Difference> differences = <Difference>[].obs;

  // Indices of found differences
  final RxSet<int> found = <int>{}.obs;

  final RxBool loading = false.obs;

  // UI State
  final List<String> themes = const ['playground', 'kitchen', 'garden', 'park'];
  final RxString selectedTheme = 'playground'.obs;

  final Map<String, int> difficulties = const {'easy': 3, 'medium': 5, 'hard': 7};
  final RxString selectedDifficulty = 'medium'.obs;

  final RxBool useApi = true.obs; // Toggle to use backend API (Gemini) vs local generator
  final RxBool showHints = false.obs; // Toggle to show all differences for debugging

  Future<void> generatePuzzle({int width = 1024, int height = 512, int diffs = 5}) async {
    loading.value = true;
    try {
      final desiredDiffs = difficulties[selectedDifficulty.value] ?? diffs;
      SpotData data;
      debugPrint("useApi.value: ${useApi.value}");
      if (useApi.value) {
        // Use streaming Gemini flow
        data = await _generateWithGeminiStream(desiredDiffs: desiredDiffs, width: width, height: height);
      } else {
        data = await SpotService.generateSpotDifference(width: width, height: height, differences: desiredDiffs);
      }
      leftImage.value = data.leftImage;
      rightImage.value = data.rightImage;
      differences.assignAll(data.differences);
      debugPrint('Generated ${differences.length} differences:');
      for (var i = 0; i < differences.length; i++) {
        final d = differences[i];
        debugPrint('  #$i -> x=${d.x.toStringAsFixed(3)}, y=${d.y.toStringAsFixed(3)}, r=${d.radius.toStringAsFixed(3)}');
      }
      found.clear();
    } catch (e) {
      debugPrint("Error generating puzzle: $e");
      // Fallback to local generator if API path fails
      try {
        final desiredDiffs = difficulties[selectedDifficulty.value] ?? diffs;
        final data = await SpotService.generateSpotDifference(width: width, height: height, differences: desiredDiffs);
        leftImage.value = data.leftImage;
        rightImage.value = data.rightImage;
        differences.assignAll(data.differences);
        found.clear();
      } catch (e2) {
        Get.defaultDialog(
          title: 'Something went wrong',
          middleText: e2.toString(),
          textConfirm: 'OK',
          onConfirm: () => Get.back(),
        );
      }
    } finally {
      loading.value = false;
    }
  }

  // Use Gemini streaming API to request two images and a JSON of differences.
  Future<SpotData> _generateWithGeminiStream({
    required int desiredDiffs,
    required int width,
    required int height,
  }) async {
    // Clear current state while generating
    leftImage.value = null;
    rightImage.value = null;
    differences.clear();
    found.clear();

    // Delegate to Firebase AI-backed service (two-step for reliability)
    final spotData = await BaananaService().generatePuzzleTwoStep(
      theme: selectedTheme.value,
      difficulty: selectedDifficulty.value,
      desiredDiffs: desiredDiffs,
    );

    return spotData;
  }

  // Try to pull a JSON object with a `differences` array out of arbitrary text.
  Map<String, dynamic>? _extractDifferencesJson(String text) {
    try {
      final cleaned = _stripCodeFences(text).trim();
      // Quick path: whole chunk is JSON
      final dynamic parsed = jsonDecode(cleaned);
      if (parsed is Map<String, dynamic> && parsed['differences'] is List) {
        return parsed;
      }
    } catch (_) {
      // fallthrough to regex scanning
    }

    // Find the first JSON object that contains "differences"
    final regex = RegExp(r'\{[^\}]*"differences"[^\}]*\}[\s\S]*?');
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
    // Remove ```json ... ``` or ``` ... ``` wrappers if present
    final fence = RegExp(r'^```[a-zA-Z]*\n([\s\S]*?)\n```\s*$', multiLine: false);
    final m = fence.firstMatch(s.trim());
    if (m != null) {
      return m.group(1) ?? s;
    }
    return s;
  }

  void onTapImage({required bool isLeft, required Offset localPos, required Size size}) {
    // Convert tap to pixel space and compare against each difference center in pixel space.
    debugPrint('onTapImage(isLeft=$isLeft, localPos=$localPos, size=$size)');
    double bestDist2 = double.infinity;
    int bestIdx = -1;
    for (int i = 0; i < differences.length; i++) {
      if (found.contains(i)) continue;
      final d = differences[i];
      final cx = d.x * size.width;
      final cy = d.y * size.height;
      // Enlarge the hit radius for better UX and model noise tolerance
      final rPx = d.radius * 1.75 * min(size.width, size.height);
      final dx = localPos.dx - cx;
      final dy = localPos.dy - cy;
      debugPrint('Tap at ${localPos.dx.toStringAsFixed(1)},${localPos.dy.toStringAsFixed(1)} vs diff#$i center ${cx.toStringAsFixed(1)},${cy.toStringAsFixed(1)} r=${rPx.toStringAsFixed(1)} -> dist2=${(dx*dx+dy*dy).toStringAsFixed(1)}');
      if (dx * dx + dy * dy <= rPx * rPx) {
        found.add(i);
        debugPrint('HIT -> found index $i');
      }
      final d2 = dx*dx + dy*dy;
      if (d2 < bestDist2) { bestDist2 = d2; bestIdx = i; }
    }
    if (!differences.every((d) => found.contains(differences.indexOf(d)))) {
      debugPrint('Nearest miss: idx=$bestIdx dist=${sqrt(bestDist2).toStringAsFixed(1)}');
    }

    if (found.length == differences.length && differences.isNotEmpty) {
      _showCompletion();
    }
  }

  @override
  void onReady() {
    super.onReady();
    generatePuzzle(diffs: 5);
  }

  void _showCompletion() {
    Get.defaultDialog(
      title: 'Great job! ✅',
      middleText: 'You found all ${differences.length} differences.',
      textConfirm: 'New Game',
      confirmTextColor: const Color(0xFFFFFFFF),
      onConfirm: () {
        Get.back();
        generatePuzzle();
      },
    );
  }

  // Generate and display a single image from a prompt (no differences, no second image)
  Future<void> generateSingleImage({String? prompt}) async {
    loading.value = true;
    try {
      leftImage.value = null;
      rightImage.value = null;
      differences.clear();
      found.clear();

      final effectivePrompt = prompt ??
          'Create a high-quality image for a scene matching the theme: ${selectedTheme.value}, '
          'with difficulty hint: ${selectedDifficulty.value}. '
          'Return an IMAGE part.';

      // Use BaananaService to generate one image from the prompt
      final bytes = await BaananaService().generateImage(prompt: effectivePrompt);
      leftImage.value = bytes;
      rightImage.value = null;
      differences.clear();
      found.clear();
    } catch (e) {
      Get.defaultDialog(
        title: 'Something went wrong',
        middleText: e.toString(),
        textConfirm: 'OK',
        onConfirm: () => Get.back(),
      );
      rethrow;
    } finally {
      loading.value = false;
    }
  }
}
