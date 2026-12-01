/// Models of the library, as it is stored on the phone.
library;

import '../l10n/strings.dart';

class Collection {
  const Collection({
    required this.id,
    required this.name,
    required this.folder,
    required this.createdAt,
    required this.updatedAt,
    this.usedAt = 0,
    this.coverItemId,
    this.imagePath,
    this.isPrivate = false,
  });

  final String id;
  final String name;

  /// Picture chosen for the collection (copy in `thumbs/`). It serves as the
  /// cover as long as no media item has been chosen, and as the picture of
  /// media items that have none.
  final String? imagePath;

  /// Name of the visible folder (`Movies/Mixtape/<folder>`), derived from the name.
  final String folder;
  final int createdAt;
  final int updatedAt;

  /// Last share to this collection: used to sort the share sheet.
  final int usedAt;

  /// Video chosen as the cover. Without a choice (or if it is gone), the
  /// last video added stands in.
  final String? coverItemId;

  /// Collection of the hidden side: invisible until the hidden side is opened.
  final bool isPrivate;

  factory Collection.fromJson(Map<String, dynamic> json) => Collection(
        id: json['id'] as String,
        name: json['name'] as String,
        folder: json['folder'] as String? ?? json['name'] as String,
        createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
        updatedAt: (json['updated_at'] as num?)?.toInt() ?? 0,
        usedAt: (json['used_at'] as num?)?.toInt() ?? 0,
        coverItemId: json['cover_item_id'] as String?,
        imagePath: json['image_path'] as String?,
        isPrivate: json['private'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'folder': folder,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'used_at': usedAt,
        'cover_item_id': coverItemId,
        'image_path': imagePath,
        'private': isPrivate,
      };

  /// Modified copy. [clearCover] and [clearImage] clear the field.
  Collection copyWith({
    String? name,
    String? folder,
    int? updatedAt,
    int? usedAt,
    String? coverItemId,
    String? imagePath,
    bool? isPrivate,
    bool clearCover = false,
    bool clearImage = false,
  }) =>
      Collection(
        id: id,
        name: name ?? this.name,
        folder: folder ?? this.folder,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        usedAt: usedAt ?? this.usedAt,
        coverItemId: clearCover ? null : coverItemId ?? this.coverItemId,
        imagePath: clearImage ? null : imagePath ?? this.imagePath,
        isPrivate: isPrivate ?? this.isPrivate,
      );
}

abstract final class ItemStatus {
  static const queued = 'queued';
  static const downloading = 'downloading';
  static const ready = 'ready';
  static const failed = 'failed';
}

class Item {
  const Item({
    required this.id,
    required this.collectionId,
    required this.sourceUrl,
    required this.status,
    this.source = 'web',
    this.sourceId,
    this.audioOnly = false,
    this.title = '',
    this.autoTitle = '',
    this.titleIsCustom = false,
    this.uploader,
    this.caption,
    this.errorCode,
    this.errorMessage,
    this.durationS,
    this.sizeBytes,
    this.mediaPath,
    this.thumbPath,
    this.imagePath,
    this.progress,
    this.linked = false,
    this.createdAt = 0,
    this.updatedAt = 0,
  });

  final String id;
  final String collectionId;
  final String source;
  final String? sourceId;
  final String sourceUrl;
  final bool audioOnly;
  final String title;

  /// Title given by the download, to fall back to if the user clears theirs.
  final String autoTitle;
  final bool titleIsCustom;
  final String? uploader;
  final String? caption;
  final String status;
  final String? errorCode;
  final String? errorMessage;
  final double? durationS;
  final int? sizeBytes;

  /// File in the phone's visible folder, once downloaded.
  final String? mediaPath;
  /// Thumbnail given by the site or taken from the file.
  final String? thumbPath;

  /// Picture chosen by the user (copy in `thumbs/`): it takes precedence over
  /// [thumbPath] and survives "Find the file..." as well as a retry.
  final String? imagePath;

  /// Progress of the running download, from 0 to 1. Never saved.
  final double? progress;

  /// Linked media item: the file stays where the user left it, Mixtape never
  /// moves nor deletes it.
  final bool linked;
  final int createdAt;
  final int updatedAt;

  bool get isReady => status == ItemStatus.ready;
  bool get isFailed => status == ItemStatus.failed;
  bool get isInProgress => status == ItemStatus.queued || status == ItemStatus.downloading;
  bool get isLocal => source == 'local';
  /// The media item's own picture: the chosen one, otherwise its thumbnail.
  String? get picture => imagePath ?? thumbPath;
  bool get hasThumbnail => picture != null;

