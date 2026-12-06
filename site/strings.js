// The landing page's text, in English and French.
// Keep both languages in step: same keys, same order.

const sites = ['Instagram', 'TikTok', 'YouTube', 'Vimeo', 'SoundCloud', 'Dailymotion', 'Twitch', 'Bandcamp', 'Arte'];

module.exports = {
  en: {
    code: 'en',
    locale: 'en_US',
    // What search engines show: says what the app is. Social cards keep the slogan (ogTitle).
    title: 'Mixtape for Android: save videos, play them with the screen off',
    ogTitle: 'Mixtape: your favorite videos, as a mixtape',
    description:
      'Free, open-source Android app that saves videos from Instagram, TikTok, YouTube and 1000+ sites into playlists, to play offline with the screen off. No ads.',
    // A self-contained answer to "what is Mixtape?", for the page, the structured data and llms.txt.
    definition: [
      'Mixtape is a free, open-source Android app that saves videos from Instagram, TikTok, YouTube and 1000+ other sites into playlists on your phone.',
      'It plays them back to back, offline and with the screen off, as videos or as sound only.',
      'Everything is downloaded on the phone itself: no server, no account, no ads.',
    ],
    featureList: [
      "Save videos from Instagram, TikTok, YouTube and 1000+ sites through Android's share menu",
      'Personal playlists mixing videos from any site',
      'Playback with the screen off, with lock screen controls',
      'Offline playback of downloaded videos',
      'Audio only downloads',
      'Android Auto',
      "The hidden side: a private space for the playlists you'd rather keep to yourself. Move a playlist there and it disappears from the home screen, the share menu, the phone's gallery and the notifications. To get in, long-press the logo, then use your fingerprint.",
      'Add videos and sounds already on the phone',
      'Send a playlist to a friend as a list of links',
    ],
    ogImageAlt: 'Mixtape: your favorite videos, as a mixtape',
    otherLang: 'Français',
    github: 'GitHub',
    // The page's H1: says what the app is. The slogan under it is the big display text.
    headline: 'Mixtape, the open-source Android app that keeps your videos in playlists and plays them with the screen off',
    slogan: ['Your favorite videos,', 'as a mixtape.'],
    lede:
      'Share a reel, a TikTok or a YouTube video from any app. Mixtape downloads it to your phone, files it in a playlist, and keeps playing when you lock the screen.',
    download: 'Download for Android',
    downloadNote: (size) => `Free APK, ${size}`,
    seeCode: 'See the code on GitHub',
    fine: 'Free and open source. Android 14 or later. No account, no ads.',
    heroAlt: 'Three phones showing Mixtape: a playlist, the home screen and the audio player',

    whatIsTitle: ['What is', 'Mixtape?'],
    whyTitle: ['Why', 'I made Mixtape'],
    why: [
      'I had saved videos everywhere: a few playlists on Instagram, others on TikTok, more on YouTube.',
      'Each time I wanted to hear one, I had to open the right app, find the menu where it kept my saves and scroll down to the video. And most of them I listen to more than I watch, but the sound stopped as soon as the screen went off.',
      'I wanted all of it in one app, in playlists of my own that I could start in two taps and leave playing with the phone in my pocket. So I wrote Mixtape.',
    ],

    sites: [...sites, 'and 1000 more'],

    howTitle: 'How Mixtape works',
    demoAlt: 'A reel shared from Instagram to a playlist, downloaded, then still playing with the phone locked',
    steps: [
      ['Share', "In Instagram, TikTok, YouTube or any app with a Share button, tap Share and pick a playlist. Mixtape puts your playlists right in Android's share menu."],
      ['It downloads', 'On your phone, in the background, even with the app closed. The video, or just its sound, lands straight in the playlist you picked.'],
      ['Lock the phone', 'Press play and put the phone away. The playlist keeps going, one video after the other.'],
    ],

    hidden: {
      mineTitle: 'Your mixtapes',
      mineLead: 'What anyone sees when they pick up your phone.',
      title: 'The hidden side',
      lead: "A private space for the playlists you'd rather keep to yourself.",
      more: "Move a playlist there and it disappears from the home screen, the share menu, the phone's gallery and the notifications. To get in, long-press the logo, then use your fingerprint.",
      grip: 'Drag to reveal the hidden side',
    },
    car: {
      title: 'And in the car, with Android Auto',
      lead: "Plug the phone in: your playlists are on the car's screen, through Android Auto.",
      more: 'Play one from the start, shuffle it, or resume the last one you were listening to.',
      alt: "Mixtape's playlists on a car's screen",
    },

    whatTitle: 'What Mixtape does',
    shots: ['Home: your mixtapes', 'A playlist', 'The video player', 'Audio only'],
    features: [
      ['1000+ sites', 'Mixtape runs yt-dlp on your phone, the engine behind most video downloaders, and keeps it up to date by itself.'],
      ['Just the sound', 'Keep only the audio of a video. Audio tracks get their own screen, with a round cover and a progress ring.'],
      ['Screen off', 'Playback continues with the phone locked, with the controls on the lock screen.'],
      ['Your covers', "Pick one of its videos as a playlist's cover, or any image from your phone."],
      ['What you already have', 'Add videos and sounds that are already on your phone. Move them into Mixtape, or leave them where they are: Mixtape never moves or deletes a linked file.'],
      ['Send a mixtape', 'Send a playlist to a friend as a plain message with the links. If they have Mixtape, it rebuilds the same playlist on their phone.'],
      ['Members-only videos', "Connect an Instagram, TikTok or Vimeo account for videos only members can see. You sign in on the site's own page: Mixtape never sees your password."],
      ['No server, no account', "Mixtape downloads on your phone and keeps everything there: no server of ours, no account to create, no ads, no trackers. It only talks to the sites you download from, and to GitHub to keep yt-dlp up to date. Your downloads are ordinary files in your phone's folders."],
    ],

    installTitle: 'Install Mixtape in a minute',
    install: [
      ['Download the APK', (size) => `Tap the button below on your Android phone. The file is ${size}.`],
      ['Open it', 'Android asks whether your browser may install apps. Allow it: that question comes up for every app from outside Google Play.'],
      ['Share your first video', 'Open any video app, tap Share and choose Mixtape. A short film in the app shows you how.'],
    ],
    installNotes:
      "You need Android 14 or later on a 64-bit phone. Mixtape isn't on Google Play for now, and it doesn't update itself: to be told about new versions, add it to",
    obtainium: 'Obtainium',
    installMore: 'Fingerprints, permissions and updates: the Install page.',

    footAbout:
      "Mixtape is free software, under the GPL-3.0 license. I built it with Claude Code, Anthropic's AI coding tool: I decided what the app does and how it looks, and tested every version on my phone; Claude Code wrote most of the code.",
    footLegal:
      'Please download only what you have the right to keep, and respect the terms of the sites you use. Mixtape is not affiliated with Instagram, TikTok, YouTube, Vimeo or any other site. This site counts its visits with GoatCounter, without cookies or personal data.',
    links: { source: 'Source code', releases: 'All versions', issues: 'Report a problem', license: 'License' },
    notFound: { title: 'Page not found', text: "There's nothing at this address.", home: 'Back to Mixtape' },
  },

  fr: {
    code: 'fr',
    locale: 'fr_FR',
    title: 'Mixtape pour Android : gardez vos vidéos, écoutez-les écran éteint',
    ogTitle: 'Mixtape : vos vidéos préférées, en mixtape',
    description:
      "App Android gratuite et libre : gardez les vidéos d'Instagram, TikTok, YouTube et 1000 autres sites en playlists, à écouter hors ligne, écran éteint. Sans pub.",
    definition: [
      "Mixtape est une application Android gratuite et libre qui enregistre les vidéos d'Instagram, de TikTok, de YouTube et de plus de 1000 autres sites dans des playlists, sur votre téléphone.",
      'Elle les enchaîne hors ligne et écran éteint, en vidéo ou en son seul.',
      'Tout se télécharge sur le téléphone lui-même : ni serveur, ni compte, ni pub.',
    ],
    featureList: [
      "Enregistrer les vidéos d'Instagram, TikTok, YouTube et plus de 1000 sites depuis le menu de partage d'Android",
      "Des playlists à soi, qui mélangent les vidéos de n'importe quel site",
      "Lecture écran éteint, avec les commandes sur l'écran de verrouillage",
      'Lecture hors ligne des vidéos téléchargées',
      'Téléchargement du son seul',
      'Android Auto',
      "La face B : un espace privé pour les playlists que vous préférez garder pour vous. Passez-y une playlist : elle disparaît de l'accueil, du menu de partage, de la galerie du téléphone et des notifications. Pour y entrer, appuyez longuement sur le logo, puis utilisez votre empreinte.",
      'Ajouter des vidéos et des sons déjà sur le téléphone',
      "Envoyer une playlist à quelqu'un sous forme de liste de liens",
    ],
    ogImageAlt: 'Mixtape : vos vidéos préférées, en mixtape',
    otherLang: 'English',
    github: 'GitHub',
    headline: "Mixtape, l'app Android libre qui garde vos vidéos en playlists et les joue écran éteint",
    slogan: ['Vos vidéos préférées,', 'en mixtape.'],
    lede:
      "Partagez un reel, un TikTok ou une vidéo YouTube depuis n'importe quelle app. Mixtape la télécharge sur votre téléphone, la range dans une playlist et continue de jouer quand vous verrouillez l'écran.",
    download: 'Télécharger pour Android',
    downloadNote: (size) => `APK gratuit, ${size}`,
    seeCode: 'Voir le code sur GitHub',
    fine: 'Gratuit et libre. Android 14 ou plus récent. Sans compte, sans pub.',
    heroAlt: "Trois téléphones avec Mixtape : une playlist, l'accueil et le lecteur audio",

    whatIsTitle: ["Qu'est-ce que", 'Mixtape ?'],
    whyTitle: ['Pourquoi', 'Mixtape ?'],
    why: [
      "J'avais des vidéos enregistrées partout : quelques playlists sur Instagram, d'autres sur TikTok, d'autres encore sur YouTube.",
      "Chaque fois que je voulais en écouter une, il fallait ouvrir la bonne app, retrouver le menu où elle rangeait mes enregistrements et faire défiler jusqu'à la vidéo. Et la plupart, je les écoute plus que je ne les regarde, mais le son coupait dès que l'écran s'éteignait.",
      "Je voulais tout au même endroit, dans des playlists à moi, à lancer en deux gestes et à laisser jouer téléphone dans la poche. Alors j'ai écrit Mixtape.",
    ],

    sites: [...sites, 'et 1000 autres'],

    howTitle: 'Comment marche Mixtape',
    demoAlt: "Un reel partagé depuis Instagram vers une playlist, téléchargé, puis qui continue de jouer téléphone verrouillé",
    steps: [
      ['Partagez', "Dans Instagram, TikTok, YouTube ou toute app qui a un bouton Partager, touchez Partager et choisissez une playlist. Mixtape place vos playlists directement dans le menu de partage d'Android."],
      ['Ça télécharge', "Sur votre téléphone, en arrière-plan, même app fermée. La vidéo, ou seulement le son, arrive directement dans la playlist que vous avez choisie."],
      ['Verrouillez le téléphone', "Lancez la lecture et rangez le téléphone. La playlist continue, une vidéo après l'autre."],
    ],

    hidden: {
      mineTitle: 'Vos mixtapes',
      mineLead: 'Ce que voit quiconque prend votre téléphone.',
      title: 'La face B',
      lead: 'Un espace privé pour les playlists que vous préférez garder pour vous.',
      more: "Passez-y une playlist : elle disparaît de l'accueil, du menu de partage, de la galerie du téléphone et des notifications. Pour y entrer, appuyez longuement sur le logo, puis utilisez votre empreinte.",
      grip: 'Faites glisser pour révéler la face B',
    },
    car: {
      title: 'Et en voiture, avec Android Auto',
      lead: "Branchez le téléphone : vos playlists sont sur l'écran de la voiture, grâce à Android Auto.",
      more: 'Lancez-en une du début ou en aléatoire, ou reprenez la dernière écoutée.',
      alt: "Les playlists de Mixtape sur l'écran d'une voiture",
    },

    whatTitle: 'Ce que fait Mixtape',
    shots: ['Accueil : vos mixtapes', 'Une playlist', 'Le lecteur vidéo', 'Son seul'],
    features: [
      ['Plus de 1000 sites', "Mixtape fait tourner yt-dlp sur votre téléphone, le moteur de la plupart des téléchargeurs de vidéos, et le met à jour toute seule."],
      ['Juste le son', "Gardez seulement le son d'une vidéo. Les sons ont leur propre écran, avec une pochette ronde et un anneau de progression."],
      ['Écran éteint', "La lecture continue téléphone verrouillé, avec les commandes sur l'écran de verrouillage."],
      ['Vos pochettes', "Choisissez une vidéo de la playlist comme couverture, ou n'importe quelle image de votre téléphone."],
      ['Ce que vous avez déjà', "Ajoutez des vidéos et des sons déjà présents sur votre téléphone. Déplacez-les dans Mixtape ou laissez-les à leur place : Mixtape ne déplace et ne supprime jamais un fichier lié."],
      ['Envoyez une mixtape', "Envoyez une playlist à quelqu'un sous la forme d'un simple message avec les liens. S'il a Mixtape, la même playlist se reconstruit sur son téléphone."],
      ['Vidéos réservées aux membres', "Connectez un compte Instagram, TikTok ou Vimeo pour les vidéos réservées aux membres. Vous vous identifiez sur la page du site : Mixtape ne voit jamais votre mot de passe."],
      ['Ni serveur, ni compte', "Mixtape télécharge sur votre téléphone et garde tout dessus : pas de serveur à nous, pas de compte à créer, ni pub ni traceur. Elle ne parle qu'aux sites d'où vous téléchargez, et à GitHub pour tenir yt-dlp à jour. Vos téléchargements sont des fichiers ordinaires, dans les dossiers de votre téléphone."],
    ],

    installTitle: 'Installer Mixtape en une minute',
    install: [
      ["Téléchargez l'APK", (size) => `Touchez le bouton ci-dessous depuis votre téléphone Android. Le fichier pèse ${size}.`],
      ['Ouvrez-le', "Android demande si votre navigateur peut installer des apps. Autorisez-le : cette question apparaît pour toute app qui ne vient pas de Google Play."],
      ['Partagez votre première vidéo', "Ouvrez une app de vidéos, touchez Partager et choisissez Mixtape. Un petit film dans l'app vous montre comment faire."],
    ],
    installNotes:
      "Il faut Android 14 ou plus récent, sur un téléphone 64 bits. Mixtape n'est pas sur Google Play pour l'instant, et ne se met pas à jour toute seule : pour être prévenu des nouvelles versions, ajoutez-la à",
    obtainium: 'Obtainium',
    installMore: 'Empreintes, autorisations et mises à jour : la page Installer.',

    footAbout:
      "Mixtape est un logiciel libre, sous licence GPL-3.0. Je l'ai construite avec Claude Code, l'outil de programmation par IA d'Anthropic : j'ai décidé de ce que fait l'app et de son apparence, et testé chaque version sur mon téléphone ; Claude Code a écrit l'essentiel du code.",
    footLegal:
      "Ne téléchargez que ce que vous avez le droit de conserver, et respectez les conditions des sites que vous utilisez. Mixtape n'est affiliée ni à Instagram, ni à TikTok, ni à YouTube, ni à Vimeo, ni à aucun autre site. Ce site compte ses visites avec GoatCounter, sans cookie ni donnée personnelle.",
    links: { source: 'Code source', releases: 'Toutes les versions', issues: 'Signaler un problème', license: 'Licence' },
    notFound: { title: 'Page introuvable', text: "Il n'y a rien à cette adresse.", home: 'Retour à Mixtape' },
  },
};
