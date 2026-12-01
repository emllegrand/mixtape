/// Where the current series of downloads stands: "2/5", and the progress of
/// the one that is running.
library;

import 'models.dart';

class DownloadStatus {
  const DownloadStatus({required this.rank, required this.total, this.progress});

  /// Rank of the current download in the series, starting at 1.
  final int rank;

  /// Number of downloads in the series, finished ones included.
  final int total;

  /// Progress of the running one, from 0 to 1. Null until it has started.
  final double? progress;
}

/// Counts the downloads of a series. It starts with the first pending
/// download and ends when none are left: those added along the way make the
/// series longer, those that finish (or fail) move the rank forward.
class DownloadBatch {
  final _seen = <String>{};

  /// Call on every read of the library. Null if nothing is downloading.
  DownloadStatus? update(Iterable<Item> items) {
    final waiting = [
      for (final item in items)
        if (item.isInProgress) item,
    ];
    if (waiting.isEmpty) {
      _seen.clear();
      return null;
    }
    _seen.addAll(waiting.map((item) => item.id));
    // Only one download runs at a time: it is the only one with a progress.
    double? progress;
    for (final item in waiting) {
      if (item.progress != null) progress = item.progress;
    }
    return DownloadStatus(
      rank: _seen.length - waiting.length + 1,
      total: _seen.length,
      progress: progress,
    );
  }
}
