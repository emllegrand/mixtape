// Builds index.html: four ways to put "what is Mixtape" in plain words on the landing page.
// Uses the site's real CSS and French texts, so it looks like the page itself.
//   node docs/mockups/site-definition/make.js
const fs = require('fs');
const path = require('path');

const here = __dirname;
const site = path.join(here, '..', '..', '..', 'site');
const css = fs.readFileSync(path.join(site, 'style.css'), 'utf8');
const t = require(path.join(site, 'strings.js')).fr;
fs.mkdirSync(path.join(here, 'assets'), { recursive: true });
fs.copyFileSync(path.join(site, 'assets', 'hero.webp'), path.join(here, 'assets', 'hero.webp'));

const esc = (text) => text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const logo = `<svg viewBox="112 134 288 244" aria-hidden="true"><g fill="currentColor">
<rect x="124" y="146" width="32" height="220" rx="16"/><rect x="182" y="168" width="32" height="176" rx="16"/>
<rect x="240" y="190" width="32" height="132" rx="16"/><rect x="298" y="212" width="32" height="88" rx="16"/>
<rect x="356" y="234" width="32" height="44" rx="16"/></g></svg>`;
const arrow = `<svg viewBox="0 0 28 28" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M14 4v15M7.5 13l6.5 6.5 6.5-6.5M6 24h16"/></svg>`;
const definition = t.definition.join(' ');

/** The hero, with what each proposal changes. */
function hero({ lede = t.lede, title } = {}) {
  const slogan = t.slogan.map((line) => `<span>${esc(line)}</span>`).join(' ');
  return `<header class="hero">
  <div class="top wrap"><a class="brand" href="#">${logo}Mixtape</a><nav class="top-links"><a class="gh" href="#">GitHub</a><a class="lang" href="#">English</a></nav></div>
  <div class="wrap">
    ${title ? `<h1 class="kicker">${esc(title)}</h1><p class="d slogan">${slogan}</p>` : `<h1 class="d">${slogan}</h1>`}
    <div class="hero-grid">
      <div>
        <p class="lede">${esc(lede)}</p>
        <div class="cta"><a class="btn" href="#">${arrow}<span>${esc(t.download)}<small>${esc(t.downloadNote('68 Mo'))}</small></span></a><a class="link" href="#">${esc(t.seeCode)}</a></div>
        <p class="fine">${esc(t.fine)}</p>
      </div>
      <div class="art"><img src="assets/hero.webp" width="1400" height="964" alt=""></div>
    </div>
  </div>
</header>`;
}

/** The dark "why" section, optionally opened by a "what is Mixtape?" row. */
function why({ what = false } = {}) {
  const row = (title, paragraphs) => `<div class="wrap">
    <h2 class="d">${title.map((line) => `<span>${esc(line)}</span>`).join(' ')}</h2>
    <div>${paragraphs.map((p, i) => `<p${i === 0 ? ' class="big"' : ''}>${esc(p)}</p>`).join('')}</div>
  </div>`;
  return `<section class="why${what ? ' with-what' : ''}">
  ${what ? row(["Qu'est-ce que", 'Mixtape ?'], [t.definition[0], t.definition.slice(1).join(' ')]) : ''}
  ${row(t.whyTitle, t.why)}
</section>`;
}

/** The start of "what it does", optionally with the definition as its introduction. */
function what({ intro = false } = {}) {
  return `<section class="what">
  <div class="wrap">
    <h2 class="d">${esc(t.whatTitle)}</h2>
    ${intro ? `<p class="intro-def">${esc(definition)}</p>` : ''}
    <dl class="rows">${t.features.slice(0, 3).map(([title, text]) => `<div><dt class="d">${esc(title)}</dt><dd>${esc(text)}</dd></div>`).join('')}</dl>
  </div>
</section>`;
}

