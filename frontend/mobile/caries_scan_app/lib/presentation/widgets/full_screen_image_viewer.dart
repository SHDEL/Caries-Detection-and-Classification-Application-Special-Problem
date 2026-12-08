import 'package:caries_scan_app/presentation/widgets/checkerboard_box.dart';
import 'package:flutter/material.dart';

/// เปิดหน้าดูรูปภาพแบบเต็มหน้าจอ รองรับการเลื่อนซ้าย-ขวา และซูม (Pinch-to-Zoom)
void openFullScreenImageViewer(
  BuildContext context, {
  required List<String> imageUrls,
  List<String>? captions,
  int initialIndex = 0,
}) {
  if (imageUrls.isEmpty) return;
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => FullScreenImageViewer(
        imageUrls: imageUrls,
        captions: captions,
        initialIndex: initialIndex,
      ),
    ),
  );
}

class FullScreenImageViewer extends StatefulWidget {
  final List<String> imageUrls;
  final List<String>? captions;
  final int initialIndex;

  const FullScreenImageViewer({
    required this.imageUrls,
    this.captions,
    this.initialIndex = 0,
    super.key,
  });

  @override
  State<FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<FullScreenImageViewer> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.imageUrls.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.imageUrls.length;
    final caption = (widget.captions != null &&
            _currentIndex < widget.captions!.length)
        ? widget.captions![_currentIndex]
        : null;

    final headerText = caption != null && caption.isNotEmpty
        ? '${_currentIndex + 1} / $total  •  $caption'
        : '${_currentIndex + 1} / $total';

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Zoomable & Swipeable Image Pages
          PageView.builder(
            controller: _pageController,
            itemCount: total,
            onPageChanged: (index) {
              setState(() {
                _currentIndex = index;
              });
            },
            itemBuilder: (context, index) {
              return InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.5,
                child: Center(
                  child: Image.network(
                    widget.imageUrls[index],
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      );
                    },
                    errorBuilder: (_, _, _) => const SizedBox(
                      width: 240,
                      height: 240,
                      child: CheckerboardBox(borderRadius: 20),
                    ),
                  ),
                ),
              );
            },
          ),

          // Top Bar (Close button + Page/Caption indicator)
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        headerText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 42),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
