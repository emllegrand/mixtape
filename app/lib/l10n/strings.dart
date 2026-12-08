/// All the app's text, in French and English, side by side. Pure Dart:
/// the core (`lib/core/`) and its tests use it too.
///
/// The app follows the phone's language: French if it is set to French,
/// English in every other case. The text of the Android code (notifications) is
/// in `res/values/strings.xml` and `res/values-fr/strings.xml`.
library;

/// The text in the current language. French until someone sets it
/// (see [useLanguage], called by the app's two entry points).
Strings tr = const Strings(english: false);

/// Connected accounts don't exist in the Google Play flavor: neither does
/// their text. (In tests there is no flavor: it is present.)
const _accounts = String.fromEnvironment('FLUTTER_APP_FLAVOR') != 'play';

/// Sets the language from the phone's language code ("fr", "en"...).
void useLanguage(String languageCode) =>
    tr = Strings(english: languageCode.toLowerCase() != 'fr');

class Strings {
  const Strings({required this.english});

  final bool english;

  String _t(String fr, String en) => english ? en : fr;

  // ── Common words ─────────────────────────────────────────────────────────

  String get cancel => _t('Annuler', 'Cancel');
  String get ok => _t('Valider', 'OK');
  String get delete => _t('Supprimer', 'Delete');
  String get rename => _t('Renommer', 'Rename');
  String get create => _t('Créer', 'Create');
  String get add => _t('Ajouter', 'Add');
  String get back => _t('Retour', 'Back');
  String get settings => _t('Réglages', 'Settings');
  String get actions => _t('Actions', 'Actions');
  String get play => _t('Lire', 'Play');
  String get playTooltip => _t('Lecture', 'Play');
  String get pause => _t('Pause', 'Pause');
  String get next => _t('Suivant', 'Next');
  String get previous => _t('Précédent', 'Previous');
  String get shuffle => _t('Aléatoire', 'Shuffle');
  String get repeatOne => _t('Répéter cette vidéo', 'Repeat this video');
  String get shareLink => _t('Partager le lien', 'Share link');
  String get faceB => _t('Face B', 'Hidden side');
  String get unlockHint => _t('Empreinte ou code du téléphone', 'Fingerprint or phone passcode');
  String get newCollection => _t('Nouvelle playlist', 'New playlist');
  String get collection => _t('Playlist', 'Playlist');
  String get collectionName => _t('Nom de la playlist', 'Playlist name');
  String get name => _t('Nom', 'Name');
  String get audioOnly => _t('Audio seul', 'Audio only');
  String get addTo => _t('Ajouter à…', 'Add to…');
  String get addToFaceB => _t('Ajouter à la face B…', 'Add to the hidden side…');
  String get nowPlaying => _t('Lecture en cours', 'Now playing');
  String get playbackChannel => _t('Lecture', 'Playback');

  String videos(int count) => english
      ? (count == 1 ? '1 video' : '$count videos')
      : (count == 1 ? '1 vidéo' : '$count vidéos');

  String sounds(int count) => english
      ? (count == 1 ? '1 audio track' : '$count audio tracks')
      : (count == 1 ? '1 son seul' : '$count sons seuls');

  /// What a playlist contains: "6 videos", "4 audio tracks", or
  /// "10 items" when it has both.
  String mediaCount({required int videos, required int sounds}) {
    if (sounds == 0) return this.videos(videos);
    if (videos == 0) return this.sounds(sounds);
    return _t('${videos + sounds} médias', '${videos + sounds} items');
  }

  /// "1 h 12 of listening".
  String listening(String duration) => _t('$duration d\'écoute', '$duration of listening');

  /// "video 3 of 6".
  String videoPlace(int index, int count) => _t('vidéo $index sur $count', 'video $index of $count');

  /// "3 of 6".
  String place(int index, int count) => _t('$index sur $count', '$index of $count');

  String remaining(String duration) => _t('reste $duration', '$duration left');

  /// "18 min", "1 h 12".
  String duration(double seconds) {
    final minutes = (seconds / 60).round();
    if (minutes < 60) return '$minutes min';
    return '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}';
  }