const proposals = [
  {
    name: 'The lede says it',
    note: "The sentence under the slogan becomes the definition. Nothing is added to the page: the text that was there gets replaced. It's the highest place on the page, which is what search engines and AI tools read first. What gets lost: the lede no longer tells the story of sharing a reel (the « Comment ça marche » steps still do).",
    html: hero({ lede: definition }) + why(),
  },
  {
    name: 'A real title above the slogan',
    note: "A small line above the slogan becomes the page's H1, the title search engines weigh the most, and says plainly what the app is. The slogan stays just as big; it's no longer marked as the H1. On its own this doesn't add the definition: pair it with 3 or 4.",
    html: hero({ title: 'Mixtape, l’app Android libre qui met vos vidéos en playlists, écran éteint' }) + why(),
  },
  {
    name: '"What is Mixtape?" before "Why"',
    note: 'A new row opens the dark section, built like the « Pourquoi Mixtape ? » row below it: the question on the left in amber, the answer on the right. A question as a heading followed by its answer is the easiest form for an AI tool to quote. My pick, possibly with 2.',
    html: hero() + why({ what: true }),
  },
  {
    name: 'Introduction to "What it does"',
    note: 'The definition opens the feature list, under « Ce qu’elle fait ». The most discreet option, but it sits low on the page, after the video and the hidden side.',
    html: what({ intro: true }),
  },
];

const page = `<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>Site: what is Mixtape</title>
<meta name="claude:viewport-fit-sides" content="cover">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Archivo:wdth,wght@62..125,400..900&display=swap">
<style>
/* Four ways to say in plain words what Mixtape is, near the top of the landing page.
   The site's own CSS follows, then what the proposals add. The grey bars are notes. */
${css}
.notebar { background: #dfe3ea; color: var(--ink); padding-block: 40px 28px; }
.notebar .wrap { display: grid; grid-template-columns: auto minmax(0, 1fr); gap: 8px 22px; align-items: start; }
.notebar b { font-size: 72px; line-height: 0.85; }
.notebar h2 { font-size: clamp(30px, 3.4vw, 46px); }
.notebar p { max-width: 75ch; font-size: 16.5px; margin-top: 6px; }
.intro-head { background: #dfe3ea; color: var(--ink); padding-block: 44px 20px; }
.intro-head h1 { font-size: clamp(40px, 6vw, 80px); padding: 0; }
.intro-head p { max-width: 75ch; margin-top: 14px; }
/* 2 */
.kicker { font: 800 clamp(17px, 1.6vw, 21px) / 1.3 Archivo, sans-serif; padding-top: clamp(14px, 2vw, 30px); max-width: 44ch; }
.slogan { font-size: clamp(48px, 9vw, 126px); padding-top: 10px; }
.slogan span { display: block; }
/* 3 */
.why.with-what { display: grid; gap: clamp(44px, 6vw, 90px); }
.why.with-what > .wrap + .wrap { padding-top: clamp(44px, 6vw, 90px); border-top: 1px solid var(--rule); }
/* 4 */
.intro-def { margin-top: 22px; font-size: clamp(21px, 2.2vw, 30px); line-height: 1.3; font-weight: 600; max-width: 40ch; }
</style>
</head>
<body>
<div class="intro-head"><div class="wrap">
  <h1 class="d">What is Mixtape: four places</h1>
  <p>The audit's first point for search engines and AI tools: a short paragraph that says on its own what Mixtape is, high on the page. Here it is in four places, in the page's current look. The text is the same everywhere; English follows the same way.</p>
  <p><i>« ${esc(definition)} »</i></p>
</div></div>
${proposals.map((p, i) => `<div class="notebar" id="p${i + 1}"><div class="wrap"><b class="d">${i + 1}</b><div><h2 class="d">${esc(p.name)}</h2><p>${esc(p.note)}</p></div></div></div>\n${p.html}`).join('\n')}
</body>
</html>
`;
fs.writeFileSync(path.join(here, 'index.html'), page);
console.log('docs/mockups/site-definition/index.html');
