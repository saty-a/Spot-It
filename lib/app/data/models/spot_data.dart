import 'dart:typed_data';

import 'difference.dart';

class SpotData {
  final Uint8List leftImage;
  final Uint8List rightImage;
  final List<Difference> differences;

  SpotData({
    required this.leftImage,
    required this.rightImage,
    required this.differences,
  });
}