  /// Title to show, including while the download has produced nothing yet.
  String get displayTitle {
    if (title.isNotEmpty) return title;
    if (isFailed) return tr.downloadFailed;
    return tr.downloadingTitle;
  }

  factory Item.fromJson(Map<String, dynamic> json) => Item(
        id: json['id'] as String,
        collectionId: json['collection_id'] as String,
        source: json['source'] as String? ?? 'web',
        sourceId: json['source_id'] as String?,
        sourceUrl: json['source_url'] as String? ?? '',
        audioOnly: json['audio_only'] as bool? ?? false,
        title: json['title'] as String? ?? '',
        autoTitle: json['auto_title'] as String? ?? '',
        titleIsCustom: json['title_is_custom'] as bool? ?? false,
        uploader: json['uploader'] as String?,
        caption: json['caption'] as String?,
        status: json['status'] as String? ?? ItemStatus.queued,
        errorCode: json['error_code'] as String?,
        errorMessage: json['error_message'] as String?,
        durationS: (json['duration_s'] as num?)?.toDouble(),
        sizeBytes: (json['size_bytes'] as num?)?.toInt(),
        mediaPath: json['media_path'] as String?,
        thumbPath: json['thumb_path'] as String?,
        imagePath: json['image_path'] as String?,
        linked: json['linked'] as bool? ?? false,
        createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
        updatedAt: (json['updated_at'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'collection_id': collectionId,
        'source': source,
        'source_id': sourceId,
        'source_url': sourceUrl,
        'audio_only': audioOnly,
        'title': title,
        'auto_title': autoTitle,
        'title_is_custom': titleIsCustom,
        'uploader': uploader,
        'caption': caption,
        'status': status,
        'error_code': errorCode,
        'error_message': errorMessage,
        'duration_s': durationS,
        'size_bytes': sizeBytes,
        'media_path': mediaPath,
        'thumb_path': thumbPath,
        'image_path': imagePath,
        'linked': linked,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  /// Modified copy. The "clearable" fields go through [clear].
  Item copyWith({
    String? collectionId,
    String? source,
    String? sourceId,
    String? title,
    String? autoTitle,
    bool? titleIsCustom,
    String? uploader,
    String? caption,
    String? status,
    String? errorCode,
    String? errorMessage,
    double? durationS,
    int? sizeBytes,
    String? mediaPath,
    String? thumbPath,
    String? imagePath,
    double? progress,
    bool? linked,
    int? updatedAt,
    bool clearError = false,
    bool clearMedia = false,
    bool clearImage = false,
  }) =>
      Item(
        id: id,
        collectionId: collectionId ?? this.collectionId,
        source: source ?? this.source,
        sourceId: sourceId ?? this.sourceId,
        sourceUrl: sourceUrl,
        audioOnly: audioOnly,
        title: title ?? this.title,
        autoTitle: autoTitle ?? this.autoTitle,
        titleIsCustom: titleIsCustom ?? this.titleIsCustom,
        uploader: uploader ?? this.uploader,
        caption: caption ?? this.caption,
        status: status ?? this.status,
        errorCode: clearError ? null : errorCode ?? this.errorCode,
        errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
        durationS: durationS ?? this.durationS,
        sizeBytes: sizeBytes ?? this.sizeBytes,
        mediaPath: clearMedia ? null : mediaPath ?? this.mediaPath,
        thumbPath: clearMedia ? null : thumbPath ?? this.thumbPath,
        imagePath: clearImage ? null : imagePath ?? this.imagePath,
        progress: progress,
        linked: linked ?? this.linked,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

class Library {
  const Library({this.collections = const [], this.items = const []});

  /// In order of creation.
  final List<Collection> collections;

  /// In the order they were added.
  final List<Item> items;

  static const empty = Library();

  Collection? collection(String id) {
    for (final c in collections) {
      if (c.id == id) return c;
    }
    return null;
  }

  Item? item(String id) {
    for (final i in items) {
      if (i.id == id) return i;
    }
    return null;
  }

  List<Item> itemsOf(String collectionId) => [
        for (final i in items)
          if (i.collectionId == collectionId) i,
      ];

  /// The picture to show for a media item: its own, otherwise its collection's.
  String? pictureOf(Item item) => item.picture ?? collection(item.collectionId)?.imagePath;

  /// The cover of a collection: the chosen media item, otherwise the
  /// collection's picture, otherwise the last media item added that has one.
  String? coverOf(String collectionId) {
    final collection = this.collection(collectionId);
    if (collection == null) return null;
    final items = itemsOf(collectionId);
    for (final item in items) {
      if (item.id == collection.coverItemId && item.hasThumbnail) return item.picture;
    }
    if (collection.imagePath != null) return collection.imagePath;
    for (final item in items.reversed) {
      if (item.hasThumbnail) return item.picture;
    }
    return null;
  }

  /// The library of a single side: its collections and their videos.
  Library face({required bool private}) {
    final kept = [
      for (final c in collections)
        if (c.isPrivate == private) c,
    ];
    final ids = {for (final c in kept) c.id};
    return Library(
      collections: kept,
      items: [
        for (final i in items)
          if (ids.contains(i.collectionId)) i,
      ],
    );
  }

  /// Does the video belong to a collection of the hidden side?
  bool isPrivateItem(String itemId) {
    final owner = item(itemId)?.collectionId;
    return owner != null && (collection(owner)?.isPrivate ?? false);
  }

  /// The collection targeted by a direct share shortcut: never a hidden
  /// playlist, even if Android has kept its shortcut.
  Collection? shareTarget(String? id) {
    final target = id == null ? null : collection(id);
    return target == null || target.isPrivate ? null : target;
  }

  /// Collections, the most recently used first (share sheet, shortcuts).
  List<Collection> get recentCollections {
    int rank(Collection c) => c.usedAt > c.createdAt ? c.usedAt : c.createdAt;
    return [...collections]..sort((a, b) => rank(b).compareTo(rank(a)));
  }

  /// Space taken by the files stored in Mixtape: linked media are not part
  /// of it.
  int get usedBytes =>
      items.fold(0, (sum, i) => sum + (i.isReady && !i.linked ? i.sizeBytes ?? 0 : 0));

  /// Number of ready media items stored in Mixtape, those counted by [usedBytes].
  int get storedCount => items.where((i) => i.isReady && !i.linked).length;

  /// Number of linked media items in the collection.
  int linkedCount(String collectionId) =>
      items.where((i) => i.collectionId == collectionId && i.linked).length;

  /// What the deletion dialog of a collection will say: media stored in
  /// Mixtape (deleted with it) and linked media (left on the phone).
  ({int stored, int linked}) deletionCounts(String collectionId) {
    final linked = linkedCount(collectionId);
    return (stored: itemsOf(collectionId).length - linked, linked: linked);
  }

  /// Does a linked media item (of any collection, on either side) have this file?
  bool isLinkedPath(String path, {String? exceptItemId}) =>
      items.any((i) => i.linked && i.id != exceptItemId && i.mediaPath == path);
}

/// Label of a failure reason, in the app's language.
String errorLabel(String? code) => tr.errorLabel(code);

/// "account — start of the text", or the best available.
String defaultTitle(String? uploader, String? text, String? sourceId) {
  var clean = (text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (clean.length > 60) clean = '${clean.substring(0, 60).trimRight()}…';
  final parts = [
    if (uploader != null && uploader.isNotEmpty) uploader,
    if (clean.isNotEmpty) clean,
  ];
  return parts.isEmpty ? (sourceId ?? '') : parts.join(' — ');
}

/// Safe folder name for a collection: forbidden characters replaced, 60
/// characters at most, and distinct from [taken] ignoring case.
String folderName(String name, Iterable<String> taken) {
  var base = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
  base = base.replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  if (base.length > 60) base = base.substring(0, 60).trimRight();
  if (base.isEmpty) base = 'Playlist';
  final used = {for (final t in taken) t.toLowerCase()};
  if (!used.contains(base.toLowerCase())) return base;
  for (var n = 2;; n++) {
    final candidate = '$base ($n)';
    if (!used.contains(candidate.toLowerCase())) return candidate;
  }
}

/// Is the file in one of the app's hidden folders (`Movies/.Mixtape/...`)?
bool isHiddenPath(String path) => path.contains('/.Mixtape/');

/// "18 min", "1 h 12".
String formatDuration(double seconds) => tr.duration(seconds);

/// "412 Mo", "1,3 Go" in French ("412 MB", "1.3 GB" in English).
String formatBytes(int bytes) => tr.bytes(bytes);
