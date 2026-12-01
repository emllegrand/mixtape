// Builds the landing page, in English (/) and French (/fr/), into site/dist.
//   node site/build.js              the site, as GitHub Pages serves it
//   node site/build.js --preview    one page holding both languages (#fr switches),
//                                   without <html>/<head>, to look at before publishing
// No dependencies. The text is in strings.js, the look in style.css.
const fs = require('fs');
const path = require('path');

const strings = require('./strings.js');
const { hiddenScreen, carScreen } = require('./screens.js');

// To update at each release.
const release = {
  apk: 'https://github.com/emllegrand/mixtape/releases/download/v1.0.0/mixtape-1.0.0.apk',
  size: { en: '68 MB', fr: '68 Mo' },
};
const repo = 'https://github.com/emllegrand/mixtape';
const siteUrl = 'https://emllegrand.github.io/mixtape/';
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
  const button = `<a class="btn" href="${release.apk}">${arrow}<span>${esc(t.download)}<small>${esc(t.downloadNote(size))}</small></span></a>`;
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
        <div class="cta">${button}<a class="link" href="${repo}">${esc(t.seeCode)}</a></div>
        <p class="fine">${esc(t.fine)}</p>
      </div>
      <div class="art">
        <img src="${assets}hero.webp" width="1400" height="964" alt="${esc(t.heroAlt)}">
      </div>
    </div>
  </div>
</header>

<main>
<section class="why">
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
      <video src="${assets}demo.mp4" poster="${assets}demo-poster.jpg" autoplay muted loop playsinline preload="metadata" aria-label="${esc(t.demoAlt)}"></video>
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
    <div class="cta">${button}</div>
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

/** A complete page, as served. */
function page(t, { assets, otherHref, url }) {
  const other = t.code === 'en' ? 'fr' : 'en';
  const urls = { en: siteUrl, fr: `${siteUrl}fr/` };
  return `<!doctype html>
<html lang="${t.code}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${esc(t.title)}</title>
<meta name="description" content="${esc(t.description)}">
<link rel="canonical" href="${url}">
<link rel="alternate" hreflang="${t.code}" href="${urls[t.code]}">
<link rel="alternate" hreflang="${other}" href="${urls[other]}">
<meta property="og:type" content="website">
<meta property="og:title" content="${esc(t.title)}">
<meta property="og:description" content="${esc(t.description)}">
<meta property="og:url" content="${url}">
<meta property="og:image" content="${siteUrl}assets/og.png">
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#ffb020">
<link rel="icon" href="${assets}mixtape.svg" type="image/svg+xml">
${fonts}
<style>
${css}</style>
</head>
<body>
${body(t, { assets, otherHref })}
<script>
${js}</script>
</body>
</html>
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
      if (video) part.hidden ? video.pause() : video.play().catch(() => {});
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
  console.log('site: site/dist/index.html and site/dist/fr/index.html');
}
