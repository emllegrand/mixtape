// Builds the website, in English (/) and French (/fr/), into site/dist: the home page, the
// Install, Privacy and Questions pages, 404.html, robots.txt, sitemap.xml, llms.txt and the IndexNow key.
//   node site/build.js              the site, as GitHub Pages serves it
//   node site/build.js --preview    the home page holding both languages (#fr switches),
//                                   without <html>/<head>, to look at before publishing
//   node site/build.js --indexnow   prints the body of an IndexNow request for every page,
//                                   without building (the Pages workflow sends it after deploying)
// No dependencies. The home page's text is in strings.js, the other pages' in pages.js,
// the look in style.css.
const fs = require('fs');
const path = require('path');

const strings = require('./strings.js');
const pageTexts = require('./pages.js');
const { hiddenScreen, carScreen } = require('./screens.js');

// To update at each release. `sha256` is the APK's digest, as GitHub shows it on the release
// (gh release view <tag> --json assets); `date` is the release's publication date.
const release = {
  version: '1.0.1',
  date: '2026-12-04',
  apk: 'https://github.com/emllegrand/mixtape/releases/download/v1.0.1/mixtape-1.0.1.apk',
  sha256: '722570af8318e0bfb1786e31cb18855912767f5e95d2bafaaf32357d0c8302ec',
  size: { en: '68 MB', fr: '68 Mo' },
};
// The certificate every release is signed with (apksigner verify --print-certs). It never changes:
// Android refuses an update signed with another one.
const signing = { dn: 'CN=Mixtape', sha256: 'fdb8dcc1a398af5db155996fcc56c20865294efa1e863c128c04ba5bc1145b36' };
const repo = 'https://github.com/emllegrand/mixtape';
const siteUrl = 'https://mymixtape.app/';
// IndexNow tells Bing (and through it ChatGPT and Copilot), Yandex, Seznam and Naver that pages
// changed. The key is public by design: served at /<key>.txt, it only shows the requests come
// from whoever controls the site. Changing it is harmless.
const indexNowKey = '68af98617ca7d6451556792ab7da31cd';
// Visit counts: GoatCounter, no cookies and no personal data, so no consent banner. The footer
// and the Privacy page say so.
const stats = `<script data-goatcounter="https://mymixtape.goatcounter.com/count" async src="https://gc.zgo.at/count.js"></script>`;
// What Obtainium is and where to get it. (The README badge uses the deep link that opens the app;
// here most visitors won't have it installed, and that link would lead them nowhere.)
const obtainium = 'https://obtainium.imranr.dev';

const here = __dirname;
const out = path.join(here, 'dist');
const css = fs.readFileSync(path.join(here, 'style.css'), 'utf8');
const js = fs.readFileSync(path.join(here, 'script.js'), 'utf8');
// Archivo is served by the site itself (assets/archivo-*.woff2, SIL Open Font License, see
// assets/archivo-OFL.txt): no request to Google. style.css declares it.
const fonts = '<link rel="preload" href="/assets/archivo-latin.woff2" as="font" type="font/woff2" crossorigin>';
const assets = '/assets/';

const esc = (text) => text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const call = (value, arg) => (typeof value === 'function' ? value(arg) : value);
const other = (code) => (code === 'en' ? 'fr' : 'en');

// ── The pages ─────────────────────────────────────────────────────────────

const dateText = (locale) =>
  new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' }).format(new Date(release.date));
const facts = {
  release,
  signing,
  repo,
  obtainium,
  file: release.apk.split('/').pop(),
  date: { en: dateText('en-GB'), fr: dateText('fr-FR') },
};
const subpages = ['install', 'privacy', 'faq'];
const texts = Object.fromEntries(
  ['en', 'fr'].map((code) => [code, Object.fromEntries(subpages.map((key) => [key, pageTexts[code][key](facts)]))]),
);

/** A page's address on the site, from the root: "/", "/fr/", "/install/", "/fr/installer/"… */
function href(key, code) {
  if (key === 'home') return code === 'en' ? '/' : '/fr/';
  const page = texts[code][key];
  if (!page) throw new Error(`no page "${key}"`);
  return `/${page.slug}`;
}
const absolute = (key, code) => siteUrl + href(key, code).slice(1);