  String bytes(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      final gigas = (bytes / (1024 * 1024 * 1024)).toStringAsFixed(1);
      return english ? '$gigas GB' : '${gigas.replaceAll('.', ',')} Go';
    }
    final megas = (bytes / (1024 * 1024)).round();
    return english ? '$megas MB' : '$megas Mo';
  }

  String percent(int value) => english ? '$value%' : '$value %';

  // ── Downloads and failures ───────────────────────────────────────────────

  String get downloadFailed => _t('Échec du téléchargement', 'Download failed');
  String get downloadingTitle => _t('Téléchargement…', 'Downloading…');

  String downloadingRank(int rank, int total) =>
      _t('Téléchargement en cours ($rank/$total)', 'Downloading ($rank/$total)');

  String failures(int count) => english
      ? (count == 1 ? '1 failed' : '$count failed')
      : (count == 1 ? '1 échec' : '$count échecs');

  /// Label for a failure reason.
  String errorLabel(String? code) => switch (code) {
        'unavailable' => _t('Vidéo supprimée ou privée', 'Video deleted or private'),
        'login' => _t('Vidéo réservée aux comptes connectés', 'Video only for signed-in accounts'),
        'refused' => _t("Ce site refuse les téléchargements depuis l'app",
            'This site refuses downloads from the app'),
        'blocked' => _t('Le site a refusé le téléchargement', 'The site refused the download'),
        'unsupported' => _t('Ce lien ne mène pas à une vidéo téléchargeable',
            'This link doesn\'t lead to a downloadable video'),
        'network' => _t('Problème de réseau', 'Network problem'),
        'storage' => _t('Plus assez de place sur le téléphone', 'Not enough space on the phone'),
        'missing' => _t('Le fichier a disparu du téléphone', 'The file is gone from the phone'),
        'session' when _accounts => _t(
            'Session expirée : reconnectez-vous dans Réglages → Comptes connectés',
            'Session expired: sign in again in Settings → Connected accounts'),
        _ => _t('Téléchargement impossible', 'Download failed'),
      };

  String alreadyInCollection(int count) => english
      ? (count == 1
          ? 'This video was already in the playlist'
          : '$count videos were already in their playlist')
      : (count == 1
          ? 'Cette vidéo était déjà dans la playlist'
          : '$count vidéos étaient déjà dans leur playlist');

  String filesNotMoved(int count) => english
      ? (count == 1
          ? '1 file couldn\'t be moved: it stays where it was.'
          : '$count files couldn\'t be moved: they stay where they were.')
      : (count == 1
          ? '1 fichier n\'a pas pu être déplacé : il reste où il était.'
          : '$count fichiers n\'ont pas pu être déplacés : ils restent où ils étaient.');

  // ── Sharing to Mixtape ───────────────────────────────────────────────────

  String get theFaceB => _t('la face B', 'the hidden side');
  String addedTo(String where) => _t('Ajouté à $where', 'Added to $where');
  String alreadyIn(String where) => _t('Déjà dans $where', 'Already in $where');
  String get youtubeUnsupported =>
      _t('Mixtape : YouTube n\'est pas pris en charge', 'Mixtape: YouTube isn\'t supported');
  String get couldNotAdd =>
      _t('Mixtape : la vidéo n\'a pas pu être ajoutée', 'Mixtape: the video couldn\'t be added');
  String get noLinkInShare =>
      _t('Mixtape : aucun lien dans ce partage', 'Mixtape: no link in what was shared');
  String get notDownloadable =>
      _t('Mixtape : ce lien n\'est pas téléchargeable', 'Mixtape: this link can\'t be downloaded');
  String get noneCouldBeAddedToast => _t('Mixtape : aucune de ces vidéos n\'a pu être ajoutée',
      'Mixtape: none of these videos could be added');
  String get noneCouldBeAdded =>
      _t('Aucune de ces vidéos n\'a pu être ajoutée.', 'None of these videos could be added.');
  String get createAndAdd => _t('Créer et ajouter', 'Create and add');

  // ── Mixtape sent or received ─────────────────────────────────────────────

  String get receivedMixtape => _t('Mixtape reçue', 'Received mixtape');
  String get createMixtape => _t('Créer la mixtape', 'Create the mixtape');

  String videosToDownload(int count) => english
      ? (count == 1 ? '1 video to download' : '$count videos to download, in this order')
      : (count == 1 ? '1 vidéo à télécharger' : '$count vidéos à télécharger, dans cet ordre');

  String _videosDownloading(int count) => english
      ? (count == 1 ? '1 video downloading' : '$count videos downloading')
      : (count == 1 ? '1 vidéo en téléchargement' : '$count vidéos en téléchargement');

  String mixtapeCreatedFaceB(int added) => _t(
      'Mixtape créée en face B : ${_videosDownloading(added)}',
      'Mixtape created on the hidden side: ${_videosDownloading(added)}');

  String mixtapeCreated(String name, int added) => _t(
      'Mixtape « $name » créée : ${_videosDownloading(added)}',
      'Mixtape “$name” created: ${_videosDownloading(added)}');

  /// `Mixtape "Feel good"`, the title of a sent mixtape.
  String mixtapeTitle(String name) => _t('Mixtape « $name »', 'Mixtape “$name”');

  /// What marks an audio-only item in a sent message.
  String get soundMark => _t('(son seul)', '(audio only)');

  String get howToImport => _t(
      'Pour l\'écouter avec l\'app Mixtape : partage ce message vers Mixtape, '
          'ou copie-le puis Réglages → « Importer une mixtape ».',
      'To listen with the Mixtape app: share this message to Mixtape, '
          'or copy it, then Settings → “Import a mixtape”.');

  String get cannotSendMixtape =>
      _t('Impossible d\'envoyer cette mixtape.', 'This mixtape couldn\'t be sent.');

  // ── Car ──────────────────────────────────────────────────────────────────

  String get carRecents => _t('Récentes', 'Recent');
  String carResume(String name) => _t('Reprendre « $name »', 'Resume “$name”');
  String get playAll => _t('Tout lire', 'Play all');

  // ── Home screen ──────────────────────────────────────────────────────────

  String get yourMixtapes => _t('Vos mixtapes', 'Your mixtapes');
  String get closeFaceB => _t('Refermer la face B', 'Close the hidden side');
  String get privateBadge => _t('PRIVÉ', 'PRIVATE');
  String get resumeBadge => _t('REPRENDRE', 'RESUME');

  /// On the big card, for a playlist not started yet.
  String get playBadge => _t('LIRE', 'PLAY');

  /// The mini player at rest, on the home screen.
  String resumeNamed(String title) => _t('Reprendre · $title', 'Resume · $title');
  String playNamed(String name) => _t('Lire · $name', 'Play · $name');
  String get otherCollections => _t('Les autres playlists', 'Other playlists');
  String get recentlyAdded => _t('Ajoutées récemment', 'Recently added');
  String get faceBEmpty => _t(
      'La face B est vide. Créez-y une playlist avec +, ou déplacez-en une depuis son menu.',
      'The hidden side is empty. Create a playlist here with +, or move one from its menu.');
  String get noCollection => _t(
      'Aucune playlist.\nDans Instagram, TikTok ou une autre app, touchez Partager '
          'sur une vidéo puis choisissez Mixtape.',
      'No playlist yet.\nIn Instagram, TikTok or another app, tap Share on a video, '
          'then choose Mixtape.');
  String get reviewTutorial => _t('Revoir le mode d\'emploi', 'Watch the how-to again');
  String get noScreenLock => _t(
      'Réglez d\'abord un verrouillage d\'écran dans les paramètres du téléphone.',
      'Set up a screen lock in the phone\'s settings first.');

  // ── Collection menu ──────────────────────────────────────────────────────

  String get sendToSomeone => _t('Envoyer à quelqu\'un', 'Send to someone');
  String get sendToSomeoneHint => _t('La liste de ses liens : son Mixtape retélécharge le tout',
      'The list of its links: their Mixtape downloads everything again');
  String get backToFaceA => _t('Remettre en face A', 'Move out of the hidden side');
  String get moveToFaceB => _t('Passer en face B', 'Move to the hidden side');
  String get moveToFaceBHint => _t('Disparaît de l\'accueil, du partage et de la galerie',
      'Disappears from the home screen, sharing and the gallery');
  String get moveToFaceBTitle => _t('Passer en face B ?', 'Move to the hidden side?');
  String get moveToFaceBMessage => _t(
      'La playlist quitte l\'accueil, le partage et la galerie. '
          'Pour la retrouver : appui long sur le logo, puis votre empreinte '
          'ou le code du téléphone.',
      'The playlist leaves the home screen, sharing and the gallery. '
          'To find it again: long-press the logo, then use your fingerprint '
          'or the phone\'s passcode.');
  String get renameCollection => _t('Renommer la playlist', 'Rename the playlist');
  String deleteNamed(String name) => _t('Supprimer « $name » ?', 'Delete “$name”?');
  String get collectionIsEmpty => _t('Cette playlist est vide.', 'This playlist is empty.');
  String collectionContains(int count) => english
      ? (count == 1 ? 'This playlist contains 1 video.' : 'This playlist contains $count videos.')
      : (count == 1
          ? 'Cette playlist contient 1 vidéo.'
          : 'Cette playlist contient $count vidéos.');
  // A collection that has linked media: what leaves the phone, what stays on it.

  /// "5 videos stored in Mixtape will be deleted from the phone."
  String storedWillBeDeleted(int count) => english
      ? (count == 1
          ? '1 video stored in Mixtape will be deleted from the phone.'
          : '$count videos stored in Mixtape will be deleted from the phone.')
      : (count == 1
          ? '1 vidéo rangée dans Mixtape sera supprimée du téléphone.'
          : '$count vidéos rangées dans Mixtape seront supprimées du téléphone.');

  /// "3 linked videos stay where they are: only their link is removed."
  String linkedStayInPlace(int count) => english
      ? (count == 1
          ? '1 linked video stays where it is: only its link is removed.'
          : '$count linked videos stay where they are: only their link is removed.')
      : (count == 1
          ? '1 vidéo liée reste à sa place : seul son lien disparaît.'
          : '$count vidéos liées restent à leur place : seul leur lien disparaît.');

  /// The collection only has links: "Its 3 linked videos stay...".
  String itsLinkedStayInPlace(int count) => english
      ? (count == 1
          ? 'Its linked video stays where it is: only its link is removed.'
          : 'Its $count linked videos stay where they are: only their link is removed.')
      : (count == 1
          ? 'Sa vidéo liée reste à sa place : seul son lien disparaît.'
          : 'Ses $count vidéos liées restent à leur place : seul leur lien disparaît.');

  /// The dialog also offers to move: what follows only applies to "Delete everything".
  String ifDeleteAll(String consequence) =>
      _t('Tout supprimer : $consequence', 'Delete all: $consequence');

  /// Added to the message for moving to the hidden side.
  String linkedStayVisible(int count) => english
      ? (count == 1
          ? '1 linked video stays visible in the gallery.'
          : '$count linked videos stay visible in the gallery.')
      : (count == 1
          ? '1 vidéo liée reste visible dans la galerie.'
          : '$count vidéos liées restent visibles dans la galerie.');

  /// After sending a mixtape: media from the phone have no link to send.
  String notSentFromPhone(int count) => english
      ? (count == 1 ? '1 item from this phone was not sent.' : '$count items from this phone were not sent.')
      : (count == 1
          ? '1 média du téléphone n\'a pas été envoyé.'
          : '$count médias du téléphone n\'ont pas été envoyés.');

  String get moveVideosElsewhere => _t('Déplacer les vidéos ailleurs', 'Move the videos elsewhere');
  String get moveVideosTo => _t('Déplacer les vidéos vers…', 'Move the videos to…');
  String get deleteAll => _t('Tout supprimer', 'Delete everything');

  // ── Open collection ──────────────────────────────────────────────────────

  String get collectionGone => _t('Cette playlist n\'existe plus.', 'This playlist no longer exists.');
  String get noVideoInCollection =>
      _t('Aucune vidéo dans cette playlist.', 'No video in this playlist.');
  String get nothingReady => _t('Aucune vidéo prête à lire dans cette playlist.',
      'No video ready to play in this playlist.');
  String get tallThumbs => _t('Vignettes hautes avec titres', 'Tall thumbnails with titles');
  String get squareThumbs => _t('Vignettes carrées', 'Square thumbnails');

  /// Under the collection's name: "8 videos · 21 min · 3 linked".
  String linkedCount(int count) =>
      english ? '$count linked' : (count == 1 ? '1 liée' : '$count liées');

  /// A row at the top of the grid: some links are unplayable for lack of access.
  String allowLinkedAccess({required bool audio}) => audio
      ? _t('Autoriser l\'accès aux sons pour lire les médias liés',
          'Allow access to sounds to play linked media')
      : _t('Autoriser l\'accès aux vidéos pour lire les médias liés',
          'Allow access to videos to play linked media');

  // ── Video menu ───────────────────────────────────────────────────────────

  String get retryDownload => _t('Réessayer le téléchargement', 'Retry the download');
  String get useAsCover => _t('Utiliser comme couverture', 'Use as cover');
  String get newCover =>
      _t('C\'est la nouvelle couverture de la playlist.', 'This is the playlist\'s new cover.');
  String get chooseImage => _t('Choisir une image…', 'Choose an image…');
  String get changeImage => _t('Changer l\'image…', 'Change the image…');
  String get removeImage => _t('Retirer l\'image', 'Remove the image');
  String get collectionImageHint => _t(
        'Couverture, et image des sons qui n\'en ont pas',
        'Cover, and image for audio without one',
      );
  String get imageUnreadable =>
      _t('Cette image n\'a pas pu être lue.', 'This image could not be read.');
  String get renameVideo => _t('Renommer la vidéo', 'Rename the video');
  String get moveToOtherCollection =>
      _t('Déplacer vers une autre playlist', 'Move to another playlist');
  String get noOtherCollection => _t('Il n\'y a pas d\'autre playlist.', 'There is no other playlist.');
  String get moveTo => _t('Déplacer vers…', 'Move to…');
  String get moveToFaceBPick => _t('Déplacer vers la face B…', 'Move to the hidden side…');
  String movedTo(String name) => _t('Déplacé vers $name', 'Moved to $name');
  String alreadyInNamed(String name) =>
      _t('Cette vidéo est déjà dans $name', 'This video is already in $name');
  String get openOriginal => _t('Ouvrir l\'original', 'Open the original');
  String get cannotOpenLink => _t('Impossible d\'ouvrir ce lien.', 'This link couldn\'t be opened.');
  String get cannotShareLink => _t('Impossible de partager ce lien.', 'This link couldn\'t be shared.');
  String get deleteVideoTitle => _t('Supprimer cette vidéo ?', 'Delete this video?');
  String get fileWillBeDeleted =>
      _t('Le fichier sera supprimé du téléphone.', 'The file will be deleted from the phone.');
  String get downloadWillBeDropped =>
      _t('Le téléchargement sera abandonné.', 'The download will be cancelled.');

  /// A media item from the phone whose copy has disappeared.
  String get removedFromCollection =>
      _t('Le média sera retiré de la playlist.', 'The item will be removed from the playlist.');

  // A linked media item (left in place on the phone).

  String get removeFromMixtape => _t('Retirer de Mixtape', 'Remove from Mixtape');
  String get removeFromMixtapeTitle => _t('Retirer de Mixtape ?', 'Remove from Mixtape?');
  String get remove => _t('Retirer', 'Remove');

  /// [folder]: the folder the file is in ("Camera").
  String fileStaysIn(String folder) => _t(
      'Le fichier reste sur le téléphone, dans $folder.', 'The file stays on the phone, in $folder.');

  /// Removing a link whose file has disappeared.
  String get onlyLinkRemoved =>
      _t('Seul son lien disparaît de la playlist.', 'Only its link is removed from the playlist.');
  String get findFile => _t('Retrouver le fichier…', 'Find the file…');

  /// Title of the picker screen when it is used to find a file.
  String get findFileTitle => _t('Retrouver le fichier', 'Find the file');
  String get alreadyInThisCollection => _t('Déjà dans la playlist', 'Already in the playlist');

  /// After "Move into Mixtape", when Android kept the original.
  String get originalKept => _t('L\'original est resté à sa place', 'The original was left in place');

  // ── Add from the phone ───────────────────────────────────────────────────

  String get addFromPhone => _t('Ajouter depuis le téléphone', 'Add from this phone');
  String addToName(String name) => _t('Ajouter à $name', 'Add to $name');
  String get tabVideos => _t('Vidéos', 'Videos');
  String get tabSounds => _t('Sons', 'Sounds');
  String get recentFolder => _t('Récents', 'Recent');
  String get allFolders => _t('Tous les dossiers', 'All folders');
  String get today => _t('Aujourd\'hui', 'Today');
  String get thisWeek => _t('Cette semaine', 'This week');

  /// "November", or "November 2025" when [year] is given.
  String monthOf(int month, {int? year}) {
    final name = (english
        ? const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
            'September', 'October', 'November', 'December']
        : const ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août',
            'Septembre', 'Octobre', 'Novembre', 'Décembre'])[month - 1];
    return year == null ? name : '$name $year';
  }

  /// The bottom button: "Add 3 videos", "Add 2 sounds", "Add 5 items".
  String addCount({required int videos, required int sounds}) {
    final count = videos + sounds;
    if (sounds == 0) {
      return english
          ? (count == 1 ? 'Add 1 video' : 'Add $count videos')
          : (count == 1 ? 'Ajouter 1 vidéo' : 'Ajouter $count vidéos');
    }
    if (videos == 0) {
      return english
          ? (count == 1 ? 'Add 1 sound' : 'Add $count sounds')
          : (count == 1 ? 'Ajouter 1 son' : 'Ajouter $count sons');
    }
    return _t('Ajouter $count médias', 'Add $count items');
  }

  String get noLocalVideos => _t('Aucune vidéo sur ce téléphone.', 'No videos on this phone.');
  // `play` flavor: the phone's videos go through Android's photo picker.
  String get pickVideosHint => _t(
      'Choisissez vos vidéos dans le sélecteur d\'Android. Mixtape en fait une copie : l\'original reste où il est.',
      'Choose your videos in Android\'s picker. Mixtape makes a copy: the original stays where it is.');
  String get pickVideos => _t('Choisir des vidéos', 'Choose videos');
  String get preparingVideos => _t('Préparation des vidéos…', 'Preparing the videos…');
  String get noLocalSounds => _t('Aucun son sur ce téléphone.', 'No sounds on this phone.');
  String get mediaAccessNeeded => _t(
      'Mixtape a besoin d\'accéder aux vidéos et aux sons du téléphone pour vous les proposer.',
      'Mixtape needs access to this phone\'s videos and sounds to show them here.');
  String get openSettings => _t('Ouvrir les réglages', 'Open settings');
  String get partialAccess =>
      _t('Mixtape ne voit qu\'une partie de vos vidéos.', 'Mixtape can only see some of your videos.');
  String get allowAll => _t('Tout autoriser', 'Allow all');
  String get addFromPhoneHint =>
      _t('Une vidéo ou un son déjà enregistré ici', 'A video or sound already saved here');

  // The "move or leave" sheet talks about the chosen media: in French it
  // agrees with their number, and takes the feminine if there are only videos.

  /// "3 videos for Feel good", "2 sounds for...", "5 items for...".
  String filesFor({required int videos, required int sounds, required String name}) {
    final count = videos + sounds;
    if (sounds == 0) {
      return english
          ? (count == 1 ? '1 video for $name' : '$count videos for $name')
          : (count == 1 ? '1 vidéo pour $name' : '$count vidéos pour $name');
    }
    if (videos == 0) {
      return english
          ? (count == 1 ? '1 sound for $name' : '$count sounds for $name')
          : (count == 1 ? '1 son pour $name' : '$count sons pour $name');
    }
    return _t('$count médias pour $name', '$count items for $name');
  }

  /// Picks the French sentence according to (a single media item, only videos).
  String _agree(int videos, int sounds,
      {required String elles, required String ils, required String elle, required String il}) {
    final one = videos + sounds == 1;
    final feminine = sounds == 0;
    return one ? (feminine ? elle : il) : (feminine ? elles : ils);
  }

  String whereShouldTheyLive({required int videos, required int sounds}) => english
      ? (videos + sounds == 1 ? 'Where should it live?' : 'Where should they live?')
      : _agree(videos, sounds,
          elles: 'Où doivent-elles vivre ?',
          ils: 'Où doivent-ils vivre ?',
          elle: 'Où doit-elle vivre ?',
          il: 'Où doit-il vivre ?');

  String get moveIntoMixtape => _t('Déplacer dans Mixtape', 'Move into Mixtape');

  String moveIntoMixtapeHint({required int videos, required int sounds}) => english
      ? (videos + sounds == 1
          ? 'It leaves its folder for the playlist\'s. '
              'Deleting it from Mixtape deletes it from the phone.'
          : 'They leave their folder for the playlist\'s. '
              'Deleting them from Mixtape deletes them from the phone.')
      : _agree(videos, sounds,
          elles: 'Elles quittent leur dossier pour celui de la playlist. '
              'Les supprimer de Mixtape les supprime du téléphone.',
          ils: 'Ils quittent leur dossier pour celui de la playlist. '
              'Les supprimer de Mixtape les supprime du téléphone.',
          elle: 'Elle quitte son dossier pour celui de la playlist. '
              'La supprimer de Mixtape la supprime du téléphone.',
          il: 'Il quitte son dossier pour celui de la playlist. '
              'Le supprimer de Mixtape le supprime du téléphone.');

  String leaveInPlace({required int videos, required int sounds}) => english
      ? 'Leave in place'
      : (videos + sounds == 1 ? 'Laisser à sa place' : 'Laisser à leur place');

  String leaveInPlaceHint({required int videos, required int sounds}) => english
      ? (videos + sounds == 1
          ? 'Mixtape only keeps a link. Removing it from Mixtape deletes nothing.'
          : 'Mixtape only keeps a link. Removing them from Mixtape deletes nothing.')
      : _agree(videos, sounds,
          elles: 'Mixtape garde seulement un lien. Les retirer de Mixtape ne supprime rien.',
          ils: 'Mixtape garde seulement un lien. Les retirer de Mixtape ne supprime rien.',
          elle: 'Mixtape garde seulement un lien. La retirer de Mixtape ne supprime rien.',
          il: 'Mixtape garde seulement un lien. Le retirer de Mixtape ne supprime rien.');

  /// Added to the "Leave in place" card for a hidden playlist.
  String staysInGallery({required int videos, required int sounds}) => english
      ? (videos + sounds == 1
          ? 'It stays visible in the phone\'s gallery.'
          : 'They stay visible in the phone\'s gallery.')
      : _agree(videos, sounds,
          elles: 'Elles restent visibles dans la galerie du téléphone.',
          ils: 'Ils restent visibles dans la galerie du téléphone.',
          elle: 'Elle reste visible dans la galerie du téléphone.',
          il: 'Il reste visible dans la galerie du téléphone.');

  /// During a move: "Moving 2 of 3".
  String copyingProgress(int index, int total) =>
      _t('Copie $index sur $total', 'Copying $index of $total');
  String movingProgress(int index, int total) =>
      _t('Déplacement $index sur $total', 'Moving $index of $total');

  // The final message: one sentence per non-zero count.

  /// "3 items added to Zik" (for a single one, see [addedTo]).
  String itemsAddedTo(int count, String where) =>
      _t('$count médias ajoutés à $where', '$count items added to $where');

  String alreadyInTheCollection(int count) =>
      _t('$count déjà dans la playlist', '$count already in the playlist');

  String couldNotBeAdded(int count) => english
      ? '$count could not be added'
      : (count == 1 ? '1 n\'a pas pu être ajouté' : '$count n\'ont pas pu être ajoutés');

  String originalsLeftInPlace(int count) => english
      ? (count == 1 ? '1 original was left in place' : '$count originals were left in place')
      : (count == 1
          ? '1 original est resté à sa place'
          : '$count originaux sont restés à leur place');

  // Android's permanent permission ("Media management").

  String get moveWithoutConfirmationTitle =>
      _t('Déplacer sans confirmation ?', 'Move without confirmation?');
  String get moveWithoutConfirmationMessage => _t(
      'Android demande votre accord à chaque déplacement. Vous pouvez autoriser '
          'Mixtape à gérer les médias une fois pour toutes.',
      'Android asks for your approval on every move. You can let Mixtape manage '
          'media once and for all.');
  String get later => _t('Plus tard', 'Later');
  String get allow => _t('Autoriser', 'Allow');

  // ── Settings ─────────────────────────────────────────────────────────────

  String get language => _t('Langue', 'Language');
  String get phoneLanguage => _t('Langue du téléphone', 'Phone language');
  String get wifiOnly => _t('Télécharger en Wi-Fi seulement', 'Download on Wi-Fi only');
  String get wifiOnlyHint => _t('Sinon les téléchargements se font aussi en données mobiles.',
      'Otherwise downloads also use mobile data.');
  String get hideMedia => _t('Masquer les médias dans la galerie', 'Hide media from the gallery');
  String get hideMediaOn => _t(
      'Les vidéos et les sons sont rangés dans des dossiers cachés '
          '(Movies/.Mixtape et Music/.Mixtape) : la galerie et les autres apps '
          'ne les montrent plus.\n'
          'Si vous désinstallez Mixtape, ces fichiers resteront sur le téléphone. '
          'Il faudra les supprimer à la main avec un explorateur de fichiers, '
          'en y affichant les fichiers cachés.',
      'Videos and audio are kept in hidden folders '
          '(Movies/.Mixtape and Music/.Mixtape): the gallery and other apps '
          'no longer show them.\n'
          'If you uninstall Mixtape, these files will stay on the phone. '
          'You will have to delete them by hand with a file manager, '
          'with hidden files shown.');
  String get hideMediaOff => _t(
      'Les vidéos et les sons n\'apparaîtront plus dans la galerie ni dans '
          'les autres apps du téléphone.',
      'Videos and audio will no longer appear in the gallery or in the phone\'s other apps.');
  String get hideControls =>
      _t('Masquer les commandes du lecteur', 'Hide the player controls');
  String hideControlsAfter(int seconds) => seconds == 0
      ? _t('Jamais', 'Never')
      : _t('Après $seconds secondes', 'After $seconds seconds');
  String hideControlsHint(int seconds) => seconds == 0
      ? _t('Les commandes restent affichées sur la vidéo.', 'The controls stay over the video.')
      : _t(
          'Après $seconds secondes de lecture d\'une vidéo. '
              'Touchez l\'écran pour les revoir.',
          'After $seconds seconds of video playback. Tap the screen to bring them back.');
  String get spaceUsed => _t('Place occupée', 'Space used');
  String spaceUsedDetail(String size, int count, {required bool hidden}) => english
      ? '$size for ${videos(count)}, in the phone\'s '
          '${hidden ? 'Movies/.Mixtape and Music/.Mixtape' : 'Movies/Mixtape and Music/Mixtape'} folders.'
      : '$size pour $count vidéo(s), dans les dossiers '
          '${hidden ? 'Movies/.Mixtape et Music/.Mixtape' : 'Movies/Mixtape et Music/Mixtape'} '
          'du téléphone.';
  String get moveWithoutConfirmation => _t('Déplacer sans confirmation', 'Move without confirmation');
  String get allowed => _t('Autorisé', 'Allowed');
  String get notAllowed => _t('Non autorisé', 'Not allowed');
  String get importMixtape => _t('Importer une mixtape', 'Import a mixtape');
  String get importMixtapeHint => _t(
      'Copiez le message reçu (ou une liste de liens), puis touchez ici : '
          'Mixtape crée la playlist et télécharge ses vidéos.',
      'Copy the message you received (or a list of links), then tap here: '
          'Mixtape creates the playlist and downloads its videos.');
  String get nothingInClipboard => _t(
      'Aucun lien dans le presse-papiers. Copiez d\'abord le message reçu.',
      'No link in the clipboard. Copy the message you received first.');
  String importVideos(int count) => english
      ? (count == 1 ? 'Import 1 video' : 'Import $count videos')
      : (count == 1 ? 'Importer 1 vidéo' : 'Importer $count vidéos');
  String get mixtapeName => _t('Nom de la mixtape', 'Mixtape name');
  String get import => _t('Importer', 'Import');
  String get tutorialHint => _t('Comment ajouter une vidéo depuis une autre app.',
      'How to add a video from another app.');
  String get faceBScreenshots =>
      _t('Autoriser les captures d\'écran en face B', 'Allow screenshots on the hidden side');
  String get faceBScreenshotsHint => _t(
      'Sinon les captures sont bloquées et l\'aperçu de l\'app est noir '
          'dans les applis récentes tant que la face B est ouverte.',
      'Otherwise screenshots are blocked and the app preview is black '
          'in recent apps while the hidden side is open.');
  String get downloadEngine => _t('Moteur de téléchargement', 'Download engine');
  String get updateYtdlp => _t('Mettre à jour yt-dlp', 'Update yt-dlp');
  String ytdlpBundled(String? version) => _t(
      'yt-dlp ${version ?? 'version inconnue'}. Il se met à jour avec l\'app.',
      'yt-dlp ${version ?? 'unknown version'}. It updates with the app.');
  String ytdlpUpdateHint(String? version) => _t(
      'À faire si les téléchargements échouent. Version actuelle : ${version ?? 'inconnue'}',
      'Do this if downloads fail. Current version: ${version ?? 'unknown'}');
  String ytdlpUpToDate(String? version) => _t(
      'yt-dlp est à jour${version == null ? '' : ' ($version)'}',
      'yt-dlp is up to date${version == null ? '' : ' ($version)'}');
  String updateFailed(String reason) => _t('Mise à jour impossible : $reason', 'Update failed: $reason');

  // ── About ────────────────────────────────────────────────────────────────

  String get about => _t('À propos', 'About');
  String aboutHint(String? version) => _t(
      '${version == null ? '' : 'Version $version · '}Logiciel libre, licence GPL-3',
      '${version == null ? '' : 'Version $version · '}Free software, GPL-3 license');
  String versionLabel(String? version) => _t('Version ${version ?? 'inconnue'}', 'Version ${version ?? 'unknown'}');
  String get gplNotice => _t(
      'Mixtape est un logiciel libre : vous pouvez le redistribuer et le modifier '
          'selon les termes de la licence publique générale GNU, version 3, '
          'publiée par la Free Software Foundation. Il est distribué sans aucune garantie.',
      'Mixtape is free software: you can redistribute it and modify it under the '
          'terms of the GNU General Public License, version 3, as published by the '
          'Free Software Foundation. It comes with no warranty.');
  String get privacyPolicy => _t('Confidentialité', 'Privacy policy');
  String get privacyPolicyHint => _t(
      'Aucune donnée collectée : ni compte, ni serveur, ni traceur.',
      'No data collected: no account, no server, no trackers.');
  /// The website's privacy page, in the app's language.
  String get privacyPolicyUrl => _t(
      'https://mymixtape.app/fr/confidentialite/', 'https://mymixtape.app/privacy/');
  String get sourceCode => _t('Code source', 'Source code');
  String get licenseText => _t('Texte de la licence (GPL-3)', 'License text (GPL-3)');
  String get componentLicenses => _t('Licences des composants', 'Component licenses');
  String get componentLicensesHint => _t(
      'yt-dlp, Python, FFmpeg, Flutter et les autres briques de l\'app.',
      'yt-dlp, Python, FFmpeg, Flutter and the app\'s other building blocks.');

  // ── Connected accounts (`full` flavor) ────────────────────────────────

  String get connectedAccounts => _t('Comptes connectés', 'Connected accounts');
  String get connectedAccountsHint => _t(
      'Pour les vidéos qu\'un site réserve à ses membres.',
      'For videos a site only shows to its members.');
  String get accountsIntro => _t(
      'Certaines vidéos ne se téléchargent qu\'avec un compte. Connectez le vôtre : '
          'Mixtape ne voit jamais votre mot de passe, et ne se sert du compte que '
          'si le téléchargement sans compte est refusé.',
      'Some videos only download with an account. Connect yours: '
          'Mixtape never sees your password, and only uses the account '
          'when the download is refused without one.');
  String get connected => _t('Connecté', 'Connected');
  String get notConnected => _t('Non connecté', 'Not connected');
  String get signIn => _t('Se connecter', 'Sign in');
  String get signOut => _t('Se déconnecter', 'Sign out');
  String signInTo(String site) => _t('Se connecter à $site', 'Sign in to $site');
  String get signInToHint =>
      _t('Puis la vidéo est retentée avec votre compte', 'Then the video is retried with your account');

  // ── Tutorial ─────────────────────────────────────────────────────────────

  String get tutorialTitle => _t('Comment ajouter une vidéo', 'How to add a video');
  String get tutorialSubtitle => _t(
      'Depuis Instagram, TikTok ou toute app qui a un bouton Partager.',
      'From Instagram, TikTok or any app with a Share button.');
  String get gotIt => _t('J\'ai compris', 'Got it');
  String get tutorialAccount => _t('@uncompte', '@someaccount');
  String get tutorialVideoCaption => _t('Une vidéo à garder', 'A video worth keeping');
  String get tutorialMusic => _t('Musique', 'Music');
  String get tutorialMotivation => _t('Motivation', 'Motivation');
  String get tutorialShare => _t('Partager', 'Share');
  String get tutorialMessages => _t('Messages', 'Messages');
  String get tutorialCopy => _t('Copier', 'Copy');
  String get tutorialMore => _t('Plus', 'More');

  /// The caption of a film step: (marker, before, word in amber, after).
  (String, String, String, String) tutorialCaption(int step) => english
      ? switch (step) {
          0 => ('1 / 3', 'Tap\n', 'Share', ''),
          1 => ('2 / 3', 'Choose\n', 'Mixtape', ''),
          2 => ('3 / 3', 'Put it in\na ', 'playlist', ''),
          _ => ('DONE', 'It\'s ', 'added', '!'),
        }
      : switch (step) {
          0 => ('1 / 3', 'Touchez\n', 'Partager', ''),
          1 => ('2 / 3', 'Choisissez\n', 'Mixtape', ''),
          2 => ('3 / 3', 'Rangez-la dans\nune ', 'playlist', ''),
          _ => ('C\'EST FAIT', 'C\'est ', 'ajouté', ' !'),
        };
}
