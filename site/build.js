// Builds the landing page, in English (/) and French (/fr/), into site/dist, with 404.html,
// robots.txt, sitemap.xml and llms.txt next to it.
//   node site/build.js              the site, as GitHub Pages serves it
//   node site/build.js --preview    one page holding both languages (#fr switches),
//                                   without <html>/<head>, to look at before publishing
// No dependencies. The text is in strings.js, the look in style.css.
const fs = require('fs');
const path = require('path');

const strings = require('./strings.js');
const { hiddenScreen, carScreen } = require('./screens.js');

// To update at each release. `sha256` is the APK's digest, as GitHub shows it on the release
// (gh release view <tag> --json assets); `date` is the release's publication date.
const release = {
  version: '1.0.0',
  date: '2026-12-01',
  apk: 'https://github.com/emllegrand/mixtape/releases/download/v1.0.0/mixtape-1.0.0.apk',
  sha256: '03c4aa2a95c468b35c9e1d669a2598e1f9dccdf560ae9157afa957a3c1edad40',
  size: { en: '68 MB', fr: '68 Mo' },
};
const repo = 'https://github.com/emllegrand/mixtape';
const siteUrl = 'https://mymixtape.app/';
// Visit counts: GoatCounter, no cookies and no personal data, so no consent banner. The footer says so.
const stats = `<script data-goatcounter="https://mymixtape.goatcounter.com/count" async src="https://gc.zgo.at/count.js"></script>`;
// What Obtainium is and where to get it. (The README badge uses the deep link that opens the app;
// here most visitors won't have it installed, and that link would lead them nowhere.)
const obtainium = 'https://obtainium.imranr.dev';

const here = __dirname;
const out = path.join(here, 'dist');
const css = fs.readFileSync(path.join(here, 'style.css'), 'utf8');
const js = fs.readFileSync(path.join(here, 'script.js'), 'utf8');
const fonts =
  '<link rel="preconnect" href="https://fonts.googleapis.com">' +
  '<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>' +
  '<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Archivo:wdth,wght@62..125,400..900&display=swap">';

const esc = (text) => text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const call = (value, arg) => (typeof value === 'function' ? value(arg) : value);

const logo = `<svg viewBox="112 134 288 244" aria-hidden="true"><g fill="currentColor">
<rect x="124" y="146" width="32" height="220" rx="16"/><rect x="182" y="168" width="32" height="176" rx="16"/>
<rect x="240" y="190" width="32" height="132" rx="16"/><rect x="298" y="212" width="32" height="88" rx="16"/>
<rect x="356" y="234" width="32" height="44" rx="16"/></g></svg>`;
const arrow = `<svg viewBox="0 0 28 28" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M14 4v15M7.5 13l6.5 6.5 6.5-6.5M6 24h16"/></svg>`;

