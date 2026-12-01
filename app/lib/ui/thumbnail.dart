import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import '../core/models.dart';

/// Width at which thumbnails are decoded.
const _cacheWidth = 360;

/// Forgets the image cached in memory for thumbnail [path]: the file has
/// been rewritten at the same location ("Find the file…").
void evictThumbnail(String path) {
  final file = FileImage(File(path));
  file.evict();
  ResizeImage(file, width: _cacheWidth).evict();
}

/// Thumbnail of a media item, read from the app's private folder: its chosen
/// image, otherwise its thumbnail, otherwise its collection's image.
class ReelThumbnail extends ConsumerWidget {
  const ReelThumbnail({super.key, required this.item, this.alignment = Alignment.center});

  final Item item;

  /// Part of the image kept when it is cropped.
  final Alignment alignment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Icon(
        item.isFailed
            ? Icons.error_outline
            : item.audioOnly
                ? Icons.music_note_outlined
                : Icons.movie_outlined,
        color: scheme.onSurfaceVariant,
      ),
    );
    // The collection's image, read from the displayed side: it is the media item's.
    final fallback = item.picture != null
        ? null
        : ref.watch(libraryProvider.select((s) => s.shown.collection(item.collectionId)?.imagePath));
    final path = item.picture ?? fallback;
    if (path == null) return placeholder;
    return PictureImage(
      path: path,
      // A thumbnail rewritten at the same location (see [evictThumbnail])
      // is only reread through a new image: the key follows the item's
      // changes. Elsewhere, the image comes straight back from memory.
      key: ValueKey((path, item.updatedAt)),
      alignment: alignment,
      placeholder: placeholder,
    );
  }
}

/// An image from the app's private folder, cropped to fill its space.
class PictureImage extends StatelessWidget {
  const PictureImage({
    super.key,
    required this.path,
    required this.placeholder,
    this.alignment = Alignment.center,
  });

  final String path;
  final Widget placeholder;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Image.file(
        File(path),
        fit: BoxFit.cover,
        alignment: alignment,
        cacheWidth: _cacheWidth,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => placeholder,
      );
}
