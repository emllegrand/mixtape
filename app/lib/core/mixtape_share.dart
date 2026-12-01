/// A mixtape sent to someone: the list of a collection's links, in a message
/// that any messaging app can carry. Pure Dart.
///
/// No file travels: the recipient's Mixtape downloads each link again, in the
/// same order. Without the app, the message stays readable: it is just
/// links.
library;

import 'links.dart';
import 'models.dart';
import '../l10n/strings.dart';

class SharedEntry {
  const SharedEntry(this.url, {this.audioOnly = false});

  final String url;
  final bool audioOnly;
}

class SharedMixtape {
  const SharedMixtape({this.name, required this.entries});

  /// Name given by the sender, when the message has kept it.
  final String? name;
  final List<SharedEntry> entries;
}

// A message written by a Mixtape in French must be readable by a Mixtape in
// English, and the other way round: both forms are recognized.
final _header = RegExp(r'Mixtape\s*[«“]\s*(.+?)\s*[»”]');
const _soundMarks = ['son seul', 'audio only'];
final _url = RegExp(r'''https?://[^\s<>"']+''', caseSensitive: false);
final _trailing = RegExp(r'[.,;)]+$');

/// The videos of [items] that can be sent: those that have a link and whose
/// download has not failed (it would fail on arrival too).
List<Item> shareable(List<Item> items) => [
      for (final item in items)
        if (!item.isFailed && parseLink(item.sourceUrl) != null) item,
    ];

/// Ready media items of [items] that sending leaves out: without an original
/// link (files from the phone), there is nothing to download on arrival.
int leftOut(List<Item> items) =>
    items.where((item) => item.isReady && parseLink(item.sourceUrl) == null).length;

/// The message to send for the collection [name]. Empty if there is nothing
/// to send.
String exportMixtape(String name, List<Item> items) {
  final sent = shareable(items);
  if (sent.isEmpty) return '';
  final sounds = sent.where((i) => i.audioOnly).length;
  final count = sounds == sent.length ? tr.sounds(sent.length) : tr.videos(sent.length);
  final lines = [
    '${tr.mixtapeTitle(name.trim())} · $count',
    '',
    for (final (index, item) in sent.indexed)
      '${index + 1}. ${shareableUrl(item.sourceUrl)}${item.audioOnly ? ' ${tr.soundMark}' : ''}',
    '',
    tr.howToImport,
  ];
  return lines.join('\n');
}

/// Reads a received message. Returns null if it contains no downloadable
/// link. The same link is kept only once.
SharedMixtape? parseMixtape(String? text) {
  if (text == null) return null;
  final entries = <SharedEntry>[];
  final seen = <String>{};
  for (final line in text.split('\n')) {
    final lower = line.toLowerCase();
    final audioOnly = _soundMarks.any(lower.contains);
    for (final match in _url.allMatches(line)) {
      final url = match.group(0)!.replaceFirst(_trailing, '');
      if (parseLink(url) == null || !seen.add(url)) continue;
      entries.add(SharedEntry(url, audioOnly: audioOnly));
    }
  }
  if (entries.isEmpty) return null;
  final name = _header.firstMatch(text)?.group(1)?.trim();
  return SharedMixtape(name: name == null || name.isEmpty ? null : name, entries: entries);
}

/// Is the shared text a mixtape sent by the app (and not a single link, or
/// some other text that happens to contain several)?
bool isMixtapeMessage(String? text) => text != null && _header.hasMatch(text);
