// The 8 proposals of docs/mockups/home-sections/, drawn into index.html.
const wave = (hs) => `<span class="wave">${hs.map((h) => `<i style="height:${h}px"></i>`).join('')}</span>`;
const logo = `<span class="logo">${[8, 14, 11, 7, 4].map((h) => `<i style="height:${h}px"></i>`).join('')}</span>`;

const header = `
  <div class="row pad" style="margin-bottom:12px">
    ${logo}
    <div class="grow"><div class="title">Your mixtapes</div><div class="sub" style="font-size:10.5px">19 items · 22 min of listening</div></div>
    <span class="icon">＋</span><span class="icon">⚙</span>
  </div>`;

const poster = `
  <div class="pad"><div class="cv g3" style="height:175px;border-radius:16px">
    <span class="shade"></span>
    <div class="over">
      <div class="kicker">RESUME</div>
      <div class="row"><div class="grow">
        <div style="font-size:17px;font-weight:700">Music</div>
        <div style="font-size:10.5px;opacity:.85">video 2 of 8 · 9 min left</div>
      </div><span class="play">▶</span></div>
      <div class="bar"><i></i></div>
    </div>
  </div></div>`;

const playlists = [
  ['Feel good', '3 videos · 4 min', 'g4'],
  ['Emotions', '1 audio track · 1 min', 'g8'],
  ['Road trip', '3 videos · 6 min', 'g7'],
  ['Night', '4 videos', 'g5'],
];
const playlistRow = `
  <div class="hscroll">${playlists.map(([n, s, g]) => `
    <div style="width:86px;flex:none">
      <span class="cv ${g}" style="width:86px;height:86px"><span class="play s">▶</span></span>
      <div style="font-weight:650;font-size:11.5px;margin-top:5px" class="ell">${n}</div>
      <div class="sub ell" style="font-size:10px">${s}</div>
    </div>`).join('')}
  </div>`;

const recents = [['g4', 'Ocean', '0:48'], ['g8', 'Back alley', '1:12'], ['g6', 'Studio take', '2:05'], ['g8', 'Kiss you', '0:59'], ['g2', 'Sunset', '1:30']];
const recentRow = `
  <div class="hscroll">${recents.map(([g, t, d], i) => `
    <div style="width:73px;flex:none">
      <span class="cv ${g}" style="width:73px;height:73px">${i === 3 ? '<span class="note">♪</span>' : ''}<span class="dur">${d}</span></span>
      <div class="ell" style="font-size:10.5px;font-weight:600;margin-top:4px">${t}</div>
    </div>`).join('')}
  </div>`;

const mini = `
  <div class="mini">
    <div class="row">
      ${wave([10, 16, 12, 8, 5])}
      <div class="grow" style="margin-left:4px"><div class="ell" style="font-size:12px">Golden hour — live session</div><div class="sub" style="font-size:10px">Music</div></div>
      <span class="icon">▶</span><span class="icon">⏭</span>
    </div>
    <div class="nav"><i></i></div>
  </div>`;

/** A section title as in the app today. */
const plain = (t) => `<div class="section">${t}</div>`;
const same = (s) => s;

/** The page, with a [title] style and optional wrappers around each section. */
const page = (title = plain, wrap = {}) =>
  header + poster +
  (wrap.playlists || same)(title('Other playlists', '6') + playlistRow) +
  (wrap.recents || same)(title('Recently added', '12') + recentRow);

const mark = (s) => `<div class="new" style="margin:0 4px">${s}</div>`;

const proposals = [
  {
    title: 'Today',
    text: 'Three blocks with the same white, same-size titles: "Other playlists" and "Recently added" read like the continuation of the "Resume" card rather than separate shelves.',
    need: 'For reference.',
    screen: page(),
  },
  {
    title: 'Amber titles',
    text: 'The section titles take the logo\'s amber. The eye finds the start of each block at once; white stays for the content.',
    need: 'One color. Note: amber is the color of primary actions (play buttons, progress); amber titles blur that rule a little.',
    screen: page((t) => mark(`<div class="section s-amber">${t}</div>`)),
  },
  {
    title: 'Amber mark and count',
    text: 'A short amber bar before each title, and on the right how many items the section holds. The bar marks a new block without coloring text; the count tells what is behind the row that runs off-screen.',
    need: 'A small decoration and a number. Amber stays on a mark, not on text.',
    screen: page((t, n) => mark(`<div class="section s-bar">${t}<span class="count">${n}</span></div>`)),
  },
  {
    title: 'Small capitals, like "Resume"',
    text: 'The titles become small spaced capitals, in the style of "RESUME" on the big card: the three blocks share one family of labels, and the content (covers, names) stands out more. A little more room between the blocks.',
    need: 'Typography and spacing only. Quieter than today, not louder.',
    screen: page((t) => mark(`<div class="section s-kicker" style="margin-top:20px">${t.toUpperCase()}</div>`)),
  },
  {
    title: 'Shelves',
    text: 'Each section sits on its own panel, slightly lighter than the background, with rounded corners. The blocks are visibly three objects, like shelves in a record shop.',
    need: 'A background color and margins. The panels take a little height: the page scrolls a bit more.',
    screen: page(plain, {
      playlists: (s) => `<div class="shelf new">${s}</div>`,
      recents: (s) => `<div class="shelf new">${s}</div>`,
    }),
  },
  {
    title: 'A band for "Recently added"',
    text: '"Recently added" sits on a darker band across the whole width. The page alternates: the card, the playlists on the usual background, then the recent videos on the band. Two kinds of content, two grounds.',
    need: 'A full-width background on one section.',
    screen: page(plain, { recents: (s) => `<div class="band new">${s}</div>` }),
  },
  {
    title: 'Icons',
    text: 'A small amber icon before each title: a stack for the playlists, a clock for the recent videos. Readable at a glance, even before the words.',
    need: 'Two icons, amber on a pale amber ground, used as a mark.',
    screen: page((t) => mark(`<div class="section s-icon"><b>${t.startsWith('Other') ? '▤' : '◷'}</b>${t}</div>`)),
  },
  {
    title: 'Bigger titles, with a subtitle',
    text: 'Larger, bolder section titles, each with one line under it: "6 playlists · 42 min", "12 this week". A clear hierarchy, like the home screen of a music app.',
    need: 'Typography and one line of text per section (in both languages).',
    screen: page((t) => mark(`<div class="section s-big" style="margin-top:14px">${t}<small>${t.startsWith('Other') ? '6 playlists · 42 min' : '12 this week'}</small></div>`)),
  },
  {
    title: 'A halo for "Resume", a line for the rest',
    text: 'The colors of the cover you resume glow softly behind the header and the big card, then a thin line separates that zone from the library below. "Resume" becomes the top of the page, the rest the shelves.',
    need: 'A glow computed from the cover, and a divider. The glow changes with each cover.',
    screen: `<div class="halo"></div><div class="above">${header}${poster}</div>` +
      `<div class="rule new" style="margin-top:14px"></div>` + plain('Other playlists') + playlistRow + plain('Recently added') + recentRow,
  },
];

document.getElementById('grid').innerHTML = proposals.map((p, i) => `
  <figure>
    <div class="phone"><div class="screen">${p.screen}${mini}</div></div>
    <figcaption>
      <div class="n">${i === 0 ? 'Reference' : `0${i}`}</div>
      <h2>${p.title}</h2>
      <p>${p.text}</p>
      <div class="need">${p.need}</div>
    </figcaption>
  </figure>`).join('');
