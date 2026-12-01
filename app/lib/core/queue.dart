import 'models.dart';

class PlayQueue {
  const PlayQueue(this.items, this.startIndex);

  final List<Item> items;
  final int startIndex;

  bool get isEmpty => items.isEmpty;
}

/// Play queue of a collection: only the ready videos, in the order they were
/// added. Playback starts at the tapped video, or at the first one if none.
PlayQueue buildQueue(List<Item> items, {String? startId}) {
  final ready = [for (final item in items) if (item.isReady) item];
  final index = startId == null ? 0 : ready.indexWhere((i) => i.id == startId);
  return PlayQueue(ready, index < 0 ? 0 : index);
}
