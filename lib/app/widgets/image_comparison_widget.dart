import 'package:flutter/material.dart';
import 'dart:typed_data';
import 'dart:ui' as ui;
import '../data/models/difference.dart';

class ImageComparisonWidget extends StatefulWidget {
  final Uint8List? leftImage;
  final Uint8List? rightImage;
  final List<Difference> differences;
  final Set<int> foundIndices;
  final void Function({required bool isLeft, required Offset localPos, required Size size}) onTap;
  final bool showHints;

  const ImageComparisonWidget({
    super.key,
    required this.leftImage,
    required this.rightImage,
    required this.differences,
    required this.foundIndices,
    required this.onTap,
    this.showHints = false,
  });

  @override
  State<ImageComparisonWidget> createState() => _ImageComparisonWidgetState();
}

class _ImageComparisonWidgetState extends State<ImageComparisonWidget> {
  Size? _leftIntrinsic;
  Size? _rightIntrinsic;

  @override
  void initState() {
    super.initState();
    _decodeAll();
  }

  @override
  void didUpdateWidget(covariant ImageComparisonWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.leftImage != widget.leftImage || oldWidget.rightImage != widget.rightImage) {
      _decodeAll();
    }
  }

  Future<void> _decodeAll() async {
    if (widget.leftImage != null) {
      _leftIntrinsic = await _decodeSize(widget.leftImage!);
      if (mounted) setState(() {});
    }
    if (widget.rightImage != null) {
      _rightIntrinsic = await _decodeSize(widget.rightImage!);
      if (mounted) setState(() {});
    }
  }

  Future<Size?> _decodeSize(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final img = frame.image;
      return Size(img.width.toDouble(), img.height.toDouble());
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.leftImage == null || widget.rightImage == null) {
      return const Center(child: Text('No images available'));
    }

    return Column(
      children: [
        Expanded(child: _buildImageWithOverlay(widget.leftImage!, true, _leftIntrinsic)),
        const Divider(height: 2, thickness: 2),
        Expanded(child: _buildImageWithOverlay(widget.rightImage!, false, _rightIntrinsic)),
      ],
    );
  }

  Widget _buildImageWithOverlay(Uint8List imageBytes, bool isFirstImage, Size? intrinsicSize) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final containerSize = Size(constraints.maxWidth, constraints.maxHeight);
        final imgSize = intrinsicSize ?? containerSize; // fallback to container if unknown
        final renderRect = _containRect(containerSize, imgSize);
        final shortestSide = renderRect.size.shortestSide;

        return GestureDetector(
          onTapDown: (details) {
            final p = details.localPosition;
            // Only consider taps inside the rendered image rect
            if (p.dx >= renderRect.left &&
                p.dx <= renderRect.right &&
                p.dy >= renderRect.top &&
                p.dy <= renderRect.bottom) {
              final localInImage = Offset(p.dx - renderRect.left, p.dy - renderRect.top);
              widget.onTap(isLeft: isFirstImage, localPos: localInImage, size: renderRect.size);
            }
          },
          child: Stack(
            children: [
              // Background
              Container(color: Colors.black12),
              // Image fitted as contain
              Positioned.fromRect(
                rect: renderRect,
                child: Image.memory(imageBytes, fit: BoxFit.fill),
              ),
              // Overlay differences (relative to rendered image rect)
              ...widget.differences.asMap().entries.map((entry) {
                final idx = entry.key;
                final difference = entry.value;
                final cx = renderRect.left + difference.x * renderRect.width;
                final cy = renderRect.top + difference.y * renderRect.height;
                final r = difference.radius * shortestSide;
                final isFound = widget.foundIndices.contains(idx);
                if (!widget.showHints && !isFound) return const SizedBox.shrink();
                final color = isFound ? Colors.green : Colors.orange;
                final fill = isFound ? 0.25 : 0.12;
                return Positioned(
                  left: cx - r,
                  top: cy - r,
                  child: Container(
                    width: r * 2,
                    height: r * 2,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: color, width: isFound ? 3 : 2),
                      color: color.withOpacity(fill),
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  // Compute the rectangle where the image will be rendered with BoxFit.contain
  Rect _containRect(Size container, Size image) {
    if (container.isEmpty) return Rect.zero;
    final containerAspect = container.width / container.height;
    final imageAspect = image.width / image.height;
    double renderW, renderH;
    if (containerAspect > imageAspect) {
      // Fit to height
      renderH = container.height;
      renderW = renderH * imageAspect;
    } else {
      // Fit to width
      renderW = container.width;
      renderH = renderW / imageAspect;
    }
    final left = (container.width - renderW) / 2;
    final top = (container.height - renderH) / 2;
    return Rect.fromLTWH(left, top, renderW, renderH);
  }
}
