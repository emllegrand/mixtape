import 'dart:io';

import 'package:mixtape/core/library_service.dart';
import 'package:mixtape/core/library_store.dart';
import 'package:mixtape/core/links.dart';
import 'package:mixtape/core/mixtape_share.dart';
import 'package:mixtape/core/models.dart';
import 'package:test/test.dart';

class _Downloader implements Downloader {
  final urls = <String>[];

  @override
  Future<void> enqueue({
    required String id,
    required String url,
    required bool audioOnly,
    required String folder,
    required String collectionId,
    required bool wifiOnly,
    required bool hidden,
    required bool private,
  }) async =>
      urls.add(url);

  @override
  Future<void> cancel(String id) async {}

  @override
  Future<Set<String>> pending() async => {};
}

class _Media implements MediaFiles {
  @override
  Future<String?> move(
    String path, {
    required bool audioOnly,
    required String folder,
    required bool hidden,
  }) async =>
      path;

  @override
  Future<void> delete(String path) async {}
}

Item item(
  String url, {
  bool audioOnly = false,
  String status = ItemStatus.ready,
}) =>
    Item(
      id: url,
      collectionId: 'c',
      sourceUrl: url,
      status: status,
      audioOnly: audioOnly,
    );

const reel = 'https://www.instagram.com/reel/DeMht9wtI1-/?igsh=abc';
const tiktok = 'https://www.tiktok.com/@compte/video/7301234567890123456?_r=1&_t=xyz';
const youtube = 'https://www.youtube.com/watch?v=dQw4w9WgXcQ';

