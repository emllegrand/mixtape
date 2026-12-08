import 'dart:async';
import 'dart:io';

import 'package:mixtape/core/library_service.dart';
import 'package:mixtape/core/library_store.dart';
import 'package:mixtape/core/local_media.dart';
import 'package:mixtape/core/models.dart';
import 'package:mixtape/l10n/strings.dart';
import 'package:test/test.dart';

import 'fakes.dart';

void main() {
  late Directory root;
  late LibraryStore store;
  late FakeDownloader downloader;
  late FakeMedia media;
  late LibraryService service;
  var now = 1000;

  late FakeLocal local;

  LibraryService newService() => LibraryService(
        store: store,
        downloader: downloader,
        media: media,
        local: local,
        exists: (path) => media.files.contains(path),
      );

  setUp(() {
    root = Directory.systemTemp.createTempSync('mixtape_local_test');
    now = 1000;
    store = LibraryStore(root, clock: () => now++);
    downloader = FakeDownloader();
    media = FakeMedia();
    local = FakeLocal(media.files);
    service = newService();
  });

  tearDown(() => root.deleteSync(recursive: true));

  /// A linked media item, written straight into the store: the file stayed
  /// where the user had put it.
  Item linkedItem(String collectionId, String path, {int sizeBytes = 5000}) {
    final item = Item(
      id: 'link-${path.hashCode}',
      collectionId: collectionId,
      source: 'local',
      sourceUrl: '',
      sourceId: path,
      status: ItemStatus.ready,
      mediaPath: path,
      sizeBytes: sizeBytes,
      linked: true,
    );
    store.putItem(item);
    media.files.add(path);
    return item;
  }

  /// A media item stored in Mixtape (downloaded), ready.
  Item storedItem(String collectionId, String path) {
    final item = Item(
      id: 'stored-${path.hashCode}',
      collectionId: collectionId,
      source: 'instagram',
      sourceUrl: 'https://www.instagram.com/reel/abc/',
      sourceId: path,
      status: ItemStatus.ready,
      mediaPath: path,
      sizeBytes: 4200,
    );
    store.putItem(item);
    media.files.add(path);
    return item;
  }

  const userFile = '/storage/emulated/0/DCIM/Camera/clip.mp4';

  test('a library without the linked field reads fine', () {
    expect(Item.fromJson({'id': 'a', 'collection_id': 'c'}).linked, isFalse);
  });

  test('linked survives toJson/fromJson and copyWith', () {
    final item = Item(
      id: 'a',
      collectionId: 'c',
      sourceUrl: '',
      status: ItemStatus.ready,
      source: 'local',
      linked: true,
    );
    expect(item.linked, isTrue);
    expect(item.isLocal, isTrue);
    expect(Item.fromJson(item.toJson()).linked, isTrue);
    expect(item.copyWith(title: 'x').linked, isTrue);
    expect(item.copyWith(linked: false).linked, isFalse);
  });

  test('deleting a linked media item doesn\'t touch the file', () async {
    final c = service.createCollection('Musique');
    final item = linkedItem(c.id, userFile);
    await service.deleteItem(item.id);
    expect(media.deletes, isEmpty);
    expect(media.files, contains(userFile));
    expect(service.read().item(item.id), isNull);
  });

  test('deleting a collection only deletes what is stored in Mixtape', () async {
    final c = service.createCollection('Musique');
    linkedItem(c.id, userFile);
    const stored = '/media/Mixtape/Musique/a.mp4';
    storedItem(c.id, stored);
    await service.deleteCollection(c.id);
    expect(media.deletes, [stored]);
    expect(media.files, {userFile});
    expect(service.read().collection(c.id), isNull);
  });

  test('deleting a collection into another takes the link there without moving the file', () async {
    final a = service.createCollection('Musique');
    final b = service.createCollection('Sport');
    final item = linkedItem(a.id, userFile);
    await service.deleteCollection(a.id, moveTo: b.id);
    final moved = service.read().item(item.id)!;
    expect(moved.collectionId, b.id);
    expect(moved.mediaPath, userFile);
    expect(media.moves, isEmpty);
    expect(media.deletes, isEmpty);
    expect(media.files, contains(userFile));
  });

  test('rename, hide, move to the hidden side, move: never media.move for a link', () async {
    final a = service.createCollection('Musique');
    final b = service.createCollection('Sport');
    final item = linkedItem(a.id, userFile);

    await service.renameCollection(a.id, 'Autre nom');
    expect(await service.setHideMedia(true), 0);
    expect(await service.setPrivate(a.id, true), 0);
    expect(await service.moveItem(item.id, b.id), isTrue);

    expect(media.moves, isEmpty);
    expect(service.read().item(item.id)!.mediaPath, userFile);
  });

  test('the ingest() catch-up leaves a link where it is', () async {
    final c = service.createCollection('Musique');
    linkedItem(c.id, userFile);
    store.hideMedia = true;
    service = newService();
    await service.ingest();
    expect(media.moves, isEmpty);
    expect(service.read().items.single.mediaPath, userFile);
  });

  test('a link whose file is gone fails as missing', () async {
    final c = service.createCollection('Musique');
    final item = linkedItem(c.id, userFile);
    media.files.remove(userFile);
    final report = await service.ingest();
    expect(report.changed, isTrue);
    final failed = service.read().item(item.id)!;
    expect(failed.isFailed, isTrue);
    expect(failed.errorCode, 'missing');
  });

  /// A file on the phone, present in `media.files`.
  LocalFile phoneFile(String path, {bool audio = false, String? title}) {
    media.files.add(path);
    return LocalFile(
      path: path,
      audio: audio,
      name: path.split('/').last,
      title: title,
      durationS: 12,
      sizeBytes: 3000,
    );
  }

  const a = '/storage/emulated/0/DCIM/a.mp4';
  const b = '/storage/emulated/0/DCIM/b.mp4';
  const c3 = '/storage/emulated/0/DCIM/c.mp4';

  test('link: the file doesn\'t move, the media items follow the chosen order', () async {
    final col = service.createCollection('Musique');
    final files = [phoneFile(c3), phoneFile(a), phoneFile(b)];
    final report = await service.addLocal(files, col.id, move: false);
    expect(report.added, 3);
    expect(report.collection?.id, col.id);
    final items = service.read().itemsOf(col.id).toList();
    expect(items, hasLength(3));
    expect(items.every((i) => i.linked && i.isReady && i.sourceUrl.isEmpty), isTrue);
    final ordered = [...items]..sort((x, y) => x.createdAt.compareTo(y.createdAt));
    expect(ordered.map((i) => i.mediaPath), [c3, a, b]);
    expect(ordered.map((i) => i.createdAt).toSet(), hasLength(3));
    expect(local.copies, isEmpty);
    expect(local.deleteRequests, isEmpty);
  });

  test('move: copy into the collection\'s folder then a single delete request',
      () async {
    final col = service.createCollection('Musique');
    final report = await service.addLocal([phoneFile(a), phoneFile(b)], col.id, move: true);
    expect(report.added, 2);
    expect(report.originalsKept, 0);
    final items = service.read().itemsOf(col.id).toList();
    expect(items.every((i) => !i.linked), isTrue);
    expect(items.every((i) => i.mediaPath!.startsWith('/media/Mixtape/${col.folder}/')), isTrue);
    expect(local.deleteRequests, [
      [a, b],
    ]);
    expect(media.files, isNot(contains(a)));
  });

  group('videos from the photo picker (play flavor)', () {
    const cached = '/data/cache/picked/1-0/clip.mp4';

    LocalFile pickedFile() {
      media.files.add(cached);
      return const LocalFile(path: cached, audio: false, name: 'clip.mp4', durationS: 8, picked: true);
    }

    test('copied in, never linked, nothing to delete, no original reported as kept', () async {
      final col = service.createCollection('Musique');
      final report = await service.addLocal([pickedFile()], col.id, move: false);
      expect(report.added, 1);
      expect(report.originalsKept, 0);
      final item = service.read().itemsOf(col.id).single;
      expect(item.linked, isFalse);
      expect(item.mediaPath, startsWith('/media/Mixtape/${col.folder}/'));
      expect(item.sourceId, isNull);
      expect(local.copies, [cached]);
      expect(local.deleteRequests, isEmpty);
    });

    test('with moved sounds: only their originals are requested', () async {
      final col = service.createCollection('Musique');
      final report = await service.addLocal([pickedFile(), phoneFile(c3, audio: true)], col.id, move: true);
      expect(report.added, 2);
      expect(report.originalsKept, 0);
      expect(local.deleteRequests, [
        [c3],
      ]);
    });

    test('with linked sounds: the sound stays a link, the video is copied', () async {
      final col = service.createCollection('Musique');
      await service.addLocal([pickedFile(), phoneFile(c3, audio: true)], col.id, move: false);
      final items = service.read().itemsOf(col.id).toList();
      expect(items.singleWhere((i) => i.audioOnly).linked, isTrue);
      expect(items.singleWhere((i) => !i.audioOnly).linked, isFalse);
      expect(local.deleteRequests, isEmpty);
    });
  });

  test('moving into a hidden collection copies into the hidden folder', () async {
    final col = service.createCollection('Secret', private: true);
    await service.addLocal([phoneFile(a)], col.id, move: true);
    expect(service.read().itemsOf(col.id).single.mediaPath, startsWith('/media/.Mixtape/'));
  });

  test('delete refused: copies kept, originals kept', () async {
    final col = service.createCollection('Musique');
    local.grantDelete = false;
    final report = await service.addLocal([phoneFile(a), phoneFile(b)], col.id, move: true);
    expect(report.added, 2);
    expect(report.originalsKept, 2);
    expect(media.files, containsAll([a, b]));
    expect(service.read().itemsOf(col.id), hasLength(2));
  });

  group('system window around the delete request', () {
    var inWindow = false;
    var windows = 0;

    /// What the controller passes: the hidden side stays open during [body].
    Future<T> window<T>(Future<T> Function() body) async {
      windows++;
      inWindow = true;
      try {
        return await body();
      } finally {
        inWindow = false;
      }
    }

    setUp(() {
      inWindow = false;
      windows = 0;
    });

    test('move: a single window, around the request only, never during the copies',
        () async {
      final col = service.createCollection('Musique');
      var deletedInWindow = false;
      final probe = _ProbeLocal(media.files, () => deletedInWindow = inWindow);
      final copiedInWindow = <String>[];
      probe.onCopy = (path) async {
        if (inWindow) copiedInWindow.add(path);
      };
      service = LibraryService(
        store: store,
        downloader: downloader,
        media: media,
        local: probe,
        exists: (path) => media.files.contains(path),
      );
      final report =
          await service.addLocal([phoneFile(a), phoneFile(b)], col.id, move: true, systemWindow: window);
      expect(report.added, 2);
      expect(probe.copies, [a, b]);
      expect(copiedInWindow, isEmpty);
      expect(deletedInWindow, isTrue);
      expect(windows, 1);
      expect(inWindow, isFalse);
    });

    test('link: no window', () async {
      final col = service.createCollection('Musique');
      await service.addLocal([phoneFile(a)], col.id, move: false, systemWindow: window);
      expect(windows, 0);
    });

    test('nothing to delete (original linked elsewhere, or copy failed): no window', () async {
      final x = service.createCollection('X');
      final y = service.createCollection('Y');
      await service.addLocal([phoneFile(a)], x.id, move: false);
      final report = await service.addLocal([phoneFile(a)], y.id, move: true, systemWindow: window);
      expect(report.originalsKept, 1);
      local.failCopies.add(b);
      await service.addLocal([phoneFile(b)], y.id, move: true, systemWindow: window);
      expect(windows, 0);
      expect(local.deleteRequests, isEmpty);
    });

    test('converting a link: the window surrounds the delete request', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      var deletedInWindow = false;
      final probe = _ProbeLocal(media.files, () => deletedInWindow = inWindow);
      final copiedInWindow = <String>[];
      probe.onCopy = (path) async {
        if (inWindow) copiedInWindow.add(path);
      };
      service = LibraryService(
        store: store,
        downloader: downloader,
        media: media,
        local: probe,
        exists: (path) => media.files.contains(path),
      );
      expect(await service.moveLinkedIn(link.id, systemWindow: window), ConvertOutcome.moved);
      expect(copiedInWindow, isEmpty);
      expect(deletedInWindow, isTrue);
      expect(windows, 1);
    });
  });

  test('move: a delete request that throws keeps the originals and the additions',
      () async {
    final col = service.createCollection('Musique');
    service = LibraryService(
      store: store,
      downloader: downloader,
      media: media,
      local: _ThrowingDeleteLocal(media.files),
      exists: (path) => media.files.contains(path),
    );
    final report = await service.addLocal([phoneFile(a), phoneFile(b)], col.id, move: true);
    expect(report.added, 2);
    expect(report.originalsKept, 2);
    expect(report.collection?.id, col.id);
    expect(media.files, containsAll([a, b]));
    expect(service.read().itemsOf(col.id), hasLength(2));
  });

  test('an original linked elsewhere is never deleted', () async {
    final x = service.createCollection('X');
    final y = service.createCollection('Y');
    final fa = phoneFile(a);
    final fb = phoneFile(b);
    await service.addLocal([fa], x.id, move: false);
    final report = await service.addLocal([fa, fb], y.id, move: true);
    expect(report.added, 2);
    expect(local.deleteRequests, [
      [b],
    ]);
    expect(report.originalsKept, 1);
    expect(media.files, contains(a));
    await service.ingest();
    final link = service.read().itemsOf(x.id).single;
    expect(link.isReady, isTrue);
    expect(link.mediaPath, a);
  });

  test('the same file twice in one collection is a duplicate; linked in two collections, it is not',
      () async {
    final x = service.createCollection('X');
    final y = service.createCollection('Y');
    final fa = phoneFile(a);
    expect((await service.addLocal([fa], x.id, move: false)).added, 1);
    final again = await service.addLocal([fa], x.id, move: false);
    expect(again.duplicates, 1);
    expect(again.added, 0);
    expect(service.read().itemsOf(x.id), hasLength(1));
    expect((await service.addLocal([fa], y.id, move: false)).added, 1);
    final twice = await service.addLocal([phoneFile(b), phoneFile(b)], y.id, move: false);
    expect(twice.added, 1);
    expect(twice.duplicates, 1);
  });

  test('after a move whose original stayed, adding it again is a duplicate', () async {
    final col = service.createCollection('Musique');
    local.grantDelete = false;
    final fa = phoneFile(a);
    await service.addLocal([fa], col.id, move: true);
    final again = await service.addLocal([fa], col.id, move: true);
    expect(again.duplicates, 1);
    expect(again.added, 0);
  });

  test('failed copy: no media item, original untouched, the others go through', () async {
    final col = service.createCollection('Musique');
    local.failCopies.add(a);
    final report = await service.addLocal([phoneFile(a), phoneFile(b)], col.id, move: true);
    expect(report.failed, 1);
    expect(report.added, 1);
    expect(service.read().itemsOf(col.id), hasLength(1));
    expect(media.files, contains(a));
    expect(local.deleteRequests, [
      [b],
    ]);
  });

  test('file gone before the add: counted as failed', () async {
    final col = service.createCollection('Musique');
    final gone = phoneFile(a);
    media.files.remove(a);
    final report = await service.addLocal([gone, phoneFile(b)], col.id, move: false);
    expect(report.failed, 1);
    expect(report.added, 1);
    expect(service.read().itemsOf(col.id).single.mediaPath, b);
  });

  test('collection deleted in the meantime: nothing is copied or deleted', () async {
    final col = service.createCollection('Musique');
    final files = [phoneFile(a)];
    await service.deleteCollection(col.id);
    final report = await service.addLocal(files, col.id, move: true);
    expect(report.collection, isNull);
    expect(report.added, 0);
    expect(local.copies, isEmpty);
    expect(local.deleteRequests, isEmpty);
    expect(media.files, contains(a));
  });

  test('collection deleted mid-batch: no original deleted, nothing counted as added', () async {
    final col = service.createCollection('Musique');
    local.onCopy = (path) async {
      if (path == b) await service.deleteCollection(col.id);
    };
    final report = await service.addLocal([phoneFile(a), phoneFile(b)], col.id, move: true);
    expect(local.deleteRequests, isEmpty);
    expect(media.files, containsAll([a, b]));
    expect(report.added, 0);
    expect(report.failed, 2);
    expect(service.read().items, isEmpty);
    expect(media.files.where((p) => p.startsWith('/media/')), isEmpty);
  });

  test('a media item of the batch deleted mid-batch: its original stays, the others are moved',
      () async {
    final col = service.createCollection('Musique');
    local.onCopy = (path) async {
      if (path == b) await service.deleteItem(service.read().itemsOf(col.id).single.id);
    };
    final report =
        await service.addLocal([phoneFile(a), phoneFile(b), phoneFile(c3)], col.id, move: true);
    expect(local.deleteRequests, [
      [b, c3],
    ]);
    expect(media.files, contains(a));
    expect(report.added, 2);
    expect(report.failed, 1);
  });

  test('a copy gone before the delete request: its original stays, counted as kept',
      () async {
    final col = service.createCollection('Musique');
    // The copy of a vanishes during that of b (gallery, cleanup...).
    local.onCopy = (path) async {
      if (path == b) media.files.remove('/media/Mixtape/${col.folder}/a.mp4');
    };
    final report = await service.addLocal([phoneFile(a), phoneFile(b)], col.id, move: true);
    expect(local.deleteRequests, [
      [b],
    ]);
    expect(media.files, contains(a));
    expect(report.added, 2);
    expect(report.originalsKept, 1);
  });

  test('title: the audio\'s own, otherwise the name without extension', () async {
    final col = service.createCollection('Musique');
    await service.addLocal([
      phoneFile('/m/Music/x.mp3', audio: true, title: 'Mon titre'),
      phoneFile('/m/Movies/film.final.mp4'),
    ], col.id, move: false);
    final titles = service.read().itemsOf(col.id).map((i) => i.title).toSet();
    expect(titles, {'Mon titre', 'film.final'});
  });

  test('onProgress and LocalFile.fromMap', () async {
    final col = service.createCollection('Musique');
    final calls = <(int, int)>[];
    await service.addLocal([phoneFile(a), phoneFile(b)], col.id,
        move: false, onProgress: (d, t) => calls.add((d, t)));
    expect(calls, [(1, 2), (2, 2)]);
    final f = LocalFile.fromMap({
      'path': a,
      'name': 'a.mp4',
      'audio': true,
      'durationS': 3,
      'sizeBytes': 10.0,
      'addedAt': 5.0,
    });
    expect((f.durationS, f.sizeBytes, f.addedAt, f.audio, f.title), (3.0, 10, 5, true, null));
  });

  test('LocalFolder.fromMap', () {
    final folder = LocalFolder.fromMap({
      'id': '-1739773001',
      'name': 'Camera',
      'path': 'DCIM/Camera',
      'count': 214.0,
      'covers': ['/a.mp4', null, '/b.mp4'],
    });
    expect((folder.id, folder.name, folder.path, folder.count), ('-1739773001', 'Camera', 'DCIM/Camera', 214));
    expect(folder.covers, ['/a.mp4', '/b.mp4']);
    final bare = LocalFolder.fromMap({'id': '7'});
    expect((bare.name, bare.path, bare.count), ('', '', 0));
    expect(bare.covers, isEmpty);
  });

  test('addLocal without LocalMedia throws StateError', () {
    final bare = LibraryService(store: store, downloader: downloader, media: media);
    expect(() => bare.addLocal([], 'x', move: false), throwsStateError);
  });

  test('PickSelection: tap order, second tap unchecks, a given path only once', () {
    final sel = PickSelection();
    final fa = phoneFile(a);
    final fb = phoneFile(b);
    sel.toggle(fb);
    sel.toggle(fa);
    expect(sel.files.map((f) => f.path), [b, a]);
    expect((sel.rankOf(b), sel.rankOf(a), sel.rankOf(c3)), (1, 2, null));
    sel.toggle(phoneFile(b)); // another object, same path: unchecks
    expect(sel.length, 1);
    expect(sel.rankOf(a), 1);
    sel.toggle(fa);
    sel.toggle(fa);
    expect(sel.length, 1);
  });

  test('usedBytes and storedCount ignore linked media; linkedCount and isLinkedPath', () {
    final a = service.createCollection('Musique');
    final b = service.createCollection('Sport');
    final link = linkedItem(a.id, userFile, sizeBytes: 9000);
    storedItem(a.id, '/media/Mixtape/Musique/a.mp4');
    final library = service.read();
    expect(library.usedBytes, 4200);
    expect(library.storedCount, 1);
    expect(library.linkedCount(a.id), 1);
    expect(library.linkedCount(b.id), 0);
    expect(library.isLinkedPath(userFile), isTrue);
    expect(library.isLinkedPath(userFile, exceptItemId: link.id), isFalse);
    expect(library.isLinkedPath('/media/Mixtape/Musique/a.mp4'), isFalse);
  });

  group('final message of an add', () {
    const zik = Collection(id: 'z', name: 'Zik', folder: 'Zik', createdAt: 0, updatedAt: 0);
    const secret = Collection(
      id: 's',
      name: 'Secret',
      folder: 'Secret',
      createdAt: 0,
      updatedAt: 0,
      isPrivate: true,
    );

    tearDown(() => useLanguage('fr'));

    test('a media item added on the main side: the collection name', () {
      expect(addLocalMessage(const AddLocalReport(collection: zik, added: 1)), 'Ajouté à Zik');
      expect(addLocalMessage(const AddLocalReport(collection: zik, added: 3)), '3 médias ajoutés à Zik');
    });

    test('on the hidden side, never the collection name', () {
      expect(addLocalMessage(const AddLocalReport(collection: secret, added: 1)), 'Ajouté à la face B');
      final all = addLocalMessage(const AddLocalReport(
        collection: secret,
        added: 2,
        duplicates: 1,
        failed: 1,
        originalsKept: 1,
      ));
      expect(all, contains('la face B'));
      expect(all.contains(secret.name), isFalse);
    });

    test('each count, alone then together', () {
      String only({int duplicates = 0, int failed = 0, int originalsKept = 0}) =>
          addLocalMessage(AddLocalReport(
            collection: zik,
            duplicates: duplicates,
            failed: failed,
            originalsKept: originalsKept,
          ));
      expect(only(duplicates: 1), '1 déjà dans la playlist');
      expect(only(duplicates: 2), '2 déjà dans la playlist');
      expect(only(failed: 1), '1 n\'a pas pu être ajouté');
      expect(only(failed: 2), '2 n\'ont pas pu être ajoutés');
      expect(only(originalsKept: 1), '1 original est resté à sa place');
      expect(only(originalsKept: 2), '2 originaux sont restés à leur place');
      expect(
        addLocalMessage(const AddLocalReport(
          collection: zik,
          added: 3,
          duplicates: 1,
          failed: 2,
          originalsKept: 1,
        )),
        '3 médias ajoutés à Zik. 1 déjà dans la playlist. '
        '2 n\'ont pas pu être ajoutés. 1 original est resté à sa place.',
      );
    });

    test('collection gone: the video could not be added', () {
      expect(addLocalMessage(const AddLocalReport(failed: 2)), 'Mixtape : la vidéo n\'a pas pu être ajoutée');
    });

    test('in English', () {
      useLanguage('en');
      expect(addLocalMessage(const AddLocalReport(collection: zik, added: 1)), 'Added to Zik');
      expect(addLocalMessage(const AddLocalReport(collection: secret, added: 4)), '4 items added to the hidden side');
      expect(
        addLocalMessage(const AddLocalReport(
          collection: zik,
          added: 2,
          duplicates: 1,
          failed: 1,
          originalsKept: 2,
        )),
        '2 items added to Zik. 1 already in the playlist. '
        '1 could not be added. 2 originals were left in place.',
      );
      expect(addLocalMessage(const AddLocalReport(collection: zik, originalsKept: 1)),
          '1 original was left in place');
      expect(addLocalMessage(const AddLocalReport()), 'Mixtape: the video couldn\'t be added');
    });

    test('the "move or leave" sheet agrees in number and gender', () {
      expect(tr.filesFor(videos: 3, sounds: 0, name: 'Zik'), '3 vidéos pour Zik');
      expect(tr.filesFor(videos: 0, sounds: 2, name: 'Zik'), '2 sons pour Zik');
      expect(tr.filesFor(videos: 2, sounds: 3, name: 'Zik'), '5 médias pour Zik');
      expect(tr.filesFor(videos: 1, sounds: 0, name: 'Zik'), '1 vidéo pour Zik');
      expect(tr.whereShouldTheyLive(videos: 3, sounds: 0), 'Où doivent-elles vivre ?');
      expect(tr.whereShouldTheyLive(videos: 1, sounds: 1), 'Où doivent-ils vivre ?');
      expect(tr.whereShouldTheyLive(videos: 1, sounds: 0), 'Où doit-elle vivre ?');
      expect(tr.whereShouldTheyLive(videos: 0, sounds: 1), 'Où doit-il vivre ?');
      expect(
        tr.moveIntoMixtapeHint(videos: 3, sounds: 0),
        'Elles quittent leur dossier pour celui de la playlist. '
        'Les supprimer de Mixtape les supprime du téléphone.',
      );
      expect(tr.leaveInPlace(videos: 3, sounds: 0), 'Laisser à leur place');
      expect(tr.leaveInPlace(videos: 1, sounds: 0), 'Laisser à sa place');
      expect(
        tr.leaveInPlaceHint(videos: 3, sounds: 0),
        'Mixtape garde seulement un lien. Les retirer de Mixtape ne supprime rien.',
      );
      expect(tr.leaveInPlaceHint(videos: 0, sounds: 1),
          'Mixtape garde seulement un lien. Le retirer de Mixtape ne supprime rien.');
      expect(tr.staysInGallery(videos: 3, sounds: 0), 'Elles restent visibles dans la galerie du téléphone.');
      expect(tr.staysInGallery(videos: 1, sounds: 0), 'Elle reste visible dans la galerie du téléphone.');
      useLanguage('en');
      expect(tr.filesFor(videos: 0, sounds: 1, name: 'Zik'), '1 sound for Zik');
      expect(tr.whereShouldTheyLive(videos: 3, sounds: 0), 'Where should they live?');
      expect(
        tr.moveIntoMixtapeHint(videos: 3, sounds: 0),
        'They leave their folder for the playlist\'s. '
        'Deleting them from Mixtape deletes them from the phone.',
      );
      expect(tr.leaveInPlace(videos: 3, sounds: 0), 'Leave in place');
      expect(tr.staysInGallery(videos: 2, sounds: 0), 'They stay visible in the phone\'s gallery.');
    });
  });

  test('the permanent permission is offered only once: manageMediaOffered is remembered', () {
    expect(store.manageMediaOffered, isFalse);
    store.manageMediaOffered = true;
    expect(LibraryStore(root).manageMediaOffered, isTrue);
  });

  group('convert, find, partial access', () {
    test('converting a link: same id, no longer linked, file in the collection\'s folder, original deleted',
        () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      expect(await service.moveLinkedIn(link.id), ConvertOutcome.moved);
      final item = service.read().item(link.id)!;
      expect(item.linked, isFalse);
      expect(item.mediaPath, '/media/Mixtape/${col.folder}/clip.mp4');
      expect(item.isReady, isTrue);
      expect(local.deleteRequests, [
        [userFile],
      ]);
      expect(media.files, isNot(contains(userFile)));
      expect(media.files, contains(item.mediaPath));
    });

    test('converting a link still linked elsewhere keeps the original', () async {
      final x = service.createCollection('X');
      final y = service.createCollection('Y');
      final first = linkedItem(x.id, userFile);
      final other = Item(
        id: 'other',
        collectionId: y.id,
        source: 'local',
        sourceUrl: '',
        sourceId: userFile,
        status: ItemStatus.ready,
        mediaPath: userFile,
        linked: true,
      );
      store.putItem(other);
      expect(await service.moveLinkedIn(first.id), ConvertOutcome.originalKept);
      expect(service.read().item(first.id)!.linked, isFalse);
      expect(local.deleteRequests, isEmpty);
      expect(media.files, contains(userFile));
      expect(service.read().item('other')!.linked, isTrue);
    });

    test('convert: Android refuses the delete, the original stays', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      local.grantDelete = false;
      expect(await service.moveLinkedIn(link.id), ConvertOutcome.originalKept);
      expect(service.read().item(link.id)!.linked, isFalse);
      expect(media.files, contains(userFile));
    });

    test('convert: copy impossible, the link stays', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      local.failCopies.add(userFile);
      expect(await service.moveLinkedIn(link.id), ConvertOutcome.failed);
      final item = service.read().item(link.id)!;
      expect(item.linked, isTrue);
      expect(item.mediaPath, userFile);
      expect(local.deleteRequests, isEmpty);
    });

    test('convert: a copy that throws leaves the link intact', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      local.onCopy = (_) async => throw StateError('boom');
      expect(await service.moveLinkedIn(link.id), ConvertOutcome.failed);
      expect(service.read().item(link.id)!.linked, isTrue);
      expect(local.deleteRequests, isEmpty);
    });

    test('convert: a delete that throws gives originalKept', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      final throwing = _ThrowingDeleteLocal(media.files);
      service = LibraryService(
        store: store,
        downloader: downloader,
        media: media,
        local: throwing,
        exists: (path) => media.files.contains(path),
      );
      expect(await service.moveLinkedIn(link.id), ConvertOutcome.originalKept);
      expect(service.read().item(link.id)!.linked, isFalse);
      expect(media.files, contains(userFile));
    });

    test('convert: the original is only requested after the copy is stored', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      String? pathWhenDeleting;
      final probe = _ProbeLocal(media.files, () {
        pathWhenDeleting = service.read().item(link.id)?.mediaPath;
      });
      service = LibraryService(
        store: store,
        downloader: downloader,
        media: media,
        local: probe,
        exists: (path) => media.files.contains(path),
      );
      await service.moveLinkedIn(link.id);
      expect(pathWhenDeleting, '/media/Mixtape/${col.folder}/clip.mp4');
    });

    test('convert: a copy gone before the delete request keeps the original',
        () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      final copy = '/media/Mixtape/${col.folder}/clip.mp4';
      // The copy is stored, then vanishes before the request.
      service = LibraryService(
        store: store,
        downloader: downloader,
        media: media,
        local: local,
        exists: (path) => path != copy && media.files.contains(path),
      );
      expect(await service.moveLinkedIn(link.id), ConvertOutcome.originalKept);
      expect(local.deleteRequests, isEmpty);
      expect(media.files, contains(userFile));
    });

    test('convert: an item that is not a link, or unknown, is refused', () async {
      final col = service.createCollection('Musique');
      final stored = storedItem(col.id, '/media/Mixtape/Musique/a.mp4');
      expect(await service.moveLinkedIn(stored.id), ConvertOutcome.failed);
      expect(await service.moveLinkedIn('nope'), ConvertOutcome.failed);
      expect(local.copies, isEmpty);
    });

    test('partial or no access: an unreadable link is not marked missing', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      media.files.remove(userFile);
      for (final level in [MediaAccess.partial, MediaAccess.none]) {
        local.accessLevel = level;
        final report = await service.ingest();
        expect(report.changed, isFalse);
        expect(service.read().item(link.id)!.isReady, isTrue);
      }
    });

    test('full access: it is', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      media.files.remove(userFile);
      local.accessLevel = MediaAccess.full;
      final report = await service.ingest();
      expect(report.changed, isTrue);
      expect(service.read().item(link.id)!.errorCode, 'missing');
    });

    test('access is read once per type and per pass, only if a link needs judging', () async {
      final col = service.createCollection('Musique');
      final counting = _CountingLocal(media.files);
      service = LibraryService(
        store: store,
        downloader: downloader,
        media: media,
        local: counting,
        exists: (path) => media.files.contains(path),
      );
      await service.ingest(); // nothing to judge
      expect(counting.reads, isEmpty);
      for (final p in ['/p/1.mp4', '/p/2.mp4']) {
        linkedItem(col.id, p);
        media.files.remove(p);
      }
      store.putItem(Item(
        id: 'snd',
        collectionId: col.id,
        source: 'local',
        sourceUrl: '',
        sourceId: '/p/s.mp3',
        audioOnly: true,
        status: ItemStatus.ready,
        mediaPath: '/p/s.mp3',
        linked: true,
      ));
      await service.ingest();
      expect(counting.reads, hasLength(2)); // 2 videos + 1 audio: two reads
      expect(counting.reads.toSet(), {false, true});
    });

    test('a stored media item that is gone is judged without reading access', () async {
      final col = service.createCollection('Musique');
      final stored = storedItem(col.id, '/media/Mixtape/Musique/a.mp4');
      media.files.remove('/media/Mixtape/Musique/a.mp4');
      final counting = _CountingLocal(media.files);
      service = LibraryService(
        store: store,
        downloader: downloader,
        media: media,
        local: counting,
        exists: (path) => media.files.contains(path),
      );
      await service.ingest();
      expect(counting.reads, isEmpty);
      expect(service.read().item(stored.id)!.errorCode, 'missing');
    });

    test('finding clears the failure and takes the new location', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      store.putItem(link.copyWith(thumbPath: '/thumbs/old.jpg'));
      media.files.remove(userFile);
      await service.ingest();
      expect(service.read().item(link.id)!.isFailed, isTrue);

      const moved = '/storage/emulated/0/Download/clip.mp4';
      final file = phoneFile(moved);
      expect(await service.relink(link.id, file), isTrue);
      final item = service.read().item(link.id)!;
      expect(item.isReady, isTrue);
      expect(item.errorCode, isNull);
      expect(item.errorMessage, isNull);
      expect(item.mediaPath, moved);
      expect(item.sourceId, moved);
      expect(item.durationS, 12);
      expect(item.sizeBytes, 3000);
      // The thumbnail is redone from the found file, under the same id.
      expect(item.thumbPath, '/thumbs/${link.id}.jpg');
      expect(local.thumbs, [(moved, link.id)]);
      expect(item.linked, isTrue);
    });

    test('finding a file with no thumbnail keeps the old one', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      store.putItem(link.copyWith(thumbPath: '/thumbs/old.jpg'));
      media.files.remove(userFile);
      await service.ingest();
      const moved = '/storage/emulated/0/Download/clip.mp4';
      local.noThumbs.add(moved);
      expect(await service.relink(link.id, phoneFile(moved)), isTrue);
      expect(service.read().item(link.id)!.thumbPath, '/thumbs/old.jpg');
    });

    test('finding a refused file doesn\'t redo the thumbnail', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      const other = '/storage/emulated/0/DCIM/other.mp4';
      linkedItem(col.id, other);
      expect(await service.relink(link.id, phoneFile(other)), isFalse);
      expect(local.thumbs, isEmpty);
    });

    test('finding refuses a file another media item of the collection already has', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      media.files.remove(userFile);
      await service.ingest();

      // Linked in the same collection.
      const other = '/storage/emulated/0/DCIM/other.mp4';
      linkedItem(col.id, other);
      expect(await service.relink(link.id, phoneFile(other)), isFalse);

      // Moved into Mixtape from this file: its copy is elsewhere, but
      // it's the same media item.
      await service.addLocal([phoneFile(b)], col.id, move: true);
      expect(await service.relink(link.id, phoneFile(b)), isFalse);

      final item = service.read().item(link.id)!;
      expect(item.isFailed, isTrue);
      expect(item.mediaPath, userFile);

      // The same file linked in another collection is no problem.
      final elsewhere = service.createCollection('Autre');
      const shared = '/storage/emulated/0/DCIM/shared.mp4';
      linkedItem(elsewhere.id, shared);
      expect(await service.relink(link.id, phoneFile(shared)), isTrue);
      expect(service.read().item(link.id)!.mediaPath, shared);
    });

    test('finding refuses what is not a link', () async {
      final col = service.createCollection('Musique');
      final stored = storedItem(col.id, '/media/Mixtape/Musique/a.mp4');
      expect(await service.relink(stored.id, phoneFile(a)), isFalse);
      expect(await service.relink('nope', phoneFile(a)), isFalse);
      expect(service.read().item(stored.id)!.mediaPath, '/media/Mixtape/Musique/a.mp4');
    });

    test('retryItem ignores a media item from the phone', () async {
      final col = service.createCollection('Musique');
      final link = linkedItem(col.id, userFile);
      media.files.remove(userFile);
      await service.ingest();
      expect(service.read().item(link.id)!.isFailed, isTrue);
      await service.retryItem(link.id);
      expect(downloader.enqueued, isEmpty);
      expect(service.read().item(link.id)!.isFailed, isTrue);
    });

    test('deletionCounts separates stored and linked', () {
      final col = service.createCollection('Musique');
      for (var i = 0; i < 5; i++) {
        storedItem(col.id, '/media/Mixtape/Musique/s$i.mp4');
      }
      for (var i = 0; i < 3; i++) {
        linkedItem(col.id, '/storage/emulated/0/DCIM/l$i.mp4');
      }
      final other = service.createCollection('Autre');
      linkedItem(other.id, '/storage/emulated/0/DCIM/z.mp4');
      expect(service.read().deletionCounts(col.id), (stored: 5, linked: 3));
      expect(service.read().deletionCounts(other.id), (stored: 0, linked: 1));
      expect(service.read().deletionCounts('nope'), (stored: 0, linked: 0));
    });
  });

  group('collection delete dialog', () {
    tearDown(() => useLanguage('fr'));

    test('no link: the current text', () {
      expect(deleteCollectionMessage((stored: 1, linked: 0)), 'Cette playlist contient 1 vidéo.');
      expect(deleteCollectionMessage((stored: 4, linked: 0)), 'Cette playlist contient 4 vidéos.');
    });

    test('mixed: both counts', () {
      expect(
        deleteCollectionMessage((stored: 5, linked: 3)),
        '5 vidéos rangées dans Mixtape seront supprimées du téléphone. '
        '3 vidéos liées restent à leur place : seul leur lien disparaît.',
      );
      expect(
        deleteCollectionMessage((stored: 1, linked: 1)),
        '1 vidéo rangée dans Mixtape sera supprimée du téléphone. '
        '1 vidéo liée reste à sa place : seul son lien disparaît.',
      );
    });

    test('links only: the second sentence alone', () {
      expect(
        deleteCollectionMessage((stored: 0, linked: 3)),
        'Ses 3 vidéos liées restent à leur place : seul leur lien disparaît.',
      );
      expect(
        deleteCollectionMessage((stored: 0, linked: 1)),
        'Sa vidéo liée reste à sa place : seul son lien disparaît.',
      );
    });

    test('in English', () {
      useLanguage('en');
      expect(deleteCollectionMessage((stored: 2, linked: 0)), 'This playlist contains 2 videos.');
      expect(
        deleteCollectionMessage((stored: 5, linked: 3)),
        '5 videos stored in Mixtape will be deleted from the phone. '
        '3 linked videos stay where they are: only their link is removed.',
      );
      expect(
        deleteCollectionMessage((stored: 1, linked: 1)),
        '1 video stored in Mixtape will be deleted from the phone. '
        '1 linked video stays where it is: only its link is removed.',
      );
      expect(
        deleteCollectionMessage((stored: 0, linked: 3)),
        'Its 3 linked videos stay where they are: only their link is removed.',
      );
      expect(
        deleteCollectionMessage((stored: 0, linked: 1)),
        'Its linked video stays where it is: only its link is removed.',
      );
    });

    test('with "Move elsewhere": the counts only apply to "Delete all"', () {
      expect(
        deleteCollectionMessage((stored: 3, linked: 1), withMoveChoice: true),
        'Tout supprimer : 3 vidéos rangées dans Mixtape seront supprimées du téléphone. '
        '1 vidéo liée reste à sa place : seul son lien disparaît.',
      );
      expect(
        deleteCollectionMessage((stored: 0, linked: 2), withMoveChoice: true),
        'Tout supprimer : Ses 2 vidéos liées restent à leur place : seul leur lien disparaît.',
      );
      // Without links, the current text promises no deletion.
      expect(
        deleteCollectionMessage((stored: 2, linked: 0), withMoveChoice: true),
        'Cette playlist contient 2 vidéos.',
      );
      useLanguage('en');
      expect(
        deleteCollectionMessage((stored: 3, linked: 1), withMoveChoice: true),
        'Delete all: 3 videos stored in Mixtape will be deleted from the phone. '
        '1 linked video stays where it is: only its link is removed.',
      );
      expect(
        deleteCollectionMessage((stored: 0, linked: 1), withMoveChoice: true),
        'Delete all: Its linked video stays where it is: only its link is removed.',
      );
    });

    test('the collection\'s other texts agree', () {
      expect(tr.linkedCount(1), '1 liée');
      expect(tr.linkedCount(3), '3 liées');
      expect(tr.linkedStayVisible(1), '1 vidéo liée reste visible dans la galerie.');
      expect(tr.linkedStayVisible(3), '3 vidéos liées restent visibles dans la galerie.');
      expect(tr.notSentFromPhone(1), '1 média du téléphone n\'a pas été envoyé.');
      expect(tr.notSentFromPhone(2), '2 médias du téléphone n\'ont pas été envoyés.');
      expect(tr.fileStaysIn('Camera'), 'Le fichier reste sur le téléphone, dans Camera.');
      useLanguage('en');
      expect(tr.linkedCount(3), '3 linked');
      expect(tr.linkedStayVisible(3), '3 linked videos stay visible in the gallery.');
      expect(tr.linkedStayVisible(1), '1 linked video stays visible in the gallery.');
      expect(tr.notSentFromPhone(2), '2 items from this phone were not sent.');
      expect(tr.notSentFromPhone(1), '1 item from this phone was not sent.');
      expect(tr.fileStaysIn('Camera'), 'The file stays on the phone, in Camera.');
    });
  });

  group('picker screen', () {
    /// A file added to the phone at [when] (local time).
    LocalFile at(String path, DateTime when) => LocalFile(
          path: path,
          audio: false,
          name: path.split('/').last,
          addedAt: when.millisecondsSinceEpoch ~/ 1000,
        );

    test('groups by date: today, this week, then by month, most recent first', () {
      final now = DateTime(2026, 11, 30, 15);
      final files = [
        at('/f/oct', DateTime(2026, 10, 2)),
        at('/f/today-early', DateTime(2026, 11, 30, 0, 5)),
        at('/f/week', DateTime(2026, 11, 24, 12)),
        at('/f/nov', DateTime(2026, 11, 23, 23, 59)),
        at('/f/today', DateTime(2026, 11, 30, 14)),
        at('/f/last-year', DateTime(2025, 11, 30)),
        at('/f/yesterday', DateTime(2026, 11, 29, 22)),
        at('/f/nov-early', DateTime(2026, 11, 1)),
      ];
      final sections = groupByDate(files, now);
      expect(
        sections.map((s) => (s.bucket, s.year, s.month)),
        [
          (DateBucket.today, 0, 0),
          (DateBucket.thisWeek, 0, 0),
          (DateBucket.month, 2026, 11),
          (DateBucket.month, 2026, 10),
          (DateBucket.month, 2025, 11),
        ],
      );
      expect(sections.map((s) => s.files.map((f) => f.path.substring(3)).toList()), [
        ['today', 'today-early'],
        ['yesterday', 'week'],
        ['nov', 'nov-early'],
        ['oct'],
        ['last-year'],
      ]);
      expect(groupByDate(const [], now), isEmpty);
    });

    test('groups by date: at the start of a month, the week spills into the previous month', () {
      final now = DateTime(2026, 12, 2, 9);
      final sections = groupByDate([
        at('/f/a', DateTime(2026, 11, 27)),
        at('/f/b', DateTime(2026, 11, 25, 23)),
      ], now);
      expect(sections.map((s) => (s.bucket, s.month)), [
        (DateBucket.thisWeek, 0),
        (DateBucket.month, 11),
      ]);
    });

    test('greyed out: phone files already in the target collection, and nothing else', () {
      final x = service.createCollection('X');
      final y = service.createCollection('Y');
      linkedItem(x.id, '/p/linked.mp4');
      // Moved into Mixtape: sourceId keeps the original location.
      store.putItem(Item(
        id: 'moved',
        collectionId: x.id,
        source: 'local',
        sourceUrl: '',
        sourceId: '/p/moved.mp4',
        status: ItemStatus.ready,
        mediaPath: '/media/Mixtape/X/moved.mp4',
      ));
      // Downloaded: sourceId is the site's id, not a path.
      storedItem(x.id, '/p/downloaded.mp4');
      linkedItem(y.id, '/p/elsewhere.mp4');
      final library = service.read();
      expect(pathsAlreadyIn(library, x.id), {'/p/linked.mp4', '/p/moved.mp4'});
      expect(pathsAlreadyIn(library, y.id), {'/p/elsewhere.mp4'});
      expect(pathsAlreadyIn(library, null), isEmpty);
      expect(pathsAlreadyIn(library, 'nope'), isEmpty);
    });

    test('a file\'s folder: the parent folder name', () {
      expect(parentFolderName('/storage/emulated/0/Music/Recordings/memo.m4a'), 'Recordings');
      expect(parentFolderName('clip.mp4'), '');
    });
  });

  group('picker screen thumbnails', () {
    /// Requests that are completed by hand.
    late Map<String, Completer<String?>> running;
    late List<String> asked;
    late ThumbLoader<String, String> loader;

    ThumbLoader<String, String> newLoader({int capacity = 200}) => ThumbLoader<String, String>(
          (key) {
            asked.add(key);
            return (running[key] = Completer<String?>()).future;
          },
          capacity: capacity,
        );

    setUp(() {
      running = {};
      asked = [];
      loader = newLoader();
    });

    test('at most four requests at once, the latest requested first', () async {
      final results = <String, String?>{};
      for (final key in ['a', 'b', 'c', 'd', 'e', 'f']) {
        loader.get(key).then((value) => results[key] = value);
      }
      expect(asked, ['a', 'b', 'c', 'd']);
      running['b']!.complete('B');
      await pumpEventQueue();
      expect(asked, ['a', 'b', 'c', 'd', 'f']);
      expect(results, {'b': 'B'});
      running['a']!.complete(null);
      await pumpEventQueue();
      expect(asked.last, 'e');
      expect(results, {'b': 'B', 'a': null});
    });

    test('a given thumbnail is requested only once, then read from memory', () async {
      final first = loader.get('a');
      final second = loader.get('a');
      expect(asked, ['a']);
      expect(loader.peek('a'), (false, null));
      running['a']!.complete('A');
      expect(await first, 'A');
      expect(await second, 'A');
      expect(loader.peek('a'), (true, 'A'));
      expect(await loader.get('a'), 'A');
      expect(asked, ['a']);
    });

    test('"no thumbnail" is remembered too', () async {
      final future = loader.get('a');
      running['a']!.complete(null);
      expect(await future, isNull);
      expect(loader.peek('a'), (true, null));
      await loader.get('a');
      expect(asked, ['a']);
    });

    test('beyond capacity, the least recently seen is forgotten', () async {
      loader = newLoader(capacity: 2);
      for (final key in ['a', 'b']) {
        final future = loader.get(key);
        running[key]!.complete(key.toUpperCase());
        await future;
      }
      loader.peek('a'); // "a" was just seen again: "b" is the oldest
      final c = loader.get('c');
      running['c']!.complete('C');
      await c;
      expect(loader.peek('a').$1, isTrue);
      expect(loader.peek('b').$1, isFalse);
      expect(loader.peek('c').$1, isTrue);
    });

    test('a request dropped before it starts is never made', () async {
      for (final key in ['a', 'b', 'c', 'd', 'e', 'f']) {
        loader.get(key);
      }
      final kept = loader.get('e'); // two tiles are waiting for "e"
      loader.release('e');
      loader.release('f');
      running['a']!.complete('A');
      await pumpEventQueue();
      expect(asked, ['a', 'b', 'c', 'd', 'e']);
      running['e']!.complete('E');
      expect(await kept, 'E');
      loader.release('a'); // already finished: no effect
      expect(loader.peek('a'), (true, 'A'));
    });

    test('a failing request counts as "no thumbnail"', () async {
      final future = loader.get('a');
      running['a']!.completeError(StateError('boom'));
      expect(await future, isNull);
    });
  });
}

/// Android throws when trying to delete the originals.
class _ThrowingDeleteLocal extends FakeLocal {
  _ThrowingDeleteLocal(super.files);

  @override
  Future<bool> deleteOriginals(List<String> paths) async => throw StateError('hard refusal');
}

/// Calls [onDelete] at the time of the delete request.
class _ProbeLocal extends FakeLocal {
  _ProbeLocal(super.files, this.onDelete);

  final void Function() onDelete;

  @override
  Future<bool> deleteOriginals(List<String> paths) {
    onDelete();
    return super.deleteOriginals(paths);
  }
}

/// Records each access read (true: audio).
class _CountingLocal extends FakeLocal {
  _CountingLocal(super.files);

  final reads = <bool>[];

  @override
  Future<MediaAccess> access({required bool audio}) {
    reads.add(audio);
    return super.access(audio: audio);
  }
}