/** Text with [words](address) links and `code`. An address starting with @ is a page of the site. */
function inline(text, code) {
  return esc(text)
    .replace(/`([^`]+)`/g, '<code>$1</code>')
    .replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, (_, words, address) => {
      if (address.startsWith('@')) {
        const [key, anchor] = address.slice(1).split('#');
        address = href(key, code) + (anchor ? `#${anchor}` : '');
      }
      return `<a class="link" href="${address}">${words}</a>`;
    });
}
/** The same text without its markup, for the structured data. */
const plain = (text) => text.replace(/`([^`]+)`/g, '$1').replace(/\[([^\]]+)\]\([^)\s]+\)/g, '$1');

// ── Pieces shared by every page ───────────────────────────────────────────

const logo = `<svg viewBox="112 134 288 244" aria-hidden="true"><g fill="currentColor">
<rect x="124" y="146" width="32" height="220" rx="16"/><rect x="182" y="168" width="32" height="176" rx="16"/>
<rect x="240" y="190" width="32" height="132" rx="16"/><rect x="298" y="212" width="32" height="88" rx="16"/>
<rect x="356" y="234" width="32" height="44" rx="16"/></g></svg>`;
const arrow = `<svg viewBox="0 0 28 28" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M14 4v15M7.5 13l6.5 6.5 6.5-6.5M6 24h16"/></svg>`;

/** The download button. Clicks are counted as the GoatCounter event "download-<where>". */
function downloadButton(t, where) {
  return `<a class="btn" href="${release.apk}" data-goatcounter-click="download-${where}" data-goatcounter-title="Download APK (${where})">${arrow}<span>${esc(t.download)}<small>${esc(t.downloadNote(release.size[t.code]))}</small></span></a>`;
}

function topBar(t, otherHref) {
  return `<div class="top wrap">
    <a class="brand" href="${href('home', t.code)}">${logo}Mixtape</a>
    <nav class="top-links">
      <a class="gh" href="${repo}">${esc(t.github)}</a>
      <a class="lang" href="${otherHref}" hreflang="${other(t.code)}">${esc(t.otherLang)}</a>
    </nav>
  </div>`;
}

function footer(t, otherHref) {
  const p = texts[t.code];
  return `<footer class="foot">
  <div class="wrap">
    <div>
      <p>${esc(t.footAbout)}</p>
      <small>${esc(t.footLegal)}</small>
    </div>
    <nav>
      ${subpages.map((key) => `<a href="${href(key, t.code)}">${esc(p[key].nav)}</a>`).join('\n      ')}
      <a href="${repo}">${esc(t.links.source)}</a>
      <a href="${repo}/releases">${esc(t.links.releases)}</a>
      <a href="${repo}/issues">${esc(t.links.issues)}</a>
      <a href="${repo}/blob/main/LICENSE">${esc(t.links.license)} GPL-3.0</a>
      <a href="${otherHref}" hreflang="${other(t.code)}">${esc(t.otherLang)}</a>
    </nav>
  </div>
  <div class="sign d" aria-hidden="true">Mixtape</div>
</footer>`;
}

// ── The home page ─────────────────────────────────────────────────────────

/** The home page's content for one language. `assets` is the path to the assets folder, `otherHref` the other language. */
function homeBody(t, { assets, otherHref }) {
  const size = release.size[t.code];
  const faq = texts[t.code].faq;
  const ticker = t.sites.map((site) => `<span>${esc(site)}</span>`).join('');
  return `
<header class="hero">
  ${topBar(t, otherHref)}
  <div class="wrap">
    <h1 class="headline">${esc(t.headline)}</h1>
    <p class="d slogan">${t.slogan.map((line) => `<span>${esc(line)}</span>`).join(' ')}</p>
    <div class="hero-grid">
      <div>
        <p class="lede">${esc(t.lede)}</p>
        <div class="cta">${downloadButton(t, 'top')}<a class="link" href="${repo}">${esc(t.seeCode)}</a></div>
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
    <div class="cta">${downloadButton(t, 'bottom')}</div>
    <p class="notes">${esc(t.installNotes)} <a class="link" href="${obtainium}">${esc(t.obtainium)}</a>. <a class="link" href="${href('install', t.code)}">${esc(t.installMore)}</a></p>
  </div>
</section>

<section class="faq">
  <div class="wrap">
    <h2 class="d">${esc(faq.homeTitle)}</h2>
    <div class="qs">
      ${faq.questions.filter((item) => item.home).map((item) => `<details><summary>${esc(item.q)}</summary><p>${inline(item.a, t.code)}</p></details>`).join('\n      ')}
      <p class="more"><a class="link" href="${href('faq', t.code)}">${esc(faq.homeMore)}</a></p>
    </div>
  </div>
</section>
</main>

${footer(t, otherHref)}`;
}

// ── The other pages ───────────────────────────────────────────────────────

const anchorOf = (text) =>
  text.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 60);

