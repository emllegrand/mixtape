import 'dart:io';

import 'package:mixtape/core/library_service.dart';
import 'package:mixtape/core/library_store.dart';
import 'package:mixtape/core/mixtape_share.dart';
import 'package:mixtape/core/models.dart';
import 'package:mixtape/l10n/strings.dart';
import 'package:test/test.dart';

const reel = 'https://www.instagram.com/reel/DeMht9wtI1-/';
const youtube = 'https://www.youtube.com/watch?v=dQw4w9WgXcQ';

Item item(String url, {bool audioOnly = false}) => Item(
      id: url,
      collectionId: 'c',
      sourceUrl: url,
      status: ItemStatus.ready,
      audioOnly: audioOnly,
    );

void main() {
  // The other tests assume French, the default language.
  tearDown(() => useLanguage('fr'));

  group('language', () {
    test('French if the phone is in French, English otherwise', () {
      useLanguage('fr');
      expect(tr.settings, 'Réglages');
      useLanguage('FR');
      expect(tr.settings, 'Réglages');
      for (final code in ['en', 'de', 'es', '']) {
        useLanguage(code);
        expect(tr.settings, 'Settings');
      }
    });

    test('numbers, sizes, failures in English', () {
      useLanguage('en');
      expect(tr.videos(1), '1 video');
      expect(tr.videos(3), '3 videos');
      expect(formatBytes(1024 * 1024 * 1024 * 3 ~/ 2), '1.5 GB');
      expect(formatBytes(412 * 1024 * 1024), '412 MB');
      expect(errorLabel('login'), 'Video only for signed-in accounts');
      expect(errorLabel('who knows what'), 'Download failed');
      useLanguage('fr');
      expect(formatBytes(1024 * 1024 * 1024 * 3 ~/ 2), '1,5 Go');
    });

    test('a hidden collection is not named, in English either', () {
      useLanguage('en');
      const secret = Collection(
          id: 'c', name: 'Secret', folder: 'Secret', createdAt: 0, updatedAt: 0, isPrivate: true);
      expect(addedMessage(AddOutcome.added, secret), 'Added to the hidden side');
      expect(const ImportedMixtape(secret, added: 2).message, isNot(contains('Secret')));
    });
  });

  test('adding from the phone: the bottom button and the months, in both languages', () {
    useLanguage('fr');
    expect(tr.addCount(videos: 1, sounds: 0), 'Ajouter 1 vidéo');
    expect(tr.addCount(videos: 3, sounds: 0), 'Ajouter 3 vidéos');
    expect(tr.addCount(videos: 0, sounds: 1), 'Ajouter 1 son');
    expect(tr.addCount(videos: 0, sounds: 2), 'Ajouter 2 sons');
    expect(tr.addCount(videos: 2, sounds: 3), 'Ajouter 5 médias');
    expect(tr.addToName('Feel good'), 'Ajouter à Feel good');
    expect(tr.monthOf(11), 'Novembre');
    expect(tr.monthOf(1, year: 2025), 'Janvier 2025');
    useLanguage('en');
    expect(tr.addCount(videos: 1, sounds: 0), 'Add 1 video');
    expect(tr.addCount(videos: 3, sounds: 0), 'Add 3 videos');
    expect(tr.addCount(videos: 0, sounds: 1), 'Add 1 sound');
    expect(tr.addCount(videos: 0, sounds: 2), 'Add 2 sounds');
    expect(tr.addCount(videos: 2, sounds: 3), 'Add 5 items');
    expect(tr.addToName('Feel good'), 'Add to Feel good');
    expect(tr.monthOf(11), 'November');
    expect(tr.monthOf(1, year: 2025), 'January 2025');
    expect((tr.addFromPhone, tr.recentFolder, tr.allFolders), ('Add from this phone', 'Recent', 'All folders'));
  });

  test('what a playlist contains: videos, audio only, or items if there are both', () {
    useLanguage('fr');
    expect(tr.mediaCount(videos: 6, sounds: 0), '6 vidéos');
    expect(tr.mediaCount(videos: 0, sounds: 4), '4 sons seuls');
    expect(tr.mediaCount(videos: 0, sounds: 1), '1 son seul');
    expect(tr.mediaCount(videos: 2, sounds: 3), '5 médias');
    expect(tr.mediaCount(videos: 0, sounds: 0), '0 vidéos');
    useLanguage('en');
    expect(tr.mediaCount(videos: 1, sounds: 0), '1 video');
    expect(tr.mediaCount(videos: 0, sounds: 4), '4 audio tracks');
    expect(tr.mediaCount(videos: 2, sounds: 3), '5 items');
  });

  test('the mini player at rest: resume a video, or start a playlist', () {
    useLanguage('fr');
    expect((tr.resumeNamed('Ky'), tr.playNamed('Music'), tr.playBadge), ('Reprendre · Ky', 'Lire · Music', 'LIRE'));
    useLanguage('en');
    expect((tr.resumeNamed('Ky'), tr.playNamed('Music'), tr.playBadge), ('Resume · Ky', 'Play · Music', 'PLAY'));
  });

  test('About: the version, when known, then the license', () {
    useLanguage('fr');
    expect(tr.aboutHint('1.0.0'), 'Version 1.0.0 · Logiciel libre, licence GPL-3');
    expect(tr.aboutHint(null), 'Logiciel libre, licence GPL-3');
    useLanguage('en');
    expect(tr.aboutHint('1.0.0'), 'Version 1.0.0 · Free software, GPL-3 license');
    expect(tr.versionLabel(null), 'Version unknown');
  });

  test('the language chosen in the settings is kept; anything else means "phone"', () {
    final root = Directory.systemTemp.createTempSync('mixtape_lang');
    addTearDown(() => root.deleteSync(recursive: true));
    final store = LibraryStore(root);
    expect(store.language, isNull);
    store.language = 'en';
    expect(LibraryStore(root).language, 'en');
    store.language = 'de';
    expect(store.language, isNull);
    store.language = null;
    expect(store.language, isNull);
  });

  group('a mixtape sent from one language to another', () {
    test('the message in English', () {
      useLanguage('en');
      final lines =
          exportMixtape('Feel good', [item(reel), item(youtube, audioOnly: true)]).split('\n');
      expect(lines.first, 'Mixtape “Feel good” · 2 videos');
      expect(lines[3], '2. $youtube (audio only)');
    });

    for (final (from, to) in [('en', 'fr'), ('fr', 'en')]) {
      test('written in $from, read in $to', () {
        useLanguage(from);
        final text = exportMixtape('Feel good', [item(reel), item(youtube, audioOnly: true)]);
        useLanguage(to);
        expect(isMixtapeMessage(text), isTrue);
        final mixtape = parseMixtape(text)!;
        expect(mixtape.name, 'Feel good');
        expect(mixtape.entries.map((e) => e.audioOnly), [false, true]);
      });
    }
  });
}
