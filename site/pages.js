// The text of the pages other than the home page (Install, Privacy, Questions), in English and French.
// Keep both languages in step: same pages, same blocks, same order.
//
// Each page is a function of `f`, the facts build.js knows (release, signing certificate, links).
// Its `blocks` are rendered in order: { h2, id }, { p }, { ul }, { ol }, { dl: [[term, text]] }, { button }.
// In any text, [words](address) is a link and `words` is code. An address starting with @ is
// another page of the site, in the same language: @install, @privacy, @faq, @home (with an optional #anchor).

const hiddenSide = {
  en: "a private space for the playlists you'd rather keep to yourself. Move a playlist there and it disappears from the home screen, the share menu, the phone's gallery and the notifications. To get in, long-press the logo, then use your fingerprint.",
  fr: "un espace privé pour les playlists que vous préférez garder pour vous. Passez-y une playlist : elle disparaît de l'accueil, du menu de partage, de la galerie du téléphone et des notifications. Pour y entrer, appuyez longuement sur le logo, puis utilisez votre empreinte.",
};

const githubPrivacy = {
  en: 'https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement',
  fr: 'https://docs.github.com/fr/site-policy/privacy-policies/github-general-privacy-statement',
};
const goatcounter = 'https://www.goatcounter.com';

module.exports = {
  en: {
    install: (f) => ({
      slug: 'install/',
      nav: 'Install',
      title: 'Install Mixtape: APK download, checksums and permissions',
      description: `How to install Mixtape ${f.release.version} on Android, check the APK's SHA-256 and signing certificate, see what each permission is for, and get updates.`,
      h1: 'Install Mixtape',
      lede: 'Mixtape is an APK published on GitHub, next to its source code. Here is how to install it, how to check the file, and what each Android permission is for.',
      blocks: [
        { h2: 'What you need', id: 'requirements' },
        { p: 'An Android phone running Android 14 or later, with a 64-bit processor. There is no iPhone version.' },
        { h2: 'Install it', id: 'steps' },
        {
          ol: [
            `On your phone, download the APK (${f.release.size.en}) with the button below.`,
            "Open the file. Android asks whether your browser may install apps: allow it. That question comes up for every app that doesn't come from Google Play.",
            'Open Mixtape, then share a video to it from any app. A short film in the app shows you how.',
          ],
        },
        { button: true },
        { p: "Mixtape isn't on Google Play for now." },
        { h2: 'Check the file', id: 'check' },
        { p: `Each version is built from the public source code and published on [GitHub](${f.repo}/releases). To be sure your file is the one that was published, compare its SHA-256 fingerprint with this one.` },
        {
          dl: [
            ['Version', `${f.release.version}, published on ${f.date.en}`],
            ['File', `\`${f.file}\`, ${f.release.size.en}`],
            ['APK SHA-256', `\`${f.release.sha256}\``],
            ['Signed by', `\`${f.signing.dn}\``],
            ['Certificate SHA-256', `\`${f.signing.sha256}\``],
          ],
        },
        { p: `On a computer: \`sha256sum ${f.file}\` on Linux, \`shasum -a 256 ${f.file}\` on macOS, \`Get-FileHash ${f.file}\` in Windows PowerShell. GitHub shows the same fingerprint next to the file on the release page. To see the certificate, \`apksigner verify --print-certs ${f.file}\`, from the Android SDK.` },
        { p: "Every version is signed with the same certificate. Android installs an update only if it carries the same signature as the app already on your phone, so a file signed by someone else can't replace Mixtape." },
        { h2: 'Permissions', id: 'permissions' },
        { p: 'Mixtape asks only for what it uses. These are all the permissions in the APK, and what each one is for.' },
        {
          dl: [
            ['Internet, network state', 'Download videos, and wait for a connection when there is none.'],
            ['Notifications', 'Follow downloads, learn when one fails, and control playback from the lock screen. Android asks you first.'],
            ['Foreground service for media playback, wake lock', 'Keep playing with the screen off.'],
            ['User-initiated jobs', 'Keep downloading after you close the app.'],
            ['Biometrics', "Open the hidden side with your fingerprint, or your phone's PIN. Android checks it: Mixtape never sees your fingerprint."],
            ['Read videos and audio, selected photos and videos', 'Show the videos and sounds already on your phone when you add them with the + button. Android asks you first, and lets you allow only some of them.'],
            ['Media management', 'Used only if you allow it, through the “Move without confirmation” option: Mixtape can then move a file into its folders without Android asking each time.'],
          ],
        },
        { p: "Nothing else: no location, contacts, camera, microphone or phone calls. The APK also declares `com.intee.mixtape.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`, which Android's own libraries add so that other apps can't send messages to Mixtape's internal parts." },
        { h2: 'Updates', id: 'updates' },
        { p: `Mixtape doesn't update itself. To be told about new versions and install them in one tap, add it to [Obtainium](${f.obtainium}) with the address \`${f.repo}\`. You can also follow the [releases on GitHub](${f.repo}/releases).` },
        { p: 'yt-dlp, the engine that downloads, does update itself inside the app: at most once a day, before a download, and straight away when a download breaks because a site has changed.' },
        { h2: 'Android Auto', id: 'android-auto' },
        { p: "Android Auto hides apps that don't come from Google Play until you allow them, once. On the phone, open Android Auto's settings, tap “Version” ten times to turn on developer mode, then in the ⋮ menu open “Developer settings” and tick “Unknown sources”. Mixtape then shows up among the car's music apps." },
      ],
    }),

    privacy: (f) => ({
      slug: 'privacy/',
      nav: 'Privacy',
      title: 'Mixtape privacy: what stays on your phone, what leaves it',
      description: 'Mixtape has no server and no account. What stays on your phone, what goes out and where, how connected accounts work, and what this website counts.',
      h1: 'Privacy',
      lede: 'Mixtape has no server and no account. What you download stays on your phone. This page says exactly what goes out, and where.',
      blocks: [
        { h2: 'On your phone', id: 'phone' },
        { p: "Your playlists, their order, their covers and your settings are in the app's private folder, which other apps can't read. Downloaded videos and sounds are ordinary files in the `Movies/Mixtape` and `Music/Mixtape` folders: you can see them, copy them or back them up like any other file. The “Hide media from the gallery” setting moves them to folders the gallery doesn't show." },
        { p: `The hidden side is ${hiddenSide.en} Its files always stay out of the gallery. Mixtape has no code of its own for it: Android's unlock sheet opens it, and Mixtape never sees your fingerprint.` },
        { h2: 'What leaves your phone', id: 'network' },
        {
          ul: [
            "When you share a video to Mixtape, it downloads it from the site it comes from, as your browser would. That site sees your phone's IP address, as for any visit.",
            'At most once a day, before a download, Mixtape asks GitHub whether yt-dlp, its download engine, has a new version, and downloads it if so.',
            'When you send a mixtape to someone, the message with the links goes through the messaging app you pick. Mixtape itself sends nothing.',
          ],
        },
        { p: "That's all. No ads, no analytics, no crash reports, no account to create. There is no Mixtape server that could receive anything." },
        { h2: 'Connected accounts', id: 'accounts' },
        { p: "Some videos are only visible to signed-in members. For those, you can connect an Instagram, TikTok or Vimeo account in Settings → Connected accounts. You sign in on the site's own page, shown inside the app: Mixtape never sees your password. It keeps only the session cookies, in its private folder, and uses them only with that site, only for a video that was refused without an account. Disconnecting deletes them." },
        { h2: 'This website', id: 'website' },
        { p: `mymixtape.app is hosted by GitHub Pages. Like any host, GitHub receives your IP address when you load a page: see [GitHub's privacy statement](${githubPrivacy.en}).` },
        { p: `Visits are counted with [GoatCounter](${goatcounter}), which sets no cookie and keeps no IP address. It records the page, the site you came from, the browser, the screen size and the country. Clicks on the download buttons are counted the same way. The fonts, images and video come from this site itself.` },
        { p: 'The download buttons lead to GitHub, where the APK is published.' },
        { h2: 'Questions', id: 'contact' },
        { p: `Ask in the [issues on GitHub](${f.repo}/issues). For a security problem, use the [private report form](${f.repo}/security/advisories/new) instead.` },
        { p: 'Last updated on 5 December 2026.' },
      ],
    }),

    faq: () => ({
      slug: 'faq/',
      nav: 'Questions',
      title: 'Mixtape FAQ: questions about the Android app',
      description: 'Is Mixtape free? Does it work on iPhone, offline, with the screen off, in the car? Which sites work, where are the files, and is the APK safe?',
      h1: 'Questions',
      lede: 'Short answers about Mixtape, limits included.',
      homeTitle: 'Questions about Mixtape',
      homeMore: 'All the questions',
      // `home: true`: also on the home page.
      questions: [
        { q: 'What is Mixtape?', a: 'Mixtape is a free, open-source Android app that saves videos from Instagram, TikTok, YouTube and 1000+ other sites into playlists on your phone. It plays them back to back, offline and with the screen off, as videos or as sound only. Everything is downloaded on the phone itself: no server, no account, no ads.' },
        { home: true, q: 'Is it really free?', a: 'Yes. No ads, no in-app purchases, no trackers. Mixtape is free software under the GPL-3.0 license, and its source code is on GitHub.' },
        { home: true, q: 'Does it work on iPhone?', a: 'No. Mixtape needs Android 14 or later, on a 64-bit phone.' },
        { home: true, q: 'Is it on Google Play?', a: 'Not for now. Mixtape is an APK published on GitHub, next to its source code. The [Install page](@install) shows how to install it and how to check the file.' },
        { q: 'How do I install it?', a: 'Download the APK from this site on your Android phone and open it. Android asks whether your browser may install apps: allow it, as for any app from outside Google Play. Then share a video from any app and pick Mixtape. Details on the [Install page](@install).' },
        { home: true, q: 'How do I get updates?', a: "Mixtape doesn't update itself. Add it to Obtainium, which installs and updates apps straight from their GitHub releases. The download engine, yt-dlp, does update itself inside the app." },
        { home: true, q: 'Is the APK safe to install?', a: 'The source code is public, and every version is published on GitHub. You can check that your file is the published one: its SHA-256 fingerprint and the fingerprint of its signing certificate are on the [Install page](@install#check), with every permission and what it is for. Mixtape has no ads and no trackers.' },
        { home: true, q: 'Which sites work?', a: 'More than 1000, through yt-dlp: Instagram, TikTok, YouTube, Vimeo, SoundCloud, Dailymotion, Twitch, Bandcamp, Arte and many others. Whole playlists from a site, live streams and DRM-protected sites are not supported. Some videos are only visible to signed-in members: for those, you can connect an Instagram, TikTok or Vimeo account.' },
        { home: true, q: 'Can I keep only the sound?', a: 'Yes. When you share a video to Mixtape, tick “Audio only”. Audio tracks get their own screen, with a round cover and a progress ring.' },
        { home: true, q: 'Does it keep playing with the screen off? Without internet?', a: 'Yes to both. A playlist keeps going with the phone locked, one video after the other, with the controls on the lock screen. What Mixtape has downloaded is on your phone, so it plays without a connection.' },
        { q: 'Can I mix Instagram, TikTok and YouTube videos in one playlist?', a: 'Yes. A playlist takes videos from any site, and videos already on your phone too.' },
        { q: 'Can I add videos I already have on my phone?', a: 'Yes, with the + button. You can move them into Mixtape, or leave them where they are: Mixtape never moves or deletes a linked file.' },
        { q: 'Can I share a playlist?', a: 'Yes. Mixtape writes a plain message with the links, in order, that you send through any messaging app. If your friend has Mixtape, they share that message to it and get the same playlist.' },
        { home: true, q: 'Does it work with Android Auto?', a: "Yes: plug the phone in and your playlists are on the car's screen. Play one from the start, shuffle it, or resume the last one you were listening to. Since Mixtape doesn't come from Google Play, Android Auto shows it only once you have ticked “Unknown sources” in its developer settings: the [Install page](@install#android-auto) explains how." },
        { q: 'What is the hidden side?', a: hiddenSide.en.charAt(0).toUpperCase() + hiddenSide.en.slice(1) },
        { home: true, q: 'Where are my videos stored? Does Mixtape collect data?', a: "On your phone, as ordinary files in the Movies and Music folders (a setting keeps them out of the gallery). Mixtape has no server and collects nothing. It only talks to the sites you download from, and to GitHub to keep yt-dlp up to date. More on the [Privacy page](@privacy)." },
        { q: 'A download failed. What now?', a: 'Mixtape tells you with a notification, and the video stays in the app with the reason. Some videos are only for signed-in members: the video\'s menu then offers “Sign in to …”, and once you are signed in it is retried with your account. Some sites refuse downloads, or change in a way that breaks them until yt-dlp catches up: Mixtape then updates yt-dlp and tries again.' },
        { q: 'What am I allowed to download?', a: 'Only what you have the right to keep. Respect the terms of the sites you use. Mixtape is not affiliated with Instagram, TikTok, YouTube, Vimeo or any other site.' },
        { q: 'Who makes Mixtape?', a: "I do, on my own: I wanted my saved videos in one place. I built Mixtape with Claude Code, Anthropic's AI coding tool. I decided what the app does and how it looks, and tested every version on my phone; Claude Code wrote most of the code. The source code is on GitHub." },
      ],
    }),
  },

  fr: {
    install: (f) => ({
      slug: 'fr/installer/',
      nav: 'Installer',
      title: 'Installer Mixtape : APK, empreintes et autorisations',
      description: `Installer Mixtape ${f.release.version} sur Android, vérifier l'empreinte SHA-256 de l'APK et son certificat, voir à quoi sert chaque autorisation, recevoir les mises à jour.`,
      h1: 'Installer Mixtape',
      lede: "Mixtape est un APK publié sur GitHub, à côté de son code source. Voici comment l'installer, comment vérifier le fichier, et à quoi sert chaque autorisation Android.",
      blocks: [
        { h2: "Ce qu'il faut", id: 'requirements' },
        { p: "Un téléphone Android 14 ou plus récent, avec un processeur 64 bits. Il n'y a pas de version iPhone." },
        { h2: "L'installer", id: 'steps' },
        {
          ol: [
            `Sur votre téléphone, téléchargez l'APK (${f.release.size.fr}) avec le bouton ci-dessous.`,
            "Ouvrez le fichier. Android demande si votre navigateur peut installer des apps : autorisez-le. Cette question apparaît pour toute app qui ne vient pas de Google Play.",
            "Ouvrez Mixtape, puis partagez-lui une vidéo depuis n'importe quelle app. Un petit film dans l'app vous montre comment faire.",
          ],
        },
        { button: true },
        { p: "Mixtape n'est pas sur Google Play pour l'instant." },
        { h2: 'Vérifier le fichier', id: 'check' },
        { p: `Chaque version est construite à partir du code source public et publiée sur [GitHub](${f.repo}/releases). Pour être sûr que votre fichier est bien celui qui a été publié, comparez son empreinte SHA-256 avec celle-ci.` },
        {
          dl: [
            ['Version', `${f.release.version}, publiée le ${f.date.fr}`],
            ['Fichier', `\`${f.file}\`, ${f.release.size.fr}`],
            ["SHA-256 de l'APK", `\`${f.release.sha256}\``],
            ['Signé par', `\`${f.signing.dn}\``],
            ['SHA-256 du certificat', `\`${f.signing.sha256}\``],
          ],
        },
        { p: `Sur un ordinateur : \`sha256sum ${f.file}\` sous Linux, \`shasum -a 256 ${f.file}\` sous macOS, \`Get-FileHash ${f.file}\` dans PowerShell sous Windows. GitHub affiche la même empreinte à côté du fichier, sur la page de la version. Pour voir le certificat : \`apksigner verify --print-certs ${f.file}\`, du SDK Android.` },
        { p: "Toutes les versions sont signées avec le même certificat. Android n'installe une mise à jour que si elle porte la même signature que l'app déjà sur votre téléphone : un fichier signé par quelqu'un d'autre ne peut pas remplacer Mixtape." },
        { h2: 'Autorisations', id: 'permissions' },
        { p: "Mixtape ne demande que ce dont elle se sert. Voici toutes les autorisations de l'APK, et à quoi sert chacune." },
        {
          dl: [
            ['Internet, état du réseau', "Télécharger les vidéos, et attendre la connexion quand il n'y en a pas."],
            ['Notifications', "Suivre les téléchargements, savoir quand l'un d'eux échoue, et piloter la lecture depuis l'écran de verrouillage. Android vous demande d'abord."],
            ['Service de premier plan pour la lecture, maintien en éveil', 'Continuer à jouer écran éteint.'],
            ["Tâches lancées par l'utilisateur", "Continuer à télécharger après la fermeture de l'app."],
            ['Biométrie', "Ouvrir la face B avec votre empreinte, ou le code du téléphone. C'est Android qui la vérifie : Mixtape ne voit jamais votre empreinte."],
            ["Lire les vidéos et l'audio, photos et vidéos choisies", "Afficher les vidéos et les sons déjà présents sur votre téléphone quand vous les ajoutez avec le bouton +. Android vous demande d'abord, et vous laisse n'en autoriser qu'une partie."],
            ['Gestion des médias', "Seulement si vous l'autorisez, avec l'option « Déplacer sans confirmation » : Mixtape peut alors déplacer un fichier dans ses dossiers sans qu'Android le demande à chaque fois."],
          ],
        },
        { p: "Rien d'autre : ni position, ni contacts, ni appareil photo, ni micro, ni appels. L'APK déclare aussi `com.intee.mixtape.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`, que les bibliothèques d'Android ajoutent pour que les autres apps ne puissent pas envoyer de messages aux parties internes de Mixtape." },
        { h2: 'Mises à jour', id: 'updates' },
        { p: `Mixtape ne se met pas à jour toute seule. Pour être prévenu des nouvelles versions et les installer en un geste, ajoutez-la à [Obtainium](${f.obtainium}) avec l'adresse \`${f.repo}\`. Vous pouvez aussi suivre les [versions sur GitHub](${f.repo}/releases).` },
        { p: "yt-dlp, le moteur qui télécharge, se met à jour tout seul dans l'app : au plus une fois par jour, avant un téléchargement, et tout de suite quand un téléchargement échoue parce qu'un site a changé." },
        { h2: 'Android Auto', id: 'android-auto' },
        { p: "Android Auto cache les apps qui ne viennent pas de Google Play tant que vous ne les avez pas autorisées, une fois pour toutes. Sur le téléphone, ouvrez les paramètres d'Android Auto, touchez dix fois « Version » pour passer en mode développeur, puis dans le menu ⋮ ouvrez « Paramètres pour les développeurs » et cochez « Sources inconnues ». Mixtape apparaît alors parmi les apps de musique de la voiture." },
      ],
    }),

    privacy: (f) => ({
      slug: 'fr/confidentialite/',
      nav: 'Confidentialité',
      title: 'Confidentialité de Mixtape : ce qui reste sur votre téléphone',
      description: "Mixtape n'a ni serveur ni compte. Ce qui reste sur votre téléphone, ce qui en sort et vers où, comment marchent les comptes connectés, ce que compte ce site.",
      h1: 'Confidentialité',
      lede: "Mixtape n'a ni serveur ni compte. Ce que vous téléchargez reste sur votre téléphone. Cette page dit exactement ce qui en sort, et vers où.",
      blocks: [
        { h2: 'Sur votre téléphone', id: 'phone' },
        { p: "Vos playlists, leur ordre, leurs pochettes et vos réglages sont dans le dossier privé de l'app, que les autres apps ne peuvent pas lire. Les vidéos et les sons téléchargés sont des fichiers ordinaires, dans les dossiers `Movies/Mixtape` et `Music/Mixtape` : vous pouvez les voir, les copier ou les sauvegarder comme n'importe quel fichier. Le réglage « Masquer les médias dans la galerie » les range dans des dossiers que la galerie n'affiche pas." },
        { p: `La face B, c'est ${hiddenSide.fr} Ses fichiers restent toujours hors de la galerie. Mixtape n'a pas de code à elle pour l'ouvrir : c'est la fenêtre de déverrouillage d'Android qui l'ouvre, et Mixtape ne voit jamais votre empreinte.` },
        { h2: 'Ce qui sort de votre téléphone', id: 'network' },
        {
          ul: [
            "Quand vous partagez une vidéo vers Mixtape, elle la télécharge depuis le site d'où elle vient, comme le ferait votre navigateur. Ce site voit l'adresse IP de votre téléphone, comme pour toute visite.",
            "Au plus une fois par jour, avant un téléchargement, Mixtape demande à GitHub si yt-dlp, son moteur de téléchargement, a une nouvelle version, et la télécharge si c'est le cas.",
            "Quand vous envoyez une mixtape à quelqu'un, le message avec les liens passe par la messagerie que vous choisissez. Mixtape elle-même n'envoie rien.",
          ],
        },
        { p: "C'est tout. Ni pub, ni mesure d'audience, ni rapport de plantage, ni compte à créer. Il n'existe aucun serveur Mixtape qui pourrait recevoir quoi que ce soit." },
        { h2: 'Comptes connectés', id: 'accounts' },
        { p: "Certaines vidéos ne sont visibles que par les membres connectés. Pour celles-là, vous pouvez connecter un compte Instagram, TikTok ou Vimeo dans Réglages → Comptes connectés. Vous vous identifiez sur la page du site, affichée dans l'app : Mixtape ne voit jamais votre mot de passe. Elle garde seulement les cookies de session, dans son dossier privé, et ne s'en sert qu'avec ce site, uniquement pour une vidéo refusée sans compte. Les déconnecter les efface." },
        { h2: 'Ce site', id: 'website' },
        { p: `mymixtape.app est hébergé par GitHub Pages. Comme tout hébergeur, GitHub reçoit votre adresse IP quand vous chargez une page : voir la [déclaration de confidentialité de GitHub](${githubPrivacy.fr}).` },
        { p: `Les visites sont comptées avec [GoatCounter](${goatcounter}), qui ne dépose aucun cookie et ne garde aucune adresse IP. Il note la page, le site d'où vous venez, le navigateur, la taille de l'écran et le pays. Les clics sur les boutons de téléchargement sont comptés de la même façon. Les polices, les images et la vidéo viennent de ce site lui-même.` },
        { p: "Les boutons de téléchargement mènent à GitHub, où l'APK est publié." },
        { h2: 'Questions', id: 'contact' },
        { p: `Posez-les dans les [tickets sur GitHub](${f.repo}/issues). Pour un problème de sécurité, utilisez plutôt le [formulaire de signalement privé](${f.repo}/security/advisories/new).` },
        { p: 'Mis à jour le 5 décembre 2026.' },
      ],
    }),

    faq: () => ({
      slug: 'fr/faq/',
      nav: 'Questions',
      title: "FAQ de Mixtape : vos questions sur l'app Android",
      description: "Mixtape est-elle gratuite ? Marche-t-elle sur iPhone, hors ligne, écran éteint, en voiture ? Quels sites, où sont les fichiers, l'APK est-il sûr ?",
      h1: 'Questions',
      lede: 'Des réponses courtes sur Mixtape, limites comprises.',
      homeTitle: 'Questions sur Mixtape',
      homeMore: 'Toutes les questions',
      questions: [
        { q: "Qu'est-ce que Mixtape ?", a: "Mixtape est une application Android gratuite et libre qui enregistre les vidéos d'Instagram, de TikTok, de YouTube et de plus de 1000 autres sites dans des playlists, sur votre téléphone. Elle les enchaîne hors ligne et écran éteint, en vidéo ou en son seul. Tout se télécharge sur le téléphone lui-même : ni serveur, ni compte, ni pub." },
        { home: true, q: "C'est vraiment gratuit ?", a: 'Oui. Ni pub, ni achat intégré, ni traceur. Mixtape est un logiciel libre sous licence GPL-3.0, et son code source est sur GitHub.' },
        { home: true, q: 'Ça marche sur iPhone ?', a: 'Non. Mixtape demande Android 14 ou plus récent, sur un téléphone 64 bits.' },
        { home: true, q: 'Mixtape est-elle sur Google Play ?', a: "Pas pour l'instant. Mixtape est un APK publié sur GitHub, à côté de son code source. La [page Installer](@install) explique comment l'installer et comment vérifier le fichier." },
        { q: "Comment l'installer ?", a: "Téléchargez l'APK depuis ce site, sur votre téléphone Android, et ouvrez-le. Android demande si votre navigateur peut installer des apps : autorisez-le, comme pour toute app qui ne vient pas de Google Play. Partagez ensuite une vidéo depuis n'importe quelle app et choisissez Mixtape. Les détails sont sur la [page Installer](@install)." },
        { home: true, q: 'Comment la mettre à jour ?', a: 'Mixtape ne se met pas à jour toute seule. Ajoutez-la à Obtainium, qui installe et met à jour les apps directement depuis leurs versions publiées sur GitHub. Le moteur de téléchargement, yt-dlp, se met à jour tout seul dans l\'app.' },
        { home: true, q: "L'APK est-il sûr ?", a: "Le code source est public, et chaque version est publiée sur GitHub. Vous pouvez vérifier que votre fichier est bien celui qui a été publié : son empreinte SHA-256 et celle de son certificat de signature sont sur la [page Installer](@install#check), avec chaque autorisation et ce à quoi elle sert. Mixtape n'a ni pub ni traceur." },
        { home: true, q: 'Quels sites marchent ?', a: "Plus de 1000, grâce à yt-dlp : Instagram, TikTok, YouTube, Vimeo, SoundCloud, Dailymotion, Twitch, Bandcamp, Arte et beaucoup d'autres. Les playlists entières d'un site, les directs et les sites protégés par DRM ne sont pas pris en charge. Certaines vidéos ne sont visibles que par les membres connectés : pour celles-là, vous pouvez connecter un compte Instagram, TikTok ou Vimeo." },
        { home: true, q: 'Peut-on garder seulement le son ?', a: 'Oui. En partageant une vidéo vers Mixtape, cochez « Audio seul ». Les sons ont leur propre écran, avec une pochette ronde et un anneau de progression.' },
        { home: true, q: 'Ça continue écran éteint ? Sans Internet ?', a: "Oui, les deux. Une playlist continue téléphone verrouillé, une vidéo après l'autre, avec les commandes sur l'écran de verrouillage. Ce que Mixtape a téléchargé est sur votre téléphone, donc ça se lit sans connexion." },
        { q: 'Peut-on mélanger Instagram, TikTok et YouTube dans une playlist ?', a: "Oui. Une playlist prend les vidéos de n'importe quel site, et aussi celles déjà sur votre téléphone." },
        { q: 'Peut-on ajouter des vidéos déjà sur le téléphone ?', a: 'Oui, avec le bouton +. Déplacez-les dans Mixtape ou laissez-les à leur place : Mixtape ne déplace et ne supprime jamais un fichier lié.' },
        { q: 'Peut-on partager une playlist ?', a: "Oui. Mixtape écrit un simple message avec les liens, dans l'ordre, à envoyer par n'importe quelle messagerie. Si votre ami a Mixtape, il partage ce message vers l'app et retrouve la même playlist." },
        { home: true, q: 'Ça marche avec Android Auto ?', a: "Oui : branchez le téléphone, vos playlists sont sur l'écran de la voiture. Lancez-en une du début ou en aléatoire, ou reprenez la dernière écoutée. Comme Mixtape ne vient pas de Google Play, Android Auto ne l'affiche qu'une fois « Sources inconnues » coché dans ses paramètres pour les développeurs : la [page Installer](@install#android-auto) explique comment." },
        { q: "C'est quoi, la face B ?", a: hiddenSide.fr.charAt(0).toUpperCase() + hiddenSide.fr.slice(1) },
        { home: true, q: 'Où sont mes vidéos ? Mixtape collecte-t-elle des données ?', a: "Sur votre téléphone, en fichiers ordinaires dans les dossiers Movies et Music (un réglage les cache de la galerie). Mixtape n'a pas de serveur et ne collecte rien. Elle ne parle qu'aux sites d'où vous téléchargez, et à GitHub pour tenir yt-dlp à jour. Plus de détails sur la [page Confidentialité](@privacy)." },
        { q: 'Un téléchargement a échoué, que faire ?', a: "Mixtape vous prévient par une notification, et la vidéo reste dans l'app avec la raison. Certaines vidéos sont réservées aux membres connectés : le menu de la vidéo propose alors « Se connecter à … », et une fois connecté, elle est retentée avec votre compte. Certains sites refusent les téléchargements, ou changent d'une façon qui les casse jusqu'à ce que yt-dlp suive : Mixtape met alors yt-dlp à jour et réessaie." },
        { q: "Qu'ai-je le droit de télécharger ?", a: "Seulement ce que vous avez le droit de conserver. Respectez les conditions des sites que vous utilisez. Mixtape n'est affiliée ni à Instagram, ni à TikTok, ni à YouTube, ni à Vimeo, ni à aucun autre site." },
        { q: 'Qui fait Mixtape ?', a: "Une seule personne : moi. Je voulais mes vidéos enregistrées au même endroit. J'ai construit Mixtape avec Claude Code, l'outil de programmation par IA d'Anthropic : j'ai décidé de ce que fait l'app et de son apparence, et testé chaque version sur mon téléphone ; Claude Code a écrit l'essentiel du code. Le code source est sur GitHub." },
      ],
    }),
  },
};
