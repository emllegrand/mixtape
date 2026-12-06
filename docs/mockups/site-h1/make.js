// Builds index.html: four versions of the landing page's main title (the H1), roadmap item 3.6.
// Takes the real French hero from site/dist (run `node site/build.js` first) and changes only the title.
//   node docs/mockups/site-h1/make.js
const fs = require('fs');
const path = require('path');

const here = __dirname;
const site = path.join(here, '..', '..', '..', 'site');
const css = fs.readFileSync(path.join(site, 'style.css'), 'utf8')
  .replace(/@font-face\s*{[^}]*}/g, ''); // the mockup loads Archivo from Google Fonts instead
const built = fs.readFileSync(path.join(site, 'dist', 'fr', 'index.html'), 'utf8');
const start = built.indexOf('<header class="hero">');
const hero = built.slice(start, built.indexOf('</header>', start) + 9)
  .replace(/href="[^"]*"/g, 'href="#"')
  .replace('src="/assets/hero.webp"', 'src="assets/hero.webp"')
  .replace(/ data-goatcounter-[a-z]+="[^"]*"/g, '');
const current = '<h1 class="d"><span>Vos vidéos préférées,</span> <span>en mixtape.</span></h1>';
if (!hero.includes(current)) throw new Error('The hero title has changed: update make.js');
fs.mkdirSync(path.join(here, 'assets'), { recursive: true });
fs.copyFileSync(path.join(site, 'assets', 'hero.webp'), path.join(here, 'assets', 'hero.webp'));

const proposals = [
  {
    name: 'As today',
    note: "The slogan is the title. It's the page's look, but it says nothing about what Mixtape is: someone who lands here, or a search engine, has to read the paragraph below to find out.",
    h1: current,
  },
  {
    name: 'A line above the slogan',
    note: "A short line in bold, above the slogan, becomes the title and says what the app is. The slogan stays just as big, but it's no longer the title. Downside: the eye goes to the slogan first, and the small line can look like a label.",
    h1: '<h1 class="above">Mixtape, l\'app Android libre qui garde vos vidéos en playlists et les joue écran éteint</h1>\n    <p class="d slogan"><span>Vos vidéos préférées,</span> <span>en mixtape.</span></p>',
  },
  {
    name: 'A line under the slogan, in the title',
    note: 'The slogan stays the title, and a line under it, still part of the title, says what the app is. You read the slogan first, then the explanation. My pick: the page keeps its voice, and the title says plainly what Mixtape is.',
    h1: '<h1><span class="d slogan"><span>Vos vidéos préférées,</span> <span>en mixtape.</span></span> <span class="under">L\'app Android qui garde vos vidéos d\'Instagram, TikTok et YouTube en playlists, à écouter écran éteint.</span></h1>',
  },
  {
    name: 'A slogan that says it all',
    note: 'The big title itself says what the app does. The clearest for search engines, but the wordplay on « mixtape » is gone, and the title gets one line longer.',
    h1: '<h1 class="d"><span>Vos vidéos</span> <span>en playlists,</span> <span>écran éteint.</span></h1>',
  },
];

const page = `<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>Site: the main title</title>
<meta name="claude:viewport-fit-sides" content="cover">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Archivo:wdth,wght@62..125,400..900&display=swap">
<style>
/* Four versions of the landing page's main title. The site's own CSS follows,
   then what the proposals add. The grey bars are notes, not part of the page. */
${css}
.notebar { background: #dfe3ea; color: var(--ink); padding-block: 40px 28px; }
.hero + .notebar { padding-top: calc(var(--overlap) + 32px); }
.notebar .wrap { display: grid; grid-template-columns: auto minmax(0, 1fr); gap: 8px 22px; align-items: start; }
.notebar b { font-size: 72px; line-height: 0.85; }
.notebar h2 { font-size: clamp(30px, 3.4vw, 46px); }
.notebar p { max-width: 75ch; font-size: 16.5px; margin-top: 6px; }
.intro-head { background: #dfe3ea; color: var(--ink); padding-block: 44px 20px; }
.intro-head h1 { font-size: clamp(40px, 6vw, 80px); padding: 0; }
.intro-head p { max-width: 75ch; margin-top: 14px; }
/* 2 */
h1.above { font: 800 clamp(17px, 1.6vw, 21px) / 1.3 Archivo, sans-serif; padding-top: clamp(14px, 2vw, 30px); max-width: 44ch; }
p.slogan { font-size: clamp(48px, 9vw, 126px); padding-top: 10px; }
p.slogan span { display: block; }
/* 3 */
h1 .slogan { display: block; font-size: clamp(48px, 9vw, 126px); }
h1 .slogan span { display: block; }
h1 .under { display: block; margin-top: clamp(12px, 1.6vw, 20px); font: 800 clamp(18px, 1.9vw, 25px) / 1.3 Archivo, sans-serif; max-width: 42ch; }
</style>
</head>
<body>
<div class="intro-head"><div class="wrap">
  <h1 class="d">The main title: four versions</h1>
  <p>The main title (the H1) is the big text at the top of the home page: today, « Vos vidéos préférées, en mixtape. ». Search engines and AI tools give it more weight than the rest of the page, and today it doesn't say what Mixtape is. Here are four versions, in the page's real look; only the title changes. English would follow the same way.</p>
</div></div>
${proposals.map((p, i) => `<div class="notebar" id="p${i + 1}"><div class="wrap"><b class="d">${i + 1}</b><div><h2 class="d">${p.name}</h2><p>${p.note}</p></div></div></div>\n${hero.replace(current, p.h1)}`).join('\n')}
</body>
</html>
`;
fs.writeFileSync(path.join(here, 'index.html'), page);
console.log('docs/mockups/site-h1/index.html');
