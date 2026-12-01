// The 6 proposals of docs/mockups/home-no-player/, drawn into index.html.
// Each one in two states: nothing playing (no mini player) and playing.
const wave = (hs, color) => `<span class="wave">${hs.map((h) => `<i style="height:${h}px${color ? `;background:${color}` : ''}"></i>`).join('')}</span>`;
const logo = `<span class="logo">${[8, 14, 11, 7, 4].map((h) => `<i style="height:${h}px"></i>`).join('')}</span>`;

const header = `
  <div class="row pad" style="margin-bottom:10px">
    ${logo}
    <div class="grow"><div class="title">Your mixtapes</div><div class="sub" style="font-size:10.5px">19 items · 22 min of listening</div></div>
    <span class="icon">＋</span><span class="icon">⚙</span>
  </div>`;

const poster = (h = 175, cls = '') => `
  <div class="pad ${cls}"><div class="cv g3" style="height:${h}px;border-radius:16px;transition:height .3s">
    <span class="shade"></span>
    <div class="over">
      <div class="kicker">RESUME</div>
      <div class="row"><div class="grow">
        <div style="font-size:17px;font-weight:700">Music</div>
        <div style="font-size:10.5px;opacity:.85">8 videos · 10 min</div>
      </div><span class="play">▶</span></div>
    </div>
  </div></div>`;

const playlists = [['Feel good', '3 videos · 4 min', 'g4'], ['Emotions', '1 audio track · 1 min', 'g8'], ['Poetics', '3 videos · 6 min', 'g7'], ['Night', '4 videos', 'g5']];
const title = (t, n) => `<div class="section s-bar">${t}<span class="count">${n}</span></div>`;
const playlistShelf = (gap = 7) => `
  <div class="shelf" style="margin-top:${gap}px">
    ${title('Other playlists', 4)}
    <div class="hscroll">${playlists.map(([n, s, g]) => `
      <div style="width:86px;flex:none">
        <span class="cv ${g}" style="width:86px;height:86px"><span class="play s">▶</span></span>
        <div style="font-weight:650;font-size:11.5px;margin-top:5px" class="ell">${n}</div>
        <div class="sub ell" style="font-size:10px">${s}</div>
      </div>`).join('')}
    </div>
  </div>`;

const recents = [['g4', 'Ocean', '0:51'], ['g8', 'Back alley', '0:55'], ['g6', 'Studio take', '2:29'], ['g8', 'Kiss you', '0:59'], ['g2', 'Sunset', '1:30']];
const recentShelf = (size = 73, gap = 7, cls = '') => `
  <div class="shelf ${cls}" style="margin-top:${gap}px">
    ${title('Recently added', 19)}
    <div class="hscroll">${recents.map(([g, t, d], i) => `
      <div style="width:${size}px;flex:none">
        <span class="cv ${g}" style="width:${size}px;height:${size}px;transition:all .3s">${i === 3 ? '<span class="note">♪</span>' : ''}<span class="dur">${d}</span></span>
        <div class="ell" style="font-size:10.5px;font-weight:600;margin-top:4px">${t}</div>
      </div>`).join('')}
    </div>
  </div>`;

const player = `
  <div class="mini">
    <div class="row">
      ${wave([10, 16, 12, 8, 5])}
      <div class="grow" style="margin-left:4px"><div class="ell" style="font-size:12px">Lou van den Hoven — live</div><div class="sub" style="font-size:10px">Music</div></div>
      <span class="icon">▶</span><span class="icon">⏭</span>
    </div>
    <div class="nav"><i></i></div>
  </div>`;
const navbar = `<div class="navbar"><i></i></div>`;
const bottom = (s) => `<div style="position:absolute;left:0;right:0;bottom:22px;z-index:6">${s}</div>`;

const page = ({ posterH = 175, gap = 7, recentSize = 73, mark = {} } = {}) =>
  header + poster(posterH, mark.poster ? 'new' : '') +
  `<div ${mark.gaps ? 'class="new" style="margin:0 3px"' : ''}>` + playlistShelf(gap) + recentShelf(recentSize, gap, mark.recents ? 'new' : '') + `</div>`;

const today = page();

