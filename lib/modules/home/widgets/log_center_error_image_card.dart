part of 'log_center_panel.dart';

/// Error detail image preview with an action-aware download button.
class LogCenterErrorImageCard extends StatelessWidget {
  /// Creates one error image card.
  const LogCenterErrorImageCard({
    super.key,
    required this.controller,
    required this.detail,
    required this.image,
  });

  /// Log browser controller.
  final ScriptLogBrowserController controller;

  /// Error detail owning the image.
  final ScriptErrorLogDetail detail;

  /// Image metadata rendered by this card.
  final ScriptErrorImageInfo image;

  @override
  Widget build(BuildContext context) {
    final url = ApiClient().buildScriptErrorImageUrl(detail.id, image.name);
    return SizedBox(
      width: 140,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [_buildPreview(context, url), _buildDownloadButton()],
      ),
    );
  }

  /// Builds the async network image preview with click-to-zoom support.
  Widget _buildPreview(BuildContext context, String url) {
    return MouseRegion(
      cursor: SystemMouseCursors.zoomIn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openFullscreen(context, url),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.network(
              url,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                if (wasSynchronouslyLoaded) {
                  return child;
                }
                return AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  child: child,
                );
              },
              loadingBuilder: (context, child, progress) {
                if (progress == null) {
                  return child;
                }
                return const Center(child: CircularProgressIndicator());
              },
              errorBuilder: (context, error, stackTrace) {
                return const Center(child: Icon(Icons.broken_image_outlined));
              },
            ),
          ),
        ),
      ),
    );
  }

  /// Opens the error screenshot in a zoomable full-screen dialog matching
  /// [LastScreenshotPanel].
  void _openFullscreen(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogContext) {
        return Dialog(
          insetPadding: const EdgeInsets.all(24),
          backgroundColor: Colors.transparent,
          child: Stack(
            children: [
              InteractiveViewer(
                maxScale: 5,
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) {
                      return child;
                    }
                    return const Center(child: CircularProgressIndicator());
                  },
                  errorBuilder: (context, error, stackTrace) {
                    return const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white70,
                        size: 40,
                      ),
                    );
                  },
                ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: IconButton(
                  tooltip: MaterialLocalizations.of(
                    dialogContext,
                  ).closeButtonTooltip,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Builds the per-image download button with loading feedback.
  Widget _buildDownloadButton() {
    return Obx(() {
      final loading = controller.isErrorImageDownloading(image);
      return IconButton(
        tooltip: I18n.homeLogDownloadImage.tr,
        onPressed: loading ? null : () => controller.downloadErrorImage(image),
        icon: loading
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.download_rounded),
      );
    });
  }
}
