/// Recognition of shared links. Pure Dart.
///
/// Any public http(s) link is accepted: yt-dlp then says whether it can read
/// it. For Instagram, the ID can be read from the address, which makes it
/// possible to spot a duplicate as soon as it is shared.
library;

final _urlRe = RegExp(r'''https?://[^\s<>"']+''', caseSensitive: false);
final _trailing = RegExp(r'[.,;)]+$');
final _code = RegExp(r'^[A-Za-z0-9_-]{5,}$');
final _ipv4 = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');

const _instagramHosts = {'instagram.com', 'www.instagram.com', 'm.instagram.com', 'instagr.am'};
const _mediaKinds = {'reel', 'reels', 'p', 'tv'};
const _hostPrefixes = ['www.', 'm.', 'mobile.', 'vm.', 'vt.', 'music.'];
const _twoPartSuffixes = {'co.uk', 'com.au', 'co.jp', 'com.br', 'co.kr', 'com.tr', 'co.in'};
const _youtubeDomains = ['youtube.com', 'youtu.be', 'youtube-nocookie.com'];
const _privateSuffixes = ['.local', '.lan', '.internal', '.home', '.localhost'];

class LinkRef {
  const LinkRef({required this.url, required this.source, this.sourceId});

  final String url;

  /// Short name of the site, provisional: yt-dlp gives the real one after extraction.
  final String source;

  /// ID of the video on the site, when the address gives it.
  final String? sourceId;
}

/// First http(s) link found in a shared text, or null.
String? extractLink(String? text) {
  if (text == null) return null;
  final match = _urlRe.firstMatch(text);
  if (match == null) return null;
  return match.group(0)!.replaceFirst(_trailing, '');
}

/// Reference of the link, or null if it cannot be downloaded (not a public
/// address, an Instagram page that is not a video).
LinkRef? parseLink(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) return null;
  final host = uri.host.toLowerCase();
  if (!_isPublicHost(host)) return null;
  if (_instagramHosts.contains(host)) return _parseInstagram(url, uri);
  return LinkRef(url: url, source: siteName(host));
}

/// The link as it can be sent to someone. Instagram and TikTok add to the
/// shared link what identifies the account that shared it (`igsh`, `_r`...):
/// only the video's address is kept. Elsewhere, the rest of the address often
/// designates the video itself (`?v=` on YouTube): left intact.
String shareableUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return url;
  final host = uri.host.toLowerCase();
  final tracked = _instagramHosts.contains(host) || host == 'tiktok.com' || host.endsWith('.tiktok.com');
  return tracked ? '${uri.scheme}://${uri.host}${uri.path}' : url;
}

/// True for YouTube, whatever the subdomain.
bool isYoutube(String url) {
  final host = (Uri.tryParse(url)?.host ?? '').toLowerCase();
  return _youtubeDomains.any((domain) => host == domain || host.endsWith('.$domain'));
}

/// "www.tiktok.com" and "vm.tiktok.com" give "tiktok".
String siteName(String host) {
  var name = host.toLowerCase();
  if (name == 'youtu.be') return 'youtube';
  for (final prefix in _hostPrefixes) {
    if (name.startsWith(prefix)) {
      name = name.substring(prefix.length);
      break;
    }
  }
  final labels = name.split('.');
  final String label;
  if (labels.length >= 3 && _twoPartSuffixes.contains(labels.sublist(labels.length - 2).join('.'))) {
    label = labels[labels.length - 3];
  } else if (labels.length >= 2) {
    label = labels[labels.length - 2];
  } else {
    label = labels.first;
  }
  final clean = label.replaceAll(RegExp(r'[^a-z0-9]'), '');
  return clean.isEmpty ? 'web' : clean;
}

bool _isPublicHost(String host) {
  if (host.isEmpty || host == 'localhost' || !host.contains('.')) return false;
  if (host.contains(':')) return false; // literal IPv6 address
  if (_privateSuffixes.any(host.endsWith)) return false;
  if (!_ipv4.hasMatch(host)) return true;
  final parts = host.split('.').map(int.parse).toList();
  if (parts.any((p) => p > 255)) return false;
  final a = parts[0], b = parts[1];
  if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
  if (a == 169 && b == 254) return false;
  if (a == 172 && b >= 16 && b <= 31) return false;
  if (a == 192 && b == 168) return false;
  if (a == 100 && b >= 64 && b <= 127) return false;
  return true;
}

LinkRef? _parseInstagram(String url, Uri uri) {
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.isEmpty) return null;
  // Redirecting share links: the code is only known after yt-dlp.
  if (segments[0] == 'share' && segments.length >= 2) {
    return LinkRef(url: url, source: 'instagram');
  }
  // /reel/<code>, or /<account>/reel/<code>
  for (final index in [0, 1]) {
    if (segments.length > index + 1 && _mediaKinds.contains(segments[index])) {
      final code = segments[index + 1];
      return _code.hasMatch(code) ? LinkRef(url: url, source: 'instagram', sourceId: code) : null;
    }
  }
  return null;
}