const proposals = [
  {
    title: 'Today',
    text: 'With the player, the page ends right above it. Without it, about 80 dp of empty background stay under "Recently added": the page looks cut short.',
    need: 'For reference.',
    off: today + `<div class="gap" style="position:absolute;left:0;right:0;bottom:24px;height:44px">≈ 80 dp empty</div>` + navbar,
    on: today + player,
  },
  {
    title: 'The "Resume" card takes the room',
    text: 'When nothing plays, the big card grows by the free height; when playback starts and the player appears, it shrinks back, smoothly. The page always ends at the bottom of the screen, on any phone.',
    need: 'Code: the card\'s height follows the free space (measured, as in the earlier trial), animated. Nothing new to read.',
    off: page({ posterH: 222, mark: { poster: true } }) + navbar,
    on: today + player,
  },
  {
    title: 'The player stays, ready to resume',
    text: 'The bar is always there. When nothing plays, it shows the video where you stopped, paused, with a play button: "Resume · Music, video 2 of 8". One tap and it starts. The bottom of the screen never changes.',
    need: 'Code: the mini player gets a "stopped" state fed by the last playback. It repeats what the big card says, one level down.',
    off: today + `<div class="mini new" style="outline-offset:-2px">
        <div class="row">${wave([6, 6, 6, 6, 6], '#7a6a60')}
          <div class="grow" style="margin-left:4px"><div class="ell" style="font-size:12px">Resume · Ky — L'appel</div><div class="sub" style="font-size:10px">Music · video 2 of 8</div></div>
          <span class="play" style="width:30px;height:30px;font-size:11px">▶</span></div>
        <div class="nav"><i></i></div></div>`,
    on: today + player,
  },
  {
    title: 'More air between the blocks',
    text: 'The free height is shared between the gaps around the panels instead of piling up at the bottom. When the player comes back, the gaps tighten again.',
    need: 'Code: spacing computed from the free height. Discreet, but the page looks finished without adding anything.',
    off: header + poster() + `<div class="new" style="margin:0 3px">` + playlistShelf(22) + recentShelf(73, 22) + `</div>` + navbar,
    on: today + player,
  },
  {
    title: 'A "Shuffle everything" button',
    text: 'Where the player goes, a large amber button: "Shuffle everything". When nothing plays, the bottom of the screen offers to start listening; once it plays, the player takes its place.',
    need: 'Code: one button calling an existing action (shuffle all of the main side). Amber, as a primary action should be.',
    off: today + bottom(`<div class="shuffle new">⇄ Shuffle everything</div>`) + navbar,
    on: today + player,
  },
  {
    title: 'Quick actions',
    text: 'When nothing plays, a row of shortcuts takes the player\'s place: shuffle everything, add from this phone, import a mixtape.',
    need: 'Code: three chips calling existing actions. Nothing about the hidden side may appear here.',
    off: today + bottom(`<div class="row new" style="gap:6px;padding:0 8px;overflow:hidden;margin:0 4px"><span class="chip">⇄ Shuffle all</span><span class="chip">＋ From this phone</span><span class="chip">⇩ Import</span></div>`) + navbar,
    on: today + player,
  },
  {
    title: '"Recently added" grows',
    text: 'When nothing plays, the recent videos get bigger tiles and the last panel stretches down to the bottom; they shrink back when the player appears.',
    need: 'Code: the tile size follows the free height, animated. The rows of tiles move a little when playback starts or stops.',
    off: page({ recentSize: 112, mark: { recents: true } }) + navbar,
    on: today + player,
  },
];

document.getElementById('grid').innerHTML = proposals.map((p, i) => `
  <figure>
    <div class="pair">
      <div><div class="phone"><div class="screen">${p.off}</div></div><div class="state">Nothing playing</div></div>
      <div><div class="phone"><div class="screen">${p.on}</div></div><div class="state">Playing</div></div>
    </div>
    <figcaption>
      <div class="n">${i === 0 ? 'Reference' : `0${i}`}</div>
      <h2>${p.title}</h2>
      <p>${p.text}</p>
      <div class="need">${p.need}</div>
    </figcaption>
  </figure>`).join('');
