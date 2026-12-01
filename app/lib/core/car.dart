/// What the car (Android Auto) can browse and start. Pure Dart.
///
/// It only sees the main side, and only ready media: nothing of a hidden
/// playlist enters this catalog, neither its name nor a title.
library;

import 'models.dart';
import 'queue.dart';
import '../l10n/strings.dart';

/// A row of the catalog: a folder to open, or something to play.
class CarEntry {
  const CarEntry({
    required this.id,
    required this.title,
    this.subtitle,
    this.playable = false,
    this.durationS,
    this.picture,
  });

  final String id;
  final String title;
  final String? subtitle;
  final bool playable;
  final double? durationS;

  /// Thumbnail: the media item's picture, or the collection's cover.
  final String? picture;
}

/// What to load into the player.
class CarStart {
  const CarStart(this.collection, this.queue, {this.shuffle = false});

  final Collection collection;
  final PlayQueue queue;

  /// Shuffle: the player picks the first media item.
  final bool shuffle;
}

class CarCatalog {
  CarCatalog(
    Library library, {
    this.lastCollectionId,
    this.lastItemIds = const {},
  }) : _library = library.face(private: false);

  /// The main side only.
  final Library _library;

  /// Last collection played on the main side.
  final String? lastCollectionId;

  /// Last video played in each collection.
  final Map<String, String> lastItemIds;

  /// Root that Android Auto asks for, and the one for the system's resumption.
  static const rootId = 'root';
  static const recentRootId = 'recent';

  static const collectionsId = 'mixtapes';
  static const recentsId = 'recentes';
  static const resumeId = 'reprendre';
  static const _collection = 'collection:';
  static const _playAll = 'lire:';
  static const _shuffle = 'hasard:';
  static const _recentCount = 30;

  List<Item> _ready(String collectionId) => [
        for (final item in _library.itemsOf(collectionId))
          if (item.isReady) item,
      ];

  /// The collections that have something to play, the last one played first.
  List<Collection> get _collections {
    final playable = [
      for (final c in _library.collections)
        if (_ready(c.id).isNotEmpty) c,
    ];
    final last = playable.indexWhere((c) => c.id == lastCollectionId);
    if (last > 0) playable.insert(0, playable.removeAt(last));
    return playable;
  }

  /// The contents of a folder. Empty for an unknown ID.
  List<CarEntry> children(String parentId) {
    if (parentId == rootId) {
      // Two tabs, no more: the car only shows four.
      return [
        if (_collections.isNotEmpty) ...[
          const CarEntry(id: collectionsId, title: 'Mixtapes'),
          CarEntry(id: recentsId, title: tr.carRecents),
        ],
      ];
    }
    if (parentId == recentRootId) {
      // What Android offers to resume, outside the car too.
      final start = resume();
      if (start == null) return const [];
      return [_itemEntry(start.queue.items[start.queue.startIndex], start.collection.name)];
    }
    if (parentId == collectionsId) {
      final start = resume();
      final next = start?.queue.items[start.queue.startIndex];
      return [
        if (start != null)
          CarEntry(
            id: resumeId,
            title: tr.carResume(start.collection.name),
            subtitle: next!.displayTitle,
            playable: true,
            picture: _library.pictureOf(next) ?? _library.coverOf(start.collection.id),
          ),
        for (final c in _collections)
          CarEntry(
            id: '$_collection${c.id}',
            title: c.name,
            subtitle: _count(_ready(c.id)),
            picture: _library.coverOf(c.id),
          ),
      ];
    }
    if (parentId == recentsId) {
      final ready = [
        for (final item in _library.items)
          if (item.isReady) item,
      ];
      return [
        for (final item in ready.reversed.take(_recentCount))
          _itemEntry(item, _library.collection(item.collectionId)?.name),
      ];
    }
    if (parentId.startsWith(_collection)) {
      final id = parentId.substring(_collection.length);
      final items = _ready(id);
      if (_library.collection(id) == null || items.isEmpty) return const [];
      final cover = _library.coverOf(id);
      return [
        CarEntry(
          id: '$_playAll$id',
          title: tr.playAll,
          subtitle: _count(items),
          playable: true,
          picture: cover,
        ),
        if (items.length > 1)
          CarEntry(id: '$_shuffle$id', title: tr.shuffle, playable: true, picture: cover),
        for (final item in items) _itemEntry(item, item.uploader),
      ];
    }
    return const [];
  }

  CarEntry _itemEntry(Item item, String? subtitle) => CarEntry(
        id: item.id,
        title: item.displayTitle,
        subtitle: subtitle,
        playable: true,
        durationS: item.durationS,
        picture: _library.pictureOf(item),
      );

  String _count(List<Item> items) {
    final sounds = items.where((i) => i.audioOnly).length;
    return sounds == items.length ? tr.sounds(items.length) : tr.videos(items.length);
  }

  /// What a row tapped in the car starts, or null.
  CarStart? resolve(String mediaId) {
    if (mediaId == resumeId) return resume();
    if (mediaId.startsWith(_playAll)) return _start(mediaId.substring(_playAll.length));
    if (mediaId.startsWith(_shuffle)) {
      return _start(mediaId.substring(_shuffle.length), shuffle: true);
    }
    final item = _library.item(mediaId);
    return item == null || !item.isReady ? null : _start(item.collectionId, startId: item.id);
  }

  /// Where playback left off: the last collection played, at its last video.
  /// Failing that, the first collection that has something to play.
  CarStart? resume() {
    final collections = _collections;
    if (collections.isEmpty) return null;
    final id = collections.first.id;
    return _start(id, startId: lastItemIds[id]);
  }

  /// "Play Feel good on Mixtape": a collection by its name, otherwise a video
  /// by its title. With nothing specific, resume.
  CarStart? search(String query) {
    final wanted = _plain(query);
    if (wanted.isEmpty) return resume();
    for (final c in _collections) {
      if (_plain(c.name).contains(wanted)) return _start(c.id);
    }
    for (final item in _library.items) {
      if (item.isReady && _plain(item.displayTitle).contains(wanted)) {
        return _start(item.collectionId, startId: item.id);
      }
    }
    return resume();
  }

  CarStart? _start(String collectionId, {String? startId, bool shuffle = false}) {
    final collection = _library.collection(collectionId);
    if (collection == null) return null;
    final queue = buildQueue(_library.itemsOf(collectionId), startId: startId);
    return queue.isEmpty ? null : CarStart(collection, queue, shuffle: shuffle);
  }

  /// Without capitals or accents, to compare what was dictated.
  static String _plain(String text) {
    const from = 'àâäáãéèêëíìîïóòôöõúùûüçñ';
    const to = 'aaaaaeeeeiiiiooooouuuucn';
    final buffer = StringBuffer();
    for (final rune in text.toLowerCase().runes) {
      final char = String.fromCharCode(rune);
      final index = from.indexOf(char);
      buffer.write(index < 0 ? char : to[index]);
    }
    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
