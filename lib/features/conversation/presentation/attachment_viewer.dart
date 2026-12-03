import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/error_messages.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../data/messages_repository.dart';

/// Opens a chat photo full screen, with pinch-to-zoom and a download button.
Future<void> showAttachmentViewer(
  BuildContext context, {
  required String path,
  required String imageUrl,
}) {
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, _, _) =>
          AttachmentViewer(path: path, imageUrl: imageUrl),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

class AttachmentViewer extends ConsumerStatefulWidget {
  const AttachmentViewer({
    super.key,
    required this.path,
    required this.imageUrl,
  });

  /// Storage path of the photo; also the hero tag shared with the bubble.
  final String path;
  final String imageUrl;

  @override
  ConsumerState<AttachmentViewer> createState() => _AttachmentViewerState();
}

class _AttachmentViewerState extends ConsumerState<AttachmentViewer> {
  bool _downloading = false;

  Future<void> _download() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final url = await ref
          .read(messagesRepositoryProvider)
          .attachmentDownloadUrl(widget.path);
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) throw StateError('Could not open the download link');
      if (mounted) showAppSnackBar(context, 'Download started.');
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          friendlyError(error, fallback: "Couldn't download that photo."),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Symbols.close, color: colors.textPrimary),
                  ),
                  const Spacer(),
                  SizedBox.square(
                    dimension: AppSizes.control,
                    child: _downloading
                        ? const Center(
                            child: SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                              ),
                            ),
                          )
                        : IconButton(
                            tooltip: 'Download',
                            onPressed: _download,
                            icon: Icon(
                              Symbols.download,
                              color: colors.textPrimary,
                            ),
                          ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Center(
                  child: Hero(
                    tag: widget.path,
                    child: Image.network(
                      widget.imageUrl,
                      fit: BoxFit.contain,
                      semanticLabel: 'Photo',
                      errorBuilder: (_, _, _) => Icon(
                        Symbols.broken_image,
                        color: colors.textSecondary,
                        size: 40,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