/** The page's content for one language. `assets` is the path to the assets folder, `otherHref` the other language. */
function body(t, { assets, otherHref }) {
  const size = release.size[t.code];
  // Clicks are counted as "download-top" and "download-bottom" (GoatCounter events).
  const button = (where) => `<a class="btn" href="${release.apk}" data-goatcounter-click="download-${where}" data-goatcounter-title="Download APK (${where})">${arrow}<span>${esc(t.download)}<small>${esc(t.downloadNote(size))}</small></span></a>`;
  const ticker = t.sites.map((site) => `<span>${esc(site)}</span>`).join('');
  return `
<header class="hero">
  <div class="top wrap">
    <a class="brand" href="${repo}">${logo}Mixtape</a>
    <nav class="top-links">
      <a class="gh" href="${repo}">${esc(t.github)}</a>
      <a class="lang" href="${otherHref}" hreflang="${t.code === 'en' ? 'fr' : 'en'}">${esc(t.otherLang)}</a>
    </nav>
  </div>
  <div class="wrap">
    <h1 class="d">${t.h1.map((line) => `<span>${esc(line)}</span>`).join(' ')}</h1>
    <div class="hero-grid">
      <div>
        <p class="lede">${esc(t.lede)}</p>
        <div class="cta">${button('top')}<a class="link" href="${repo}">${esc(t.seeCode)}</a></div>
        <p class="fine">${esc(t.fine)}</p>
      </div>
      <div class="art">
        <img src="${assets}hero.webp" width="1400" height="964" fetchpriority="high" alt="${esc(t.heroAlt)}">
      </div>
    </div>
  </div>
</header>

<main>
<section class="why">
  <div class="wrap">
    <h2 class="d">${t.whatIsTitle.map((line) => `<span>${esc(line)}</span>`).join(' ')}</h2>
    <div><p class="big">${esc(t.definition[0])}</p>
      <p>${esc(t.definition.slice(1).join(' '))}</p></div>
  </div>
  <div class="wrap">
    <h2 class="d">${t.whyTitle.map((line) => `<span>${esc(line)}</span>`).join(' ')}</h2>
    <div>${t.why.map((p, i) => `<p${i === 0 ? ' class="big"' : ''}>${esc(p)}</p>`).join('\n      ')}</div>
  </div>
</section>

<div class="ticker d" aria-hidden="true"><div>${ticker}${ticker}</div></div>

<section class="how">
  <div class="wrap">
    <h2 class="d">${esc(t.howTitle)}</h2>
    <div class="phone">
      <video src="${assets}demo.mp4" poster="${assets}demo-poster.jpg" controls muted loop playsinline preload="none" aria-label="${esc(t.demoAlt)}"></video>
    </div>
    <ol class="steps">
      ${t.steps.map(([title, text]) => `<li><h3 class="d">${esc(title)}</h3><p>${esc(text)}</p><div class="bar"><b></b></div></li>`).join('\n      ')}
    </ol>
  </div>
</section>

<section class="reveal">
  <div class="layer under"><div class="wrap">
    <div class="txt"><h2 class="d">${esc(t.hidden.title)}</h2><p class="lead">${esc(t.hidden.lead)}</p><p>${esc(t.hidden.more)}</p></div>
    <div class="ph">${hiddenScreen(assets)}</div>
  </div></div>
  <div class="layer over"><div class="wrap">
    <div class="txt"><h2 class="d">${esc(t.hidden.mineTitle)}</h2><p class="lead">${esc(t.hidden.mineLead)}</p></div>
    <div class="ph"><img src="${assets}shot-1.webp" alt=""></div>
  </div></div>
  <div class="grip" role="slider" tabindex="0" aria-label="${esc(t.hidden.grip)}" aria-valuemin="8" aria-valuemax="92" aria-valuenow="56"></div>
</section>
<div class="reveal-note"><p class="wrap">${esc(t.hidden.lead)} ${esc(t.hidden.more)}</p></div>

<section class="carband">
  <div class="wrap two">
    <div><h2 class="d">${esc(t.car.title)}</h2><p class="lead">${esc(t.car.lead)}</p><p>${esc(t.car.more)}</p></div>
    <div class="plug">
      <div class="ph"><img src="${assets}shot-4.webp" alt=""></div>
      <svg class="cable-h" viewBox="0 0 200 90" preserveAspectRatio="none" aria-hidden="true"><path d="M0 45 C 60 45 60 15 100 15 S 140 75 200 45" fill="none" stroke="#15171c" stroke-width="5" stroke-linecap="round" vector-effect="non-scaling-stroke"/></svg>
      <svg class="cable-v" viewBox="0 0 100 84" preserveAspectRatio="none" aria-hidden="true"><path d="M25 0 C 25 30 44 26 44 42 S 62 56 62 84" fill="none" stroke="#15171c" stroke-width="5" stroke-linecap="round" vector-effect="non-scaling-stroke"/></svg>
      ${carScreen(assets, esc(t.car.alt))}
    </div>
  </div>
</section>

<section class="what">
  <div class="wrap">
    <h2 class="d">${esc(t.whatTitle)}</h2>
    <div class="shots">
      ${t.shots.map((caption, i) => `<figure><img src="${assets}shot-${i + 1}.webp" width="600" height="1237" loading="lazy" alt="${esc(caption)}"><figcaption>${esc(caption)}</figcaption></figure>`).join('\n      ')}
    </div>
    <dl class="rows">
      ${t.features.map(([title, text]) => `<div><dt class="d">${esc(title)}</dt><dd>${esc(text)}</dd></div>`).join('\n      ')}
    </dl>
  </div>
</section>

<section class="install">
  <div class="wrap">
    <h2 class="d">${esc(t.installTitle)}</h2>
    <ol>
      ${t.install.map(([title, text]) => `<li><h3 class="d">${esc(title)}</h3><p>${esc(call(text, size))}</p></li>`).join('\n      ')}
    </ol>
    <div class="cta">${button('bottom')}</div>
    <p class="notes">${esc(t.installNotes)} <a class="link" href="${obtainium}">${esc(t.obtainium)}</a>.</p>
  </div>
</section>
</main>

<footer class="foot">
  <div class="wrap">
    <div>
      <p>${esc(t.footAbout)}</p>
      <small>${esc(t.footLegal)}</small>
    </div>
    <nav>
      <a href="${repo}">${esc(t.links.source)}</a>
      <a href="${repo}/releases">${esc(t.links.releases)}</a>
      <a href="${repo}/issues">${esc(t.links.issues)}</a>
      <a href="${repo}/blob/main/LICENSE">${esc(t.links.license)} GPL-3.0</a>
      <a href="${otherHref}">${esc(t.otherLang)}</a>
    </nav>
  </div>
  <div class="sign d" aria-hidden="true">Mixtape</div>
</footer>`;
}

