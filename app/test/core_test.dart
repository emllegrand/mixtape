import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mixtape/core/download_batch.dart';
import 'package:mixtape/core/face_b_guard.dart';
import 'package:mixtape/core/library_service.dart';
import 'package:mixtape/core/library_store.dart';
import 'package:mixtape/core/links.dart';
import 'package:mixtape/core/models.dart';
import 'package:mixtape/core/queue.dart';
import 'package:test/test.dart';

import 'fakes.dart';

const reel = 'https://www.instagram.com/reel/DeMht9wtI1-/?igsh=abc';
const tiktok = 'https://vm.tiktok.com/ZMabcdef/';

void main() {
  late Directory root;
  late LibraryStore store;
  late FakeDownloader downloader;
  late FakeMedia media;
  late LibraryService service;
  var now = 1000;

  setUp(() {
    root = Directory.systemTemp.createTempSync('mixtape_test');
    now = 1000;
    store = LibraryStore(root, clock: () => now++);
    downloader = FakeDownloader();
    media = FakeMedia();
    service = LibraryService(
      store: store,
      downloader: downloader,
      media: media,
      exists: (path) => media.files.contains(path),
    );
  });

  tearDown(() => root.deleteSync(recursive: true));

  /// What the Android code writes at the end of a successful download.
  void finish(
    String id, {
    String? source,
    String? sourceId,
    String folder = 'Musique',
    String? title,
    bool hidden = false,
  }) {
    final path =
        '/media/${hidden ? '.Mixtape' : 'Mixtape'}/$folder/${source ?? 'instagram'}-${sourceId ?? id}.mp4';
    media.files.add(path);
    final thumb = File('${store.thumbsDir.path}/$id.jpg')..writeAsStringSync('jpeg');
    Directory('${store.jobsDir.path}/$id').createSync(recursive: true);
    File('${store.jobsDir.path}/$id/result.json').writeAsStringSync(jsonEncode({
      'ok': true,
      'media_path': path,
      'thumb_path': thumb.path,
      'folder': folder,
      'hidden': hidden,
      'source': ?source,
      'source_id': ?sourceId,
      'title': ?title,
      'uploader': 'account',
      'caption': 'A caption',
      'duration_s': 12.5,
      'size_bytes': 4200,
    }));
    downloader.scheduled.remove(id);
  }

  void fail(String id, String code) {
    Directory('${store.jobsDir.path}/$id').createSync(recursive: true);
    File('${store.jobsDir.path}/$id/result.json')
        .writeAsStringSync(jsonEncode({'ok': false, 'error_code': code, 'error_message': 'detail'}));
    downloader.scheduled.remove(id);
  }

  Future<Item> add(String url, Collection c, {bool audioOnly = false}) async {
    expect(await service.addLink(url, c.id, audioOnly: audioOnly), AddOutcome.added);
    return service.read().items.last;
  }

  group('links', () {
    test('extracts the first link and strips punctuation', () {
      expect(extractLink('Look at $reel. Great!'), reel);
      expect(extractLink('nothing here'), isNull);
      expect(extractLink(null), isNull);
    });

    test('Instagram: id read from the link', () {
      for (final url in [
        reel,
        'https://instagram.com/p/DeMht9wtI1-',
        'https://www.instagram.com/compte/reel/DeMht9wtI1-/',
        'http://instagr.am/tv/DeMht9wtI1-/',
      ]) {
        final ref = parseLink(url)!;
        expect((ref.source, ref.sourceId), ('instagram', 'DeMht9wtI1-'), reason: url);
      }
      expect(parseLink('https://www.instagram.com/share/reel/BAbc123')!.sourceId, isNull);
      expect(parseLink('https://www.instagram.com/compte/'), isNull);
    });

    test('other sites: accepted, name taken from the address', () {
      expect(parseLink(tiktok)!.source, 'tiktok');
      expect(parseLink('https://youtu.be/abc')!.source, 'youtube');
      expect(parseLink('https://music.youtube.com/watch?v=abc')!.source, 'youtube');
      expect(parseLink('https://www.bbc.co.uk/programmes/x')!.source, 'bbc');
    });

    test('non-public addresses refused', () {
      for (final url in [
        'http://localhost:8000/v',
        'http://192.168.1.10/v.mp4',
        'http://10.0.0.1/v',
        'http://server.local/v',
        'http://[::1]/v',
        'ftp://example.com/v',
        'not a link',
      ]) {
        expect(parseLink(url), isNull, reason: url);
      }
    });

    test('YouTube recognized under all its addresses', () {
      for (final url in [
        'https://youtu.be/abc',
        'https://www.youtube.com/watch?v=abc',
        'https://m.youtube.com/shorts/abc',
        'https://music.youtube.com/watch?v=abc',
        'https://www.youtube-nocookie.com/embed/abc',
      ]) {
        expect(isYoutube(url), isTrue, reason: url);
      }
      expect(isYoutube('https://notyoutube.com/abc'), isFalse);
      expect(isYoutube(reel), isFalse);
    });
  });

  group('names', () {
    test('folder: forbidden characters, length, case-insensitive duplicates', () {
      expect(folderName('Mes/vidéos: top?', []), 'Mes_vidéos_ top_');
      expect(folderName('  ..  ', []), 'Playlist');
      expect(folderName('a' * 80, []).length, 60);
      expect(folderName('Zik', ['zik']), 'Zik (2)');
      expect(folderName('Zik', ['ZIK', 'zik (2)']), 'Zik (3)');
    });

    test('default title', () {
      expect(defaultTitle('account', 'A  caption\non two lines', 'X'), 'account — A caption on two lines');
      expect(defaultTitle('account', 'a' * 100, 'X'), 'account — ${'a' * 60}…');
      expect(defaultTitle(null, null, 'X'), 'X');
    });
  });

  group('collections', () {
    test('create, rename: the folder follows and the files are moved', () async {
      final c = service.createCollection(' Musique ');
      expect((c.name, c.folder), ('Musique', 'Musique'));
      final item = await add(reel, c);
      finish(item.id, sourceId: 'DeMht9wtI1-');
      await service.ingest();

      await service.renameCollection(c.id, 'Danse');
      final after = service.read();
      expect(after.collection(c.id)!.folder, 'Danse');
      expect(after.item(item.id)!.mediaPath, '/media/Mixtape/Danse/instagram-DeMht9wtI1-.mp4');
      expect(media.files, {'/media/Mixtape/Danse/instagram-DeMht9wtI1-.mp4'});
    });

    test('two collections with the same name have separate folders', () {
      final a = service.createCollection('Zik');
      final b = service.createCollection('zik');
      expect(a.folder, isNot(equalsIgnoringCase(b.folder)));
    });

    test('empty name refused', () {
      expect(() => service.createCollection('   '), throwsArgumentError);
    });

    test('delete by moving: the videos change collection', () async {
      final a = service.createCollection('A');
      final b = service.createCollection('B');
      final item = await add(reel, a);
      finish(item.id, sourceId: 'DeMht9wtI1-', folder: 'A');
      await service.ingest();

      await service.deleteCollection(a.id, moveTo: b.id);
      final after = service.read();
      expect(after.collection(a.id), isNull);
      expect(after.item(item.id)!.collectionId, b.id);
      expect(media.files.single, startsWith('/media/Mixtape/B/'));
    });

    test('delete without moving: files and thumbnails deleted', () async {
      final a = service.createCollection('A');
      final item = await add(reel, a);
      finish(item.id, sourceId: 'DeMht9wtI1-', folder: 'A');
      await service.ingest();
      final thumb = service.read().item(item.id)!.thumbPath!;

      await service.deleteCollection(a.id);
      expect(service.read().items, isEmpty);
      expect(media.files, isEmpty);
      expect(File(thumb).existsSync(), isFalse);
    });
  });

  test('cover: the chosen video is kept, and survives a rename', () async {
    final c = service.createCollection('Musique');
    final first = await add(reel, c);
    await add(tiktok, c);
    expect(service.read().collection(c.id)!.coverItemId, isNull);

    service.setCover(first.id);
    expect(service.read().collection(c.id)!.coverItemId, first.id);
    await service.renameCollection(c.id, 'Danse');
    expect(service.read().collection(c.id)!.coverItemId, first.id);

    service.setCover('inconnue');
    expect(service.read().collection(c.id)!.coverItemId, first.id);
  });

  group('chosen images', () {
    /// What the photo picker writes at the given location.
    String picked(String owner) {
      final path = service.imageTarget(owner);
      File(path).writeAsStringSync('jpeg');
      return path;
    }

    test('audio gets an image; changing it erases the old one, removing it restores the thumbnail', () async {
      final c = service.createCollection('Musique');
      final item = await add(tiktok, c, audioOnly: true);
      finish(item.id, source: 'tiktok', sourceId: '7300');
      await service.ingest();
      final thumb = service.read().item(item.id)!.thumbPath!;

      final first = picked(item.id);
      expect(first, startsWith(store.thumbsDir.path));
      expect(service.setItemImage(item.id, first), isTrue);
      expect(service.read().item(item.id)!.picture, first);

      final second = picked(item.id);
      expect(second, isNot(first));
      service.setItemImage(item.id, second);
      expect(File(first).existsSync(), isFalse);
      expect(service.read().item(item.id)!.picture, second);

      service.setItemImage(item.id, null);
      expect(File(second).existsSync(), isFalse);
      final back = service.read().item(item.id)!;
      expect((back.imagePath, back.picture), (null, thumb));
      expect(File(thumb).existsSync(), isTrue);
    });

    test('media item gone: the new image is erased', () {
      final path = picked('inconnu');
      expect(service.setItemImage('inconnu', path), isFalse);
      expect(File(path).existsSync(), isFalse);
    });

    test('the image survives a retry and goes with the media item', () async {
      final c = service.createCollection('Musique');
      final item = await add(tiktok, c, audioOnly: true);
      final image = picked(item.id);
      service.setItemImage(item.id, image);
      fail(item.id, 'network');
      await service.ingest();
      await service.retryItem(item.id);
      expect(service.read().item(item.id)!.imagePath, image);

      await service.deleteItem(item.id);
      expect(File(image).existsSync(), isFalse);
    });

    test('the collection image: cover, and image for audio without one', () async {
      final c = service.createCollection('Musique');
      final bare = await add(tiktok, c, audioOnly: true);
      final video = await add(reel, c);
      finish(video.id, sourceId: 'DeMht9wtI1-');
      await service.ingest();
      service.setCover(video.id);
      var library = service.read();
      final videoThumb = library.item(video.id)!.thumbPath;
      expect(library.coverOf(c.id), videoThumb);
      expect(library.pictureOf(library.item(bare.id)!), isNull);

      // Once set, it becomes the cover instead of the chosen video.
      final image = picked(c.id);
      expect(service.setCollectionImage(c.id, image), isTrue);
      library = service.read();
      expect(library.collection(c.id)!.coverItemId, isNull);
      expect(library.coverOf(c.id), image);
      expect(library.pictureOf(library.item(bare.id)!), image);
      expect(library.pictureOf(library.item(video.id)!), videoThumb);

      // A video chosen as cover afterwards takes precedence.
      service.setCover(video.id);
      expect(service.read().coverOf(c.id), videoThumb);

      // Removed: the file is erased, audio items go back to their note.
      service.setCollectionImage(c.id, null);
      library = service.read();
      expect(File(image).existsSync(), isFalse);
      expect(library.pictureOf(library.item(bare.id)!), isNull);
    });

    test('with no image or choice, the cover is the latest media item image', () async {
      final c = service.createCollection('Musique');
      final a = await add(tiktok, c, audioOnly: true);
      await add(reel, c, audioOnly: true);
      expect(service.read().coverOf(c.id), isNull);
      final image = picked(a.id);
      service.setItemImage(a.id, image);
      expect(service.read().coverOf(c.id), image);
    });

    test('deleting the collection erases its image', () async {
      final c = service.createCollection('Musique');
      final image = picked(c.id);
      service.setCollectionImage(c.id, image);
      await service.deleteCollection(c.id);
      expect(File(image).existsSync(), isFalse);
    });

    test('images read back from disk; an old library has none', () {
      final c = Collection.fromJson({'id': 'a', 'name': 'Zik'});
      expect(c.imagePath, isNull);
      final withImage = c.copyWith(imagePath: '/x/c.jpg', coverItemId: 'v');
      expect(Collection.fromJson(withImage.toJson()).imagePath, '/x/c.jpg');
      expect(withImage.copyWith(clearImage: true, clearCover: true).imagePath, isNull);
      expect(withImage.copyWith(clearCover: true).coverItemId, isNull);

      final item = Item.fromJson({'id': 'i', 'collection_id': 'a', 'status': 'ready', 'thumb_path': '/x/t.jpg'});
      expect((item.imagePath, item.picture), (null, '/x/t.jpg'));
      final chosen = Item.fromJson(item.copyWith(imagePath: '/x/i.jpg').toJson());
      expect(chosen.picture, '/x/i.jpg');
      expect(chosen.copyWith(clearMedia: true).imagePath, '/x/i.jpg');
    });
  });

  test('resume: the last video played is kept per collection', () {
    expect(store.lastItems, isEmpty);
    store.setLastItem('c1', 'a', private: false);
    store.setLastItem('c2', 'b', private: false);
    store.setLastItem('c1', 'c', private: false);
    expect(store.lastItems, {'c1': 'c', 'c2': 'b'});
    expect(store.lastCollectionOf(private: false), 'c1');
    // The other settings are not overwritten.
    store.wifiOnly = true;
    expect(store.lastItems, {'c1': 'c', 'c2': 'b'});
  });

  test('player controls: hidden after three seconds unless another delay is chosen', () {
    expect(store.controlsHideSeconds, 3);
    store.controlsHideSeconds = 10;
    expect(store.controlsHideSeconds, 10);
    store.controlsHideSeconds = 0; // never
    expect(store.controlsHideSeconds, 0);
    // A value that is not offered falls back to the default.
    store.controlsHideSeconds = 7;
    expect(store.controlsHideSeconds, 3);
  });

  group('adding', () {
    test('an added link is queued and its download scheduled', () async {
      final c = service.createCollection('Musique');
      final item = await add(tiktok, c, audioOnly: true);
      expect((item.status, item.source, item.audioOnly), (ItemStatus.queued, 'tiktok', true));
      expect(downloader.enqueued.single, {
        'id': item.id,
        'url': tiktok,
        'audioOnly': true,
        'folder': 'Musique',
        'wifiOnly': false,
        'hidden': false,
        'private': false,
      });
    });

    test('the Wi-Fi only setting is passed on', () async {
      store.wifiOnly = true;
      await add(tiktok, service.createCollection('Musique'));
      expect(downloader.enqueued.single['wifiOnly'], isTrue);
    });

    test('immediate refusals', () async {
      final c = service.createCollection('Musique');
      expect(await service.addLink('http://localhost/x', c.id), AddOutcome.refused);
      expect(await service.addLink(reel, 'inconnue'), AddOutcome.noCollection);
      expect(service.read().items, isEmpty);
      expect(downloader.enqueued, isEmpty);
    });

    test('Play flavor: YouTube refused', () async {
      final play = LibraryService(store: store, downloader: downloader, media: media, blockYoutube: true);
      final c = play.createCollection('Musique');
      expect(await play.addLink('https://youtu.be/abc', c.id), AddOutcome.youtubeBlocked);
      expect(await play.addLink(tiktok, c.id), AddOutcome.added);
    });

    test('Instagram duplicate caught at share time, unless in another form', () async {
      final c = service.createCollection('Musique');
      await add(reel, c);
      expect(await service.addLink('https://instagram.com/p/DeMht9wtI1-', c.id), AddOutcome.duplicate);
      expect(await service.addLink(reel, c.id, audioOnly: true), AddOutcome.added);
      expect(await service.addLink(reel, service.createCollection('Autre').id), AddOutcome.added);
      expect(downloader.enqueued, hasLength(3));
    });

    test('the collection used moves to the top', () async {
      final a = service.createCollection('A');
      final b = service.createCollection('B');
      expect(service.read().recentCollections.first.id, b.id);
      await add(reel, a);
      expect(service.read().recentCollections.first.id, a.id);
    });
  });

  group('picking up downloads', () {
    test('success: the video is ready, the job folder is removed', () async {
      final c = service.createCollection('Musique');
      final item = await add(tiktok, c);
      finish(item.id, source: 'tiktok', sourceId: '7300', title: 'A real title');

      final report = await service.ingest();
      final ready = service.read().item(item.id)!;
      expect(report.changed, isTrue);
      expect((ready.status, ready.source, ready.sourceId), (ItemStatus.ready, 'tiktok', '7300'));
      expect(ready.title, 'account — A real title');
      expect((ready.durationS, ready.sizeBytes), (12.5, 4200));
      expect(ready.mediaPath, '/media/Mixtape/Musique/tiktok-7300.mp4');
      expect(File(ready.thumbPath!).existsSync(), isTrue);
      expect(store.jobIds(), isEmpty);
      expect(service.read().usedBytes, 4200);
    });

    test('no title from the site: account and caption', () async {
      final item = await add(reel, service.createCollection('Musique'));
      finish(item.id, sourceId: 'DeMht9wtI1-');
      await service.ingest();
      expect(service.read().item(item.id)!.title, 'account — A caption');
    });

    test('failure: reason saved, then retry restarts', () async {
      final item = await add(tiktok, service.createCollection('Musique'));
      fail(item.id, 'blocked');
      await service.ingest();
      final failed = service.read().item(item.id)!;
      expect((failed.status, failed.errorCode), (ItemStatus.failed, 'blocked'));

      await service.retryItem(item.id);
      final retried = service.read().item(item.id)!;
      expect(retried.status, ItemStatus.queued);
      expect(retried.errorCode, isNull);
      expect(downloader.enqueued, hasLength(2));
    });

    test('duplicate found after download: file and entry removed', () async {
      final c = service.createCollection('Musique');
      final first = await add(tiktok, c);
      finish(first.id, source: 'tiktok', sourceId: '7300');
      await service.ingest();

      final second = await add('https://www.tiktok.com/@compte/video/7300', c);
      finish(second.id, source: 'tiktok', sourceId: '7300b');
      // Same video: Android stored the second file under another name.
      final result = File('${store.jobsDir.path}/${second.id}/result.json');
      result.writeAsStringSync(result.readAsStringSync().replaceAll('"7300b"', '"7300"'));

      final report = await service.ingest();
      expect(report.duplicates, 1);
      expect(service.read().items.map((i) => i.id), [first.id]);
      expect(media.files, {'/media/Mixtape/Musique/tiktok-7300.mp4'});
    });

    test('video deleted during the download: the job is cancelled, the file discarded', () async {
      final item = await add(tiktok, service.createCollection('Musique'));
      await service.deleteItem(item.id);
      expect(downloader.cancelled, [item.id]);

      finish(item.id, source: 'tiktok', sourceId: '7300'); // the job finished anyway
      await service.ingest();
      expect(service.read().items, isEmpty);
      expect(media.files, isEmpty);
      expect(store.thumbsDir.listSync(), isEmpty);
    });

    test('collection renamed during the download: the file ends up in the right folder', () async {
      final c = service.createCollection('Musique');
      final item = await add(tiktok, c);
      await service.renameCollection(c.id, 'Danse');
      finish(item.id, source: 'tiktok', sourceId: '7300', folder: 'Musique');
      await service.ingest();
      expect(service.read().item(item.id)!.mediaPath, '/media/Mixtape/Danse/tiktok-7300.mp4');
    });

    test('video moved during the download', () async {
      final a = service.createCollection('A');
      final b = service.createCollection('B');
      final item = await add(tiktok, a);
      expect(await service.moveItem(item.id, b.id), isTrue);
      finish(item.id, source: 'tiktok', sourceId: '7300', folder: 'A');
      await service.ingest();
      expect(service.read().item(item.id)!.mediaPath, '/media/Mixtape/B/tiktok-7300.mp4');
    });

    test('custom title kept, then cleared: back to the downloaded title', () async {
      final item = await add(tiktok, service.createCollection('Musique'));
      service.renameItem(item.id, 'Mon titre');
      finish(item.id, source: 'tiktok', sourceId: '7300', title: 'Site title');
      await service.ingest();
      expect(service.read().item(item.id)!.title, 'Mon titre');
      service.renameItem(item.id, '  ');
      expect(service.read().item(item.id)!.title, 'account — Site title');
    });

    test('lost job: rescheduled; live job: left alone', () async {
      final c = service.createCollection('Musique');
      final lost = await add(tiktok, c);
      final alive = await add(reel, c);
      downloader.scheduled.remove(lost.id); // the system forgot it
      downloader.enqueued.clear();

      await service.ingest();
      expect(downloader.enqueued.map((e) => e['id']), [lost.id]);
      expect(downloader.scheduled, containsAll([lost.id, alive.id]));
    });

    test('file deleted by hand: the video fails as "file gone"', () async {
      final item = await add(tiktok, service.createCollection('Musique'));
      finish(item.id, source: 'tiktok', sourceId: '7300');
      await service.ingest();
      media.files.clear();

      await service.ingest();
      final missing = service.read().item(item.id)!;
      expect((missing.status, missing.errorCode), (ItemStatus.failed, 'missing'));
      await service.retryItem(item.id);
      expect(service.read().item(item.id)!.mediaPath, isNull);
    });

    test('progress read from the job folder', () async {
      final item = await add(tiktok, service.createCollection('Musique'));
      Directory('${store.jobsDir.path}/${item.id}').createSync(recursive: true);
      File('${store.jobsDir.path}/${item.id}/state.json')
          .writeAsStringSync(jsonEncode({'phase': 'downloading', 'progress': 0.4}));
      final running = service.read().item(item.id)!;
      expect((running.status, running.progress), (ItemStatus.downloading, 0.4));
    });
  });

  group('moving', () {
    test('refused if the video is already in the target collection', () async {
      final a = service.createCollection('A');
      final b = service.createCollection('B');
      final inA = await add(reel, a);
      await add(reel, b);
      expect(await service.moveItem(inA.id, b.id), isFalse);
      expect(service.read().item(inA.id)!.collectionId, a.id);
    });

    test('failed file move: the old location is kept', () async {
      final a = service.createCollection('A');
      final b = service.createCollection('B');
      final item = await add(reel, a);
      finish(item.id, sourceId: 'DeMht9wtI1-', folder: 'A');
      await service.ingest();
      media.failMoves = true;
      expect(await service.moveItem(item.id, b.id), isTrue);
      final moved = service.read().item(item.id)!;
      expect((moved.collectionId, moved.mediaPath), (b.id, '/media/Mixtape/A/instagram-DeMht9wtI1-.mp4'));
    });
  });

  group('hiding media', () {
    test('the files go into the hidden folder, then come back out', () async {
      final c = service.createCollection('Musique');
      final item = await add(tiktok, c);
      finish(item.id, source: 'tiktok', sourceId: '7300');
      await service.ingest();

      expect(await service.setHideMedia(true), 0);
      expect(store.hideMedia, isTrue);
      expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/Musique/tiktok-7300.mp4');
      expect(media.files, {'/media/.Mixtape/Musique/tiktok-7300.mp4'});
      // The file has moved: it is not taken as gone.
      await service.ingest();
      expect(service.read().item(item.id)!.isReady, isTrue);

      // Renaming the collection keeps the file hidden.
      await service.renameCollection(c.id, 'Danse');
      expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/Danse/tiktok-7300.mp4');

      expect(await service.setHideMedia(false), 0);
      expect(service.read().item(item.id)!.mediaPath, '/media/Mixtape/Danse/tiktok-7300.mp4');
    });

    test('files that can\'t be moved are counted and stay where they are', () async {
      final item = await add(tiktok, service.createCollection('Musique'));
      finish(item.id, source: 'tiktok', sourceId: '7300');
      await service.ingest();
      media.failMoves = true;
      expect(await service.setHideMedia(true), 1);
      expect(service.read().item(item.id)!.mediaPath, '/media/Mixtape/Musique/tiktok-7300.mp4');
    });

    test('a new download is requested hidden', () async {
      store.hideMedia = true;
      await add(tiktok, service.createCollection('Musique'));
      expect(downloader.enqueued.single['hidden'], isTrue);
    });

    test('setting changed during a download: the file is stored on the right side', () async {
      final item = await add(tiktok, service.createCollection('Musique'));
      store.hideMedia = true;
      finish(item.id, source: 'tiktok', sourceId: '7300'); // downloaded visible
      await service.ingest();
      expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/Musique/tiktok-7300.mp4');
    });

    test('interrupted storing: finished at the next opening', () async {
      final item = await add(tiktok, service.createCollection('Musique'));
      finish(item.id, source: 'tiktok', sourceId: '7300');
      await service.ingest();
      store.hideMedia = true; // setting saved, app closed before the move

      final reopened = LibraryService(
        store: store,
        downloader: downloader,
        media: media,
        exists: (path) => media.files.contains(path),
      );
      await reopened.ingest();
      final moved = reopened.read().item(item.id)!;
      expect((moved.isReady, moved.mediaPath), (true, '/media/.Mixtape/Musique/tiktok-7300.mp4'));
    });
  });

  group('storage on disk', () {
    test('two engines write without stepping on each other', () async {
      final other = LibraryService(
        store: LibraryStore(root, clock: () => now++),
        downloader: downloader,
        media: media,
      );
      final c = service.createCollection('Musique');
      for (var i = 0; i < 20; i++) {
        await (i.isEven ? service : other).addLink('https://example.com/v/$i', c.id);
      }
      expect(service.read().items, hasLength(20));
      expect(other.read().items, hasLength(20));
    });

    test('abandoned lock: broken after ten seconds', () {
      final lock = File('${root.path}/library/.lock')..createSync();
      lock.setLastModifiedSync(DateTime.now().subtract(const Duration(seconds: 30)));
      expect(service.createCollection('Musique').name, 'Musique');
    });

    test('damaged file ignored', () {
      service.createCollection('Musique');
      File('${root.path}/library/collections/broken.json').writeAsStringSync('{not json');
      File('${root.path}/library/items/empty.json').writeAsStringSync('{}');
      final library = service.read();
      expect(library.collections, hasLength(1));
      expect(library.items, isEmpty);
    });
  });

  test('download series: rank, total and progress of the running one', () {
    Item item(String id, String status, [double? progress]) =>
        Item(id: id, collectionId: 'c', sourceUrl: '', status: status, progress: progress);
    final batch = DownloadBatch();
    expect(batch.update([item('a', ItemStatus.ready)]), isNull);

    var status = batch.update([
      item('a', ItemStatus.downloading, 0.4),
      item('b', ItemStatus.queued),
    ])!;
    expect((status.rank, status.total, status.progress), (1, 2, 0.4));

    // "a" finished, "c" was added: the series grows, the rank moves on.
    status = batch.update([
      item('a', ItemStatus.ready),
      item('b', ItemStatus.queued),
      item('c', ItemStatus.queued),
    ])!;
    expect((status.rank, status.total, status.progress), (2, 3, null));

    status = batch.update([item('b', ItemStatus.failed), item('c', ItemStatus.downloading, 0.9)])!;
    expect((status.rank, status.total, status.progress), (3, 3, 0.9));

    // Nothing left waiting: the next series starts again from 1.
    expect(batch.update([item('c', ItemStatus.ready)]), isNull);
    status = batch.update([item('d', ItemStatus.queued)])!;
    expect((status.rank, status.total), (1, 1));
  });

  test('play queue: only ready videos, starting from the one tapped', () {
    Item item(String id, String status) => Item(id: id, collectionId: 'c', sourceUrl: '', status: status);
    final queue = buildQueue([
      item('a', ItemStatus.ready),
      item('b', ItemStatus.failed),
      item('c', ItemStatus.ready),
    ], startId: 'c');
    expect(queue.items.map((i) => i.id), ['a', 'c']);
    expect(queue.startIndex, 1);
    expect(buildQueue(const []).isEmpty, isTrue);
  });

  group('hidden side: model', () {
    test('a library without the private field reads as public', () {
      final c = Collection.fromJson({'id': 'a', 'name': 'Zik'});
      expect(c.isPrivate, isFalse);
      expect(Collection.fromJson(c.copyWith(isPrivate: true).toJson()).isPrivate, isTrue);
    });

    test('each side only sees its collections and their videos', () async {
      final a = service.createCollection('Zik');
      final b = service.createCollection('Secret');
      final ia = await add(reel, a);
      final ib = await add(tiktok, b);
      store.putCollection(service.read().collection(b.id)!.copyWith(isPrivate: true));
      final library = service.read();
      expect(library.face(private: false).collections.map((c) => c.id), [a.id]);
      expect(library.face(private: false).items.map((i) => i.id), [ia.id]);
      expect(library.face(private: true).items.map((i) => i.id), [ib.id]);
      expect(library.isPrivateItem(ib.id), isTrue);
      expect(library.isPrivateItem('inconnue'), isFalse);
    });

    test('a shortcut to a hidden collection no longer points to anything', () {
      final b = service.createCollection('Secret');
      store.putCollection(b.copyWith(isPrivate: true));
      expect(service.read().shareTarget(b.id), isNull);
      expect(service.read().shareTarget(null), isNull);
      final open = service.createCollection('Zik');
      expect(service.read().shareTarget(open.id)?.id, open.id);
    });

    test('resume is recorded per side', () {
      store.setLastItem('a', 'i1', private: false);
      store.setLastItem('b', 'i2', private: true);
      expect(store.lastCollectionOf(private: false), 'a');
      expect(store.lastCollectionOf(private: true), 'b');
      expect(store.lastItems, {'a': 'i1', 'b': 'i2'});
    });

    test('the message after a share doesn\'t name a hidden collection', () {
      final b = service.createCollection('Secret').copyWith(isPrivate: true);
      expect(addedMessage(AddOutcome.added, b), 'Ajouté à la face B');
      expect(addedMessage(AddOutcome.duplicate, b), 'Déjà dans la face B');
      expect(addedMessage(AddOutcome.added, service.createCollection('Zik')), 'Ajouté à Zik');
    });
  });

  group('hidden side: files', () {
    test('moving to the hidden side hides the files, moving out republishes them', () async {
      final c = service.createCollection('Musique');
      final item = await add(tiktok, c);
      finish(item.id, source: 'tiktok', sourceId: '7300');
      await service.ingest();

      expect(await service.setPrivate(c.id, true), 0);
      expect(service.read().collection(c.id)!.isPrivate, isTrue);
      expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/Musique/tiktok-7300.mp4');
      await service.ingest(); // not taken as gone, not brought back out by the catch-up
      expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/Musique/tiktok-7300.mp4');
      expect(service.read().item(item.id)!.isReady, isTrue);

      expect(await service.setPrivate(c.id, false), 0);
      expect(service.read().item(item.id)!.mediaPath, '/media/Mixtape/Musique/tiktok-7300.mp4');
    });

    test('unchecking "Hide media" doesn\'t bring a hidden collection back out', () async {
      final c = service.createCollection('Musique');
      final item = await add(tiktok, c);
      finish(item.id, source: 'tiktok', sourceId: '7300');
      await service.ingest();
      await service.setHideMedia(true);
      await service.setPrivate(c.id, true);
      expect(await service.setHideMedia(false), 0);
      expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/Musique/tiktok-7300.mp4');
    });

    test('a download to a hidden collection is requested hidden and private', () async {
      final c = service.createCollection('Secret', private: true);
      await add(reel, c);
      expect(downloader.enqueued.last['hidden'], isTrue);
      expect(downloader.enqueued.last['private'], isTrue);
      await add(tiktok, service.createCollection('Zik'));
      expect(downloader.enqueued.last['hidden'], isFalse);
      expect(downloader.enqueued.last['private'], isFalse);
    });

    test('a file that arrived visible in a collection since made hidden is hidden when stored', () async {
      final c = service.createCollection('Musique');
      final item = await add(tiktok, c);
      await service.setPrivate(c.id, true);
      finish(item.id, source: 'tiktok', sourceId: '7300'); // written with hidden: false
      await service.ingest();
      expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/Musique/tiktok-7300.mp4');
    });

    test('moving a video from one side to the other changes its folder', () async {
      final a = service.createCollection('A');
      final b = service.createCollection('B', private: true);
      final item = await add(reel, a);
      finish(item.id, folder: 'A', source: 'instagram', sourceId: 'DeMht9wtI1-');
      await service.ingest();
      expect(await service.moveItem(item.id, b.id), isTrue);
      expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/B/instagram-DeMht9wtI1-.mp4');
    });

    test('a refused move is counted, and retried at the next launch', () async {
      final c = service.createCollection('Musique');
      final item = await add(tiktok, c);
      finish(item.id, source: 'tiktok', sourceId: '7300');
      await service.ingest();
      media.failMoves = true;
      expect(await service.setPrivate(c.id, true), 1);
      expect(service.read().collection(c.id)!.isPrivate, isTrue);

      media.failMoves = false;
      final next = LibraryService(
        store: store,
        downloader: downloader,
        media: media,
        exists: (path) => media.files.contains(path),
      );
      await next.ingest();
      expect(next.read().item(item.id)!.mediaPath, '/media/.Mixtape/Musique/tiktok-7300.mp4');
    });
  });

  group('hidden side: leaving during an Android window', () {
    // The media access request can open the full-screen picker;
    // the delete request is only a dialog.
    const full = SystemWindowKind.fullScreen;
    const dialog = SystemWindowKind.dialog;
    late int closed;
    late bool resumed;
    late FaceBGuard guard;

    setUp(() {
      closed = 0;
      resumed = false;
      guard = FaceBGuard(close: () => closed++, resumed: () => resumed, settle: () async {});
    });

    test('no window: closed right away, nothing is replayed', () async {
      expect(guard.mayClose(), isTrue);
      await guard.during(full, ()async {});
      await pumpEventQueue();
      expect(closed, 0);
    });

    test('possible full screen, left, not back at the end: closed', () async {
      final window = Completer<void>();
      final during = guard.during(full, ()=> window.future);
      expect(guard.mayClose(), isFalse);
      expect(closed, 0);
      window.complete();
      await during;
      await pumpEventQueue();
      expect(closed, 1);
    });

    test('possible full screen, left, back at the end: stays open', () async {
      final window = Completer<void>();
      final during = guard.during(full, ()=> window.future);
      expect(guard.mayClose(), isFalse);
      resumed = true;
      window.complete();
      await during;
      await pumpEventQueue();
      expect(closed, 0);
    });

    test('no leaving during the window: nothing happens at the end', () async {
      await guard.during(full, ()async {});
      await pumpEventQueue();
      expect(closed, 0);
    });

    test('the return is read after the delay: the answer arrives just before the return', () async {
      final settle = Completer<void>();
      guard = FaceBGuard(close: () => closed++, resumed: () => resumed, settle: () => settle.future);
      final window = Completer<void>();
      final during = guard.during(full, ()=> window.future);
      guard.mayClose();
      window.complete();
      await during;
      await pumpEventQueue();
      resumed = true;
      settle.complete();
      await pumpEventQueue();
      expect(closed, 0);
    });

    test('nested windows: decided once, at the end of the last one', () async {
      final outer = Completer<void>();
      final inner = Completer<void>();
      final first = guard.during(full, ()=> outer.future);
      final second = guard.during(full, ()=> inner.future);
      expect(guard.mayClose(), isFalse);
      inner.complete();
      await second;
      await pumpEventQueue();
      expect(closed, 0);
      outer.complete();
      await first;
      await pumpEventQueue();
      expect(closed, 1);
      await guard.during(full, ()async {});
      await pumpEventQueue();
      expect(closed, 1);
    });

    test('a window reopened during the delay: decided at the end of that one', () async {
      final settle = Completer<void>();
      guard = FaceBGuard(close: () => closed++, resumed: () => resumed, settle: () => settle.future);
      final window = Completer<void>();
      final during = guard.during(full, ()=> window.future);
      guard.mayClose();
      window.complete();
      await during;
      final again = Completer<void>();
      final next = guard.during(full, ()=> again.future);
      settle.complete();
      await pumpEventQueue();
      expect(closed, 0);
      again.complete();
      await next;
      await pumpEventQueue();
      expect(closed, 1);
    });

    test('app closed: closed even with a window open, and not a second time at the end', () async {
      final window = Completer<void>();
      final during = guard.during(full, ()=> window.future);
      expect(guard.mayClose(), isFalse);
      guard.detach();
      expect(closed, 1);
      window.complete();
      await during;
      await pumpEventQueue();
      expect(closed, 1);
    });

    test('app closed with no window: closed', () {
      guard.detach();
      expect(closed, 1);
    });

    group('dialog', () {
      // The delay never ends: a dialog doesn't wait for it.
      setUp(() {
        guard = FaceBGuard(
          close: () => closed++,
          resumed: () => resumed,
          settle: () => Completer<void>().future,
        );
      });

      test('left, back at the end: closed anyway, before the caller continues', () async {
        final window = Completer<void>();
        final during = guard.during(dialog, () => window.future);
        expect(guard.mayClose(), isFalse);
        expect(closed, 0);
        resumed = true;
        window.complete();
        await during;
        // Closed before the caller decides on its message.
        expect(closed, 1);
        await pumpEventQueue();
        expect(closed, 1);
      });

      test('left, not back at the end: closed with no delay', () async {
        final window = Completer<void>();
        final during = guard.during(dialog, () => window.future);
        expect(guard.mayClose(), isFalse);
        window.complete();
        await during;
        expect(closed, 1);
      });

      test('no leaving: stays open', () async {
        resumed = true;
        await guard.during(dialog, () async {});
        await pumpEventQueue();
        resumed = false;
        await guard.during(dialog, () async {});
        await pumpEventQueue();
        expect(closed, 0);
      });

      test('inside a full-screen window, left during the dialog: closed at the end of the last one', () async {
        resumed = true;
        final outer = Completer<void>();
        final inner = Completer<void>();
        final first = guard.during(full, () => outer.future);
        final second = guard.during(dialog, () => inner.future);
        expect(guard.mayClose(), isFalse);
        inner.complete();
        await second;
        await pumpEventQueue();
        expect(closed, 0);
        outer.complete();
        await first;
        expect(closed, 1);
      });

      test('left during the full-screen window, not during the dialog: forgiven on return', () async {
        guard = FaceBGuard(close: () => closed++, resumed: () => resumed, settle: () async {});
        final outer = Completer<void>();
        final first = guard.during(full, () => outer.future);
        expect(guard.mayClose(), isFalse);
        await guard.during(dialog, () async {});
        resumed = true;
        outer.complete();
        await first;
        await pumpEventQueue();
        expect(closed, 0);
      });

      test('app closed during the dialog: closed only once', () async {
        final window = Completer<void>();
        final during = guard.during(dialog, () => window.future);
        expect(guard.mayClose(), isFalse);
        guard.detach();
        expect(closed, 1);
        window.complete();
        await during;
        await pumpEventQueue();
        expect(closed, 1);
      });
    });

    group('curtain: a close is pending', () {
      test('nothing pending without leaving during a window', () async {
        expect(guard.pending, isFalse);
        await guard.settled;
        final window = Completer<void>();
        final during = guard.during(dialog, () => window.future);
        expect(guard.pending, isFalse);
        window.complete();
        await during;
        expect(guard.pending, isFalse);
      });

      test('dialog: pending until the close, at the end of the window', () async {
        final window = Completer<void>();
        final during = guard.during(dialog, () => window.future);
        guard.mayClose();
        expect(guard.pending, isTrue);
        var settled = false;
        unawaited(guard.settled.then((_) => settled = true));
        await pumpEventQueue();
        expect(settled, isFalse);
        window.complete();
        await during;
        expect(guard.pending, isFalse);
        await pumpEventQueue();
        expect(settled, isTrue);
        expect(closed, 1);
      });

      test('forgiven full screen: pending until the end of the delay', () async {
        final settle = Completer<void>();
        guard = FaceBGuard(close: () => closed++, resumed: () => resumed, settle: () => settle.future);
        final window = Completer<void>();
        final during = guard.during(full, () => window.future);
        guard.mayClose();
        var settled = false;
        unawaited(guard.settled.then((_) => settled = true));
        resumed = true;
        window.complete();
        await during;
        await pumpEventQueue();
        expect(guard.pending, isTrue);
        expect(settled, isFalse);
        settle.complete();
        await pumpEventQueue();
        expect(guard.pending, isFalse);
        expect(settled, isTrue);
        expect(closed, 0);
      });

      test('app closed: nothing pending any more', () async {
        final window = Completer<void>();
        unawaited(guard.during(full, () => window.future));
        guard.mayClose();
        var settled = false;
        unawaited(guard.settled.then((_) => settled = true));
        guard.detach();
        expect(guard.pending, isFalse);
        await pumpEventQueue();
        expect(settled, isTrue);
        window.complete();
      });
    });
  });
}