void main() {
  group('the sent message', () {
    test('the name, the count, the numbered links in order', () {
      final text = exportMixtape('Feel good', [item(reel), item(youtube, audioOnly: true)]);
      final lines = text.split('\n');
      expect(lines.first, 'Mixtape « Feel good » · 2 vidéos');
      expect(lines[2], '1. https://www.instagram.com/reel/DeMht9wtI1-/');
      expect(lines[3], '2. $youtube (son seul)');
    });

    test('audio only items', () {
      expect(exportMixtape('Radio', [item(youtube, audioOnly: true)]).split('\n').first,
          'Mixtape « Radio » · 1 son seul');
    });

    test('what identifies the sender\'s account is stripped from the links', () {
      expect(shareableUrl(reel), 'https://www.instagram.com/reel/DeMht9wtI1-/');
      expect(shareableUrl(tiktok), 'https://www.tiktok.com/@compte/video/7301234567890123456');
      expect(shareableUrl(youtube), youtube);
    });

    test('failures and videos without a link are not sent', () {
      final text = exportMixtape('Mix', [
        item(reel, status: ItemStatus.failed),
        item(''),
        item(youtube, status: ItemStatus.downloading),
      ]);
      expect(text, contains('· 1 vidéo'));
      expect(text, isNot(contains('instagram')));
    });

    test('nothing to send: empty message', () {
      expect(exportMixtape('Vide', [item(reel, status: ItemStatus.failed)]), '');
    });

    test('leftOut counts media items without an original link; they are not in the message', () {
      final phone = Item(
        id: 'phone',
        collectionId: 'c',
        source: 'local',
        sourceUrl: '',
        status: ItemStatus.ready,
        linked: true,
        mediaPath: '/storage/emulated/0/DCIM/a.mp4',
      );
      final copied = Item(
        id: 'copied',
        collectionId: 'c',
        source: 'local',
        sourceUrl: '',
        status: ItemStatus.ready,
        mediaPath: '/media/Mixtape/X/b.mp4',
      );
      final items = [item(reel), phone, copied, item(youtube, status: ItemStatus.failed)];
      expect(leftOut(items), 2);
      final text = exportMixtape('Mix', items);
      expect(text, contains('· 1 vidéo'));
      expect(text, isNot(contains('DCIM')));
      expect(leftOut([item(reel)]), 0);
      expect(leftOut(const []), 0);
    });
  });

  group('the received message', () {
    test('what was sent reads back identically', () {
      final text = exportMixtape('Feel good', [item(reel), item(youtube, audioOnly: true), item(tiktok)]);
      final mixtape = parseMixtape(text)!;
      expect(mixtape.name, 'Feel good');
      expect([for (final e in mixtape.entries) e.url], [
        'https://www.instagram.com/reel/DeMht9wtI1-/',
        youtube,
        'https://www.tiktok.com/@compte/video/7301234567890123456',
      ]);
      expect([for (final e in mixtape.entries) e.audioOnly], [false, true, false]);
      expect(isMixtapeMessage(text), isTrue);
    });

    test('a messaging app that altered the text: quotes, joined lines', () {
      final mixtape = parseMixtape('> Mixtape «Été» · 2 vidéos\n> 1. $youtube, 2. $reel.')!;
      expect(mixtape.name, 'Été');
      expect(mixtape.entries.length, 2);
      expect(mixtape.entries.last.url, reel);
    });

    test('a plain list of links, no name', () {
      final mixtape = parseMixtape('$youtube\n$reel')!;
      expect(mixtape.name, isNull);
      expect(mixtape.entries.length, 2);
      expect(isMixtapeMessage('$youtube\n$reel'), isFalse);
    });

    test('a repeated link counts once, a private link not at all', () {
      final mixtape = parseMixtape('$youtube\n$youtube\nhttp://192.168.1.2/video')!;
      expect(mixtape.entries.length, 1);
    });

    test('no link: nothing', () {
      expect(parseMixtape('Mixtape « Vide » · 0 vidéo'), isNull);
      expect(parseMixtape(null), isNull);
    });
  });

  group('importing', () {
    late Directory root;
    late LibraryStore store;
    late _Downloader downloader;

    LibraryService service({bool blockYoutube = false}) => LibraryService(
          store: store,
          downloader: downloader,
          media: _Media(),
          blockYoutube: blockYoutube,
          exists: (_) => true,
        );

    setUp(() {
      root = Directory.systemTemp.createTempSync('mixtape_share_test');
      // A frozen clock: the order must not depend on the time.
      store = LibraryStore(root, clock: () => 5000);
      downloader = _Downloader();
    });

    tearDown(() => root.deleteSync(recursive: true));

    final received = SharedMixtape(name: 'Feel good', entries: [
      for (var n = 0; n < 12; n++) SharedEntry('https://exemple.fr/video/$n', audioOnly: n == 3),
    ]);

    test('a collection with the received name, the videos in the message\'s order', () async {
      final result = (await service().importMixtape(received))!;
      expect(result.collection.name, 'Feel good');
      expect(result.added, 12);
      expect(result.message, 'Mixtape « Feel good » créée : 12 vidéos en téléchargement');
      final items = store.read().itemsOf(result.collection.id);
      expect([for (final i in items) i.sourceUrl], [for (final e in received.entries) e.url]);
      expect(items[3].audioOnly, isTrue);
      expect(downloader.urls.length, 12);
    });

    test('the name chosen on arrival wins; without a name, "Mixtape reçue"', () async {
      final named = (await service().importMixtape(received, name: 'À moi'))!;
      expect(named.collection.name, 'À moi');
      final unnamed = (await service().importMixtape(SharedMixtape(entries: received.entries)))!;
      expect(unnamed.collection.name, 'Mixtape reçue');
    });

    test('on the hidden side, the collection is created hidden and the message doesn\'t name it', () async {
      final result = (await service().importMixtape(received, private: true))!;
      expect(result.collection.isPrivate, isTrue);
      expect(result.message, isNot(contains('Feel good')));
    });

    test('Google Play flavor: YouTube is left out', () async {
      final mixed = SharedMixtape(name: 'Mix', entries: [
        const SharedEntry(youtube),
        const SharedEntry('https://exemple.fr/video/1'),
      ]);
      final result = (await service(blockYoutube: true).importMixtape(mixed))!;
      expect((result.added, result.skipped), (1, 1));
    });

    test('nothing addable: no empty collection is left behind', () async {
      final onlyYoutube = SharedMixtape(name: 'Mix', entries: [const SharedEntry(youtube)]);
      expect(await service(blockYoutube: true).importMixtape(onlyYoutube), isNull);
      expect(store.read().collections, isEmpty);
    });
  });
}
