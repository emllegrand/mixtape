import 'package:mixtape/core/car.dart';
import 'package:mixtape/core/models.dart';
import 'package:test/test.dart';

Collection collection(String id, String name, {bool private = false}) => Collection(
      id: id,
      name: name,
      folder: name,
      createdAt: 0,
      updatedAt: 0,
      isPrivate: private,
    );

Item item(String id, String collectionId, String title, {String status = ItemStatus.ready}) => Item(
      id: id,
      collectionId: collectionId,
      sourceUrl: 'https://exemple.fr/$id',
      status: status,
      title: title,
      mediaPath: '/media/$id.mp4',
    );

final library = Library(
  collections: [
    collection('a', 'Feel good'),
    collection('b', 'Été'),
    collection('empty', 'Nothing ready'),
    collection('s', 'Secret', private: true),
  ],
  items: [
    item('a1', 'a', 'Beach'),
    item('a2', 'a', 'Waves'),
    item('a3', 'a', 'In progress', status: ItemStatus.downloading),
    item('b1', 'b', 'Sun'),
    item('v1', 'empty', 'Failed', status: ItemStatus.failed),
    item('s1', 's', 'Hidden'),
  ],
);

List<String> ids(List<CarEntry> entries) => [for (final e in entries) e.id];
List<String> titles(List<CarEntry> entries) => [for (final e in entries) e.title];

void main() {
  group('car catalog', () {
    test('the root has two tabs', () {
      expect(ids(CarCatalog(library).children(CarCatalog.rootId)),
          [CarCatalog.collectionsId, CarCatalog.recentsId]);
    });

    test('nothing to play: the root is empty', () {
      expect(CarCatalog(Library.empty).children(CarCatalog.rootId), isEmpty);
    });

    test('neither the hidden side nor collections with no ready media', () {
      final entries = CarCatalog(library).children(CarCatalog.collectionsId);
      expect(titles(entries), ['Reprendre « Feel good »', 'Feel good', 'Été']);
      expect(entries[1].subtitle, '2 vidéos');
      expect(entries[1].playable, isFalse);
    });

    test('the last collection played comes first', () {
      final entries = CarCatalog(library, lastCollectionId: 'b').children(CarCatalog.collectionsId);
      expect(titles(entries), ['Reprendre « Été »', 'Été', 'Feel good']);
    });

    test('a collection: play all, shuffle, then its ready media', () {
      final entries = CarCatalog(library).children('collection:a');
      expect(titles(entries), ['Tout lire', 'Aléatoire', 'Beach', 'Waves']);
      expect(entries.every((e) => e.playable), isTrue);
    });

    test('no shuffle for a single media item', () {
      expect(titles(CarCatalog(library).children('collection:b')), ['Tout lire', 'Sun']);
    });

    test('a hidden collection doesn\'t open', () {
      expect(CarCatalog(library).children('collection:s'), isEmpty);
    });

    test('recents: latest first, without the hidden side', () {
      expect(ids(CarCatalog(library).children(CarCatalog.recentsId)), ['b1', 'a2', 'a1']);
    });

    test('thumbnails: the media item\'s image, otherwise the collection\'s, and covers', () {
      final pictured = Library(
        collections: [
          Collection(id: 'a', name: 'Feel good', folder: 'a', createdAt: 0, updatedAt: 0, imagePath: '/t/a.jpg'),
          collection('b', 'Été'),
        ],
        items: [
          Item(id: 'a1', collectionId: 'a', sourceUrl: '', status: ItemStatus.ready, thumbPath: '/t/a1.jpg'),
          item('a2', 'a', 'No image'),
          item('b1', 'b', 'Sun'),
        ],
      );
      final catalog = CarCatalog(pictured, lastCollectionId: 'a', lastItemIds: {'a': 'a2'});
      final home = catalog.children(CarCatalog.collectionsId);
      expect([for (final e in home) e.picture], ['/t/a.jpg', '/t/a.jpg', null]);
      expect([for (final e in catalog.children('collection:a')) e.picture],
          ['/t/a.jpg', '/t/a.jpg', '/t/a1.jpg', '/t/a.jpg']);
      expect([for (final e in catalog.children(CarCatalog.recentsId)) e.picture],
          [null, '/t/a.jpg', '/t/a1.jpg']);
    });

    test('the system resume gives the media item where playback stopped', () {
      final catalog = CarCatalog(library, lastCollectionId: 'a', lastItemIds: {'a': 'a2'});
      expect(ids(catalog.children(CarCatalog.recentRootId)), ['a2']);
    });
  });

  group('what the car starts', () {
    test('a media item starts its collection at that point', () {
      final start = CarCatalog(library).resolve('a2')!;
      expect(start.collection.id, 'a');
      expect([for (final i in start.queue.items) i.id], ['a1', 'a2']);
      expect(start.queue.startIndex, 1);
      expect(start.shuffle, isFalse);
    });

    test('play all and shuffle', () {
      final catalog = CarCatalog(library);
      expect(catalog.resolve('lire:a')!.queue.startIndex, 0);
      expect(catalog.resolve('hasard:a')!.shuffle, isTrue);
    });

    test('nothing for the hidden side, a media item not ready or an unknown id', () {
      final catalog = CarCatalog(library);
      expect(catalog.resolve('s1'), isNull);
      expect(catalog.resolve('lire:s'), isNull);
      expect(catalog.resolve('a3'), isNull);
      expect(catalog.resolve('lire:empty'), isNull);
      expect(catalog.resolve('unknown'), isNull);
    });

    test('resume: the last collection, at its last video', () {
      final start = CarCatalog(library, lastCollectionId: 'a', lastItemIds: {'a': 'a2'}).resume()!;
      expect(start.collection.id, 'a');
      expect(start.queue.startIndex, 1);
    });

    test('resume with no history: the first collection, from the start', () {
      final start = CarCatalog(library).resume()!;
      expect(start.collection.id, 'a');
      expect(start.queue.startIndex, 0);
    });

    test('a last collection moved to the hidden side is not resumed', () {
      expect(CarCatalog(library, lastCollectionId: 's').resume()!.collection.id, 'a');
    });

    test('search finds a collection without accents or capitals', () {
      expect(CarCatalog(library).search('ete')!.collection.id, 'b');
    });

    test('search finds a video by its title', () {
      final start = CarCatalog(library).search('waves')!;
      expect(start.queue.items[start.queue.startIndex].id, 'a2');
    });

    test('search finds nothing from the hidden side', () {
      // Nothing matches on the main side: it's the resume, not the hidden collection.
      expect(CarCatalog(library).search('secret')!.collection.id, 'a');
      expect(CarCatalog(library).search('hidden')!.collection.id, 'a');
    });

    test('an empty search resumes', () {
      expect(CarCatalog(library, lastCollectionId: 'b').search('')!.collection.id, 'b');
    });
  });
}