const urls = { en: siteUrl, fr: `${siteUrl}fr/` };

/** Schema.org data describing the app and the site, for search engines. Only facts the page also states. */
function structuredData(t) {
  const data = {
    '@context': 'https://schema.org',
    '@graph': [
      {
        '@type': 'WebSite',
        '@id': `${siteUrl}#website`,
        url: urls[t.code],
        name: 'Mixtape',
        inLanguage: t.code,
      },
      {
        '@type': 'SoftwareApplication',
        '@id': `${siteUrl}#app`,
        name: 'Mixtape',
        url: urls[t.code],
        description: t.definition.join(' '),
        applicationCategory: 'MultimediaApplication',
        operatingSystem: 'Android 14 or later',
        softwareRequirements: t.code === 'fr' ? 'Android 14 ou plus récent, téléphone 64 bits' : 'Android 14 or later, 64-bit phone',
        softwareVersion: release.version,
        datePublished: release.date,
        downloadUrl: release.apk,
        fileSize: release.size.en.replace(' ', ''),
        inLanguage: ['en', 'fr'],
        isAccessibleForFree: true,
        offers: { '@type': 'Offer', price: '0', priceCurrency: 'EUR' },
        license: 'https://www.gnu.org/licenses/gpl-3.0.html',
        image: `${siteUrl}assets/og.png`,
        screenshot: [1, 2, 3, 4].map((i) => `${siteUrl}assets/shot-${i}.webp`),
        featureList: t.featureList,
        sameAs: [repo],
      },
    ],
  };
  // Inside <script>, only "</" could end the element early.
  return JSON.stringify(data, null, 1).replace(/<\//g, '<\\/');
}

/** A complete page, as served. */
function page(t, { assets, otherHref, url }) {
  const other = t.code === 'en' ? 'fr' : 'en';
  return `<!doctype html>
<html lang="${t.code}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${esc(t.title)}</title>
<meta name="description" content="${esc(t.description)}">
<link rel="canonical" href="${url}">
<link rel="alternate" hreflang="en" href="${urls.en}">
<link rel="alternate" hreflang="fr" href="${urls.fr}">
<link rel="alternate" hreflang="x-default" href="${urls.en}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Mixtape">
<meta property="og:locale" content="${t.locale}">
<meta property="og:locale:alternate" content="${strings[other].locale}">
<meta property="og:title" content="${esc(t.ogTitle)}">
<meta property="og:description" content="${esc(t.description)}">
<meta property="og:url" content="${url}">
<meta property="og:image" content="${siteUrl}assets/og.png">
<meta property="og:image:width" content="1280">
<meta property="og:image:height" content="640">
<meta property="og:image:alt" content="${esc(t.ogImageAlt)}">
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#ffb020">
<link rel="icon" href="${assets}mixtape.svg" type="image/svg+xml">
${fonts}
<script type="application/ld+json">
${structuredData(t)}
</script>
<style>
${css}</style>
</head>
<body>
${body(t, { assets, otherHref })}
<script>
${js}</script>
${stats}
</body>
</html>
`;
}

/** The page GitHub Pages serves for any missing address, in both languages. Its links are absolute: it can be served at any depth. */
function notFoundPage() {
  const part = (t) => `<div lang="${t.code}"><h1 class="d">${esc(t.notFound.title)}</h1><p class="lede">${esc(t.notFound.text)}</p>
    <div class="cta"><a class="btn" href="${urls[t.code]}"><span>${esc(t.notFound.home)}</span></a></div></div>`;
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${esc(strings.en.notFound.title)} · Mixtape</title>
<meta name="robots" content="noindex">
<meta name="theme-color" content="#ffb020">
<link rel="icon" href="/assets/mixtape.svg" type="image/svg+xml">
${fonts}
<style>
${css}
.lost { min-height: 100vh; padding-bottom: 72px; }
.lost-grid { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 48px clamp(24px, 5vw, 80px); }
.lost h1 { font-size: clamp(44px, 7vw, 96px); }
.lost .lede { margin-top: 18px; }
.lost .btn { padding-left: 28px; }
@media (max-width: 860px) { .lost-grid { grid-template-columns: minmax(0, 1fr); } }
</style>
</head>
<body>
<header class="hero lost">
  <div class="top wrap"><a class="brand" href="/">${logo}Mixtape</a></div>
  <div class="wrap lost-grid">${part(strings.en)}${part(strings.fr)}</div>
</header>
${stats}
</body>
</html>
`;
}

const robots = `User-agent: *
Allow: /

Sitemap: ${siteUrl}sitemap.xml
`;

/** Every indexable page, each with its translations. No <lastmod>: a build date would not be a real change date. */
function sitemap() {
  const alternates = Object.entries(urls)
    .map(([code, href]) => `    <xhtml:link rel="alternate" hreflang="${code}" href="${href}"/>`)
    .concat(`    <xhtml:link rel="alternate" hreflang="x-default" href="${urls.en}"/>`)
    .join('\n');
  const entries = Object.values(urls).map((loc) => `  <url>\n    <loc>${loc}</loc>\n${alternates}\n  </url>`).join('\n');
  return `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">
${entries}
</urlset>
`;
}

/** A plain summary for AI tools (llmstxt.org), from the same facts as the page. */
function llms() {
  const t = strings.en;
  return `# Mixtape

> ${t.definition.join(' ')}

Mixtape is an Android app. You share a video from any app (Instagram, TikTok, YouTube or another site yt-dlp supports) and pick a playlist in Android's share menu; Mixtape downloads it on the phone, in the background, and files it in that playlist. The playlists play back to back with the screen off. The app is in English and French.

## Key facts

- Platform: Android 14 or later, 64-bit phones. No iPhone version.
- Price: free. License: GPL-3.0. Source code on GitHub.
- No ads, no trackers, no account to create, no server: downloads happen on the phone, with yt-dlp, which the app keeps up to date.
- Media are stored locally, as ordinary files in the phone's folders.
- Current version: ${release.version} (${release.date}), an APK of ${release.size.en} distributed on GitHub. Not on Google Play for now. Updates can be followed with Obtainium.
- APK SHA-256: ${release.sha256}

## Features

${t.featureList.map((feature) => `- ${feature}`).join('\n')}
- Optional connected Instagram, TikTok or Vimeo account, for videos only members can see. The user signs in on the site's own page; Mixtape keeps only the session cookies, on the phone, and never sees the password.

## Limits

- Android only, version 14 or later.
- A site can refuse a download or change in a way that breaks it until yt-dlp is updated.
- Not supported: whole playlists from a site, live streams, DRM-protected sites.

## Links

- [Website](${urls.en}) ([French](${urls.fr}))
- [Download the APK](${release.apk})
- [Source code](${repo})
- [All versions](${repo}/releases)
- [Report a problem](${repo}/issues)

## Use

Download only what you have the right to keep, and respect the terms of the sites you use. Mixtape is not affiliated with Instagram, TikTok, YouTube, Vimeo or any other site.
`;
}

function copyAssets() {
  const to = path.join(out, 'assets');
  fs.mkdirSync(to, { recursive: true });
  for (const name of fs.readdirSync(path.join(here, 'assets'))) {
    fs.copyFileSync(path.join(here, 'assets', name), path.join(to, name));
  }
}

fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(path.join(out, 'fr'), { recursive: true });
copyAssets();

if (process.argv.includes('--preview')) {
  const part = (t, hidden) =>
    `<div data-lang="${t.code}" lang="${t.code}"${hidden ? ' hidden' : ''}>${body(t, { assets: 'assets/', otherHref: t.code === 'en' ? '#fr' : '#en' })}</div>`;
  const switcher = `{
  const show = () => {
    const lang = location.hash === '#fr' ? 'fr' : 'en';
    for (const part of document.querySelectorAll('[data-lang]')) {
      part.hidden = part.dataset.lang !== lang;
      const video = part.querySelector('video');
      if (video && part.hidden) video.pause();
    }
    window.scrollTo(0, 0);
  };
  window.addEventListener('hashchange', show);
  show();
}`;
  fs.writeFileSync(
    path.join(out, 'index.html'),
    `<title>Mixtape landing page</title>
<meta name="claude:viewport-fit-sides" content="cover">
${fonts}
<style>
${css}</style>
${part(strings.en, false)}
${part(strings.fr, true)}
<script>
${js}
${switcher}</script>
`,
  );
  console.log('preview: site/dist/index.html (both languages)');
} else {
  fs.writeFileSync(path.join(out, 'index.html'), page(strings.en, { assets: 'assets/', otherHref: 'fr/', url: siteUrl }));
  fs.writeFileSync(path.join(out, 'fr', 'index.html'), page(strings.fr, { assets: '../assets/', otherHref: '../', url: `${siteUrl}fr/` }));
  fs.writeFileSync(path.join(out, '404.html'), notFoundPage());
  fs.writeFileSync(path.join(out, 'robots.txt'), robots);
  fs.writeFileSync(path.join(out, 'sitemap.xml'), sitemap());
  fs.writeFileSync(path.join(out, 'llms.txt'), llms());
  console.log('site: site/dist (index.html, fr/index.html, 404.html, robots.txt, sitemap.xml, llms.txt)');
}
