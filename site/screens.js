// Two screens drawn in HTML for the landing page, because there is no screenshot to show:
// the hidden side (it is private: covers blurred, titles as bars) and a car's screen.
// Their labels stay in English in both languages, like the screenshots next to them.

const bars = `<svg viewBox="112 134 288 244" aria-hidden="true"><g fill="currentColor">
<rect x="124" y="146" width="32" height="220" rx="16"/><rect x="182" y="168" width="32" height="176" rx="16"/>
<rect x="240" y="190" width="32" height="132" rx="16"/><rect x="298" y="212" width="32" height="88" rx="16"/>
<rect x="356" y="234" width="32" height="44" rx="16"/></g></svg>`;
const lock = `<svg class="lock" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="4.5" y="10.5" width="15" height="10.5" rx="2.5"/><path d="M8 10.5V7.5a4 4 0 0 1 8 0v3"/></svg>`;

// Covers cut out of the home screenshot.
const covers = ['emotions', 'feelgood', 'music', 'poetics'];
const playlists = [['Emotions', '1 audio track'], ['Feel good', '3 videos'], ['Music', '8 videos'], ['Poetics', '3 videos']];

/** The hidden side's home screen, to put inside a `.ph`. */
function hiddenScreen(assets) {
  const cover = (i) => `${assets}c-${covers[i]}.webp`;
  const tiles = (order) => order.map((i) => `<span><span class="c"><img src="${cover(i)}" alt=""></span><span class="sk"></span></span>`).join('');
  return `<div class="hid">
  <div class="hid-top"><span class="hid-logo">${bars}</span><span><b>Hidden side</b><i>Private playlists</i></span>${lock}</div>
  <div class="hid-card"><img src="${cover(2)}" alt=""><span class="badge">PRIVATE</span><span class="sk"></span><span class="sk"></span><span class="playb"></span></div>
  <div class="hid-panel"><div class="hid-h">Other playlists</div><div class="hid-row">${tiles([1, 3, 0])}</div></div>
  <div class="hid-panel"><div class="hid-h">Recently added</div><div class="hid-row">${tiles([0, 2, 1])}</div></div>
</div>`;
}

/** A car's screen showing the playlists. `label` describes it for screen readers. */
function carScreen(assets, label) {
  const cover = (i) => `${assets}c-${covers[i]}.webp`;
  return `<div class="car" role="img" aria-label="${label}">
  <span class="car-rail"><i class="on">${bars}</i><i></i><i></i></span>
  <span class="car-main">
    <span class="car-head"><b>Mixtape</b><i>Your playlists</i></span>
    <span class="car-grid">${playlists.map(([name, count], i) => `<span><img src="${cover(i)}" alt=""><b>${name}</b><i>${count}</i></span>`).join('')}</span>
    <span class="car-now"><img src="${cover(0)}" alt=""><span class="t"><b>Another Love live in Pula, Croatia</b><i>Emotions</i></span><span class="ctl"><span class="p"></span><span class="n"></span></span></span>
  </span>
</div>`;
}

module.exports = { hiddenScreen, carScreen };