function block(item, t) {
  if (item.h2) return `<h2 class="d"${item.id ? ` id="${item.id}"` : ''}>${esc(item.h2)}</h2>`;
  if (item.p) return `<p>${inline(item.p, t.code)}</p>`;
  if (item.ul) return `<ul>${item.ul.map((line) => `<li>${inline(line, t.code)}</li>`).join('')}</ul>`;
  if (item.ol) return `<ol>${item.ol.map((line) => `<li>${inline(line, t.code)}</li>`).join('')}</ol>`;
  if (item.dl) return `<dl class="facts">${item.dl.map(([term, text]) => `<div><dt>${esc(term)}</dt><dd>${inline(text, t.code)}</dd></div>`).join('')}</dl>`;
  if (item.button) return `<div class="cta">${downloadButton(t, 'install')}</div>`;
  throw new Error(`unknown block ${JSON.stringify(item)}`);
}

function subBody(t, key) {
  const page = texts[t.code][key];
  const content =
    key === 'faq'
      ? page.questions.map((item) => `<div class="qa" id="${anchorOf(item.q)}"><h2>${esc(item.q)}</h2><p>${inline(item.a, t.code)}</p></div>`).join('\n    ')
      : page.blocks.map((item) => block(item, t)).join('\n    ');
  return `
<header class="hero sub">
  ${topBar(t, href(key, other(t.code)))}
  <div class="wrap">
    <h1 class="d">${esc(page.h1)}</h1>
    <p class="lede">${esc(page.lede)}</p>
  </div>
</header>

<main class="doc${key === 'faq' ? ' qa-list' : ''}">
  <div class="wrap">
    ${content}
  </div>
</main>

${footer(t, href(key, other(t.code)))}`;
}

// ── Head, structured data ─────────────────────────────────────────────────

