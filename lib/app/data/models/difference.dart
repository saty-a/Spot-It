import 'dart:convert';

class Difference {
  final double x; // normalized [0..1]
  final double y; // normalized [0..1]
  final double radius; // normalized [0..1] relative to min(imageWidth, imageHeight)
  bool isFound;

  Difference({
    required this.x,
    required this.y,
    required this.radius,
    this.isFound = false,
  });

  factory Difference.fromJson(Map<String, dynamic> json) {
    return Difference(
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      radius: (json['radius'] as num).toDouble(),
      isFound: json['isFound'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'x': x,
        'y': y,
        'radius': radius,
        'isFound': isFound,
      };

  @override
  String toString() => jsonEncode(toJson());
}