/** Schema.org data describing the app and the site, for search engines. Only facts the page also states. */
function structuredData(t, key) {
  const website = { '@type': 'WebSite', '@id': `${siteUrl}#website`, url: absolute('home', t.code), name: 'Mixtape', inLanguage: t.code };
  const graph = [website];
  if (key === 'home') {
    graph.push({
      '@type': 'SoftwareApplication',
      '@id': `${siteUrl}#app`,
      name: 'Mixtape',
      url: absolute('home', t.code),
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
    });
  } else {
    const page = texts[t.code][key];
    const webPage = {
      '@type': key === 'faq' ? 'FAQPage' : 'WebPage',
      '@id': `${absolute(key, t.code)}#page`,
      url: absolute(key, t.code),
      name: page.title,
      description: page.description,
      inLanguage: t.code,
      isPartOf: { '@id': `${siteUrl}#website` },
      about: { '@id': `${siteUrl}#app` },
    };
    if (key === 'faq') {
      webPage.mainEntity = page.questions.map((item) => ({
        '@type': 'Question',
        name: item.q,
        acceptedAnswer: { '@type': 'Answer', text: plain(item.a) },
      }));
    }
    graph.push(webPage);
  }
  // Inside <script>, only "</" could end the element early.
  return JSON.stringify({ '@context': 'https://schema.org', '@graph': graph }, null, 1).replace(/<\//g, '<\\/');
}

/** A complete page, as served. */
function page(t, key) {
  const home = key === 'home';
  const sub = home ? null : texts[t.code][key];
  const title = home ? t.title : sub.title;
  const description = home ? t.description : sub.description;
  const url = absolute(key, t.code);
  return `<!doctype html>
<html lang="${t.code}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${esc(title)}</title>
<meta name="description" content="${esc(description)}">
<link rel="canonical" href="${url}">
<link rel="alternate" hreflang="en" href="${absolute(key, 'en')}">
<link rel="alternate" hreflang="fr" href="${absolute(key, 'fr')}">
<link rel="alternate" hreflang="x-default" href="${absolute(key, 'en')}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Mixtape">
<meta property="og:locale" content="${t.locale}">
<meta property="og:locale:alternate" content="${strings[other(t.code)].locale}">
<meta property="og:title" content="${esc(home ? t.ogTitle : title)}">
<meta property="og:description" content="${esc(description)}">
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
${structuredData(t, key)}
</script>
<style>
${css}</style>
</head>
<body>
${home ? homeBody(t, { assets, otherHref: href('home', other(t.code)) }) : subBody(t, key)}
${home ? `<script>\n${js}</script>\n` : ''}${stats}
</body>
</html>
`;
}

/** The page GitHub Pages serves for any missing address, in both languages. Its links are absolute: it can be served at any depth. */
function notFoundPage() {
  const part = (t) => `<div lang="${t.code}"><h1 class="d">${esc(t.notFound.title)}</h1><p class="lede">${esc(t.notFound.text)}</p>
    <div class="cta"><a class="btn" href="${href('home', t.code)}"><span>${esc(t.notFound.home)}</span></a></div></div>`;
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${esc(strings.en.notFound.title)} · Mixtape</title>
<meta name="robots" content="noindex">
<meta name="theme-color" content="#ffb020">
<link rel="icon" href="${assets}mixtape.svg" type="image/svg+xml">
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

// ── Files for robots and AI tools ─────────────────────────────────────────

const robots = `User-agent: *
Allow: /

Sitemap: ${siteUrl}sitemap.xml
`;

/** Every indexable page, each with its translations. No <lastmod>: a build date would not be a real change date. */
function sitemap() {
  const entries = ['home', ...subpages].flatMap((key) => {
    const alternates = ['en', 'fr']
      .map((code) => `    <xhtml:link rel="alternate" hreflang="${code}" href="${absolute(key, code)}"/>`)
      .concat(`    <xhtml:link rel="alternate" hreflang="x-default" href="${absolute(key, 'en')}"/>`)
      .join('\n');
    return ['en', 'fr'].map((code) => `  <url>\n    <loc>${absolute(key, code)}</loc>\n${alternates}\n  </url>`);
  });
  return `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">
${entries.join('\n')}
</urlset>
`;
}

/** A plain summary for AI tools (llmstxt.org), from the same facts as the pages. */
function llms() {
  const t = strings.en;
  const p = texts.en;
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
- Signing certificate: ${signing.dn}, SHA-256 ${signing.sha256}

## Features

${t.featureList.map((feature) => `- ${feature}`).join('\n')}
- Optional connected Instagram, TikTok or Vimeo account, for videos only members can see. The user signs in on the site's own page; Mixtape keeps only the session cookies, on the phone, and never sees the password.

## Limits

- Android only, version 14 or later.
- A site can refuse a download or change in a way that breaks it until yt-dlp is updated.
- Not supported: whole playlists from a site, live streams, DRM-protected sites.
- Android Auto shows apps installed outside Google Play only after "Unknown sources" is ticked in its developer settings.

## Pages

- [Home](${absolute('home', 'en')}) ([French](${absolute('home', 'fr')}))
- [${p.install.h1}](${absolute('install', 'en')}): ${p.install.description}
- [${p.privacy.h1}](${absolute('privacy', 'en')}): ${p.privacy.description}
- [${p.faq.h1}](${absolute('faq', 'en')}): ${p.faq.description}

## Links

- [Download the APK](${release.apk})
- [Source code](${repo})
- [All versions](${repo}/releases)
- [Report a problem](${repo}/issues)

## Use

Download only what you have the right to keep, and respect the terms of the sites you use. Mixtape is not affiliated with Instagram, TikTok, YouTube, Vimeo or any other site.
`;
}

// ── Writing it out ────────────────────────────────────────────────────────

function copyAssets() {
  const to = path.join(out, 'assets');
  fs.mkdirSync(to, { recursive: true });
  for (const name of fs.readdirSync(path.join(here, 'assets'))) {
    fs.copyFileSync(path.join(here, 'assets', name), path.join(to, name));
  }
}

/** Writes a page at its address: "/fr/installer/" goes to dist/fr/installer/index.html. */
function write(address, html) {
  const dir = path.join(out, ...address.split('/').filter(Boolean));
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, 'index.html'), html);
}

if (process.argv.includes('--indexnow')) {
  const urlList = ['en', 'fr'].flatMap((code) => ['home', ...subpages].map((key) => absolute(key, code)));
  const body = { host: new URL(siteUrl).host, key: indexNowKey, keyLocation: `${siteUrl}${indexNowKey}.txt`, urlList };
  console.log(JSON.stringify(body));
  process.exit(0);
}

fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });
copyAssets();

if (process.argv.includes('--preview')) {
  // Shown outside the site: relative asset paths, and the font from Google, since /assets/ isn't there.
  const part = (t, hidden) =>
    `<div data-lang="${t.code}" lang="${t.code}"${hidden ? ' hidden' : ''}>${homeBody(t, { assets: 'assets/', otherHref: t.code === 'en' ? '#fr' : '#en' })}</div>`;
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
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Archivo:wdth,wght@62..125,400..900&display=swap">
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
  const written = [];
  for (const code of ['en', 'fr']) {
    for (const key of ['home', ...subpages]) {
      write(href(key, code), page(strings[code], key));
      written.push(href(key, code));
    }
  }
  fs.writeFileSync(path.join(out, '404.html'), notFoundPage());
  fs.writeFileSync(path.join(out, 'robots.txt'), robots);
  fs.writeFileSync(path.join(out, 'sitemap.xml'), sitemap());
  fs.writeFileSync(path.join(out, 'llms.txt'), llms());
  fs.writeFileSync(path.join(out, `${indexNowKey}.txt`), indexNowKey);
  console.log(`site: site/dist (${written.join(' ')}, 404.html, robots.txt, sitemap.xml, llms.txt, ${indexNowKey}.txt)`);
}
