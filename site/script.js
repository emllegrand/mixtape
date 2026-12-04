// Lights up the step the demo video is showing, and fills its bar.
// Without this script the three steps simply stay fully visible.
{
  // Where each step starts in the demo, in seconds; the last value is the closing card.
  const marks = [0, 7.2, 10.85, 18.65];

  for (const section of document.querySelectorAll('.how')) {
    const video = section.querySelector('video');
    const list = section.querySelector('.steps');
    if (!video || !list) continue;
    const steps = [...list.children];
    const bars = steps.map((step) => step.querySelector('.bar b'));

    const paint = () => {
      const t = video.currentTime;
      const playing = !video.paused && t < marks[marks.length - 1];
      list.classList.toggle('synced', playing);
      steps.forEach((step, i) => {
        const from = marks[i];
        const to = marks[i + 1];
        step.classList.toggle('on', playing && t >= from && t < to);
        const done = t >= to ? 1 : t <= from ? 0 : (t - from) / (to - from);
        bars[i].style.width = `${Math.round(done * 1000) / 10}%`;
      });
      if (!video.paused) requestAnimationFrame(paint);
    };
    // The demo (3.7 MB) loads and plays only while it is on screen. Without this script it
    // keeps its controls; with reduced motion asked for, it keeps them and waits for a tap.
    if (!window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      video.controls = false;
      new IntersectionObserver((entries) => {
        if (entries[0].isIntersecting) video.play().catch(() => {});
        else video.pause();
      }, { threshold: 0.3 }).observe(video);
    }
    video.addEventListener('play', paint);
    video.addEventListener('pause', paint);
    video.addEventListener('seeked', paint);

    // A tap on a step jumps the demo to it.
    steps.forEach((step, i) => {
      step.style.cursor = 'pointer';
      step.addEventListener('click', () => {
        video.currentTime = marks[i];
        video.play().catch(() => {});
      });
    });
    paint();
  }
}

// The line between the home screen and the hidden side follows the finger.
// It sways a little until someone touches it, to show that it moves.
for (const reveal of document.querySelectorAll('.reveal')) {
  const grip = reveal.querySelector('.grip');
  let x = 56;
  let touched = false;
  const set = (value) => {
    x = Math.min(92, Math.max(8, value));
    reveal.style.setProperty('--x', x + '%');
    grip.setAttribute('aria-valuenow', String(Math.round(x)));
  };
  const fromPointer = (event) => {
    const box = reveal.getBoundingClientRect();
    set(((event.clientX - box.left) / box.width) * 100);
  };
  grip.addEventListener('pointerdown', (event) => {
    touched = true;
    grip.setPointerCapture(event.pointerId);
    fromPointer(event);
  });
  grip.addEventListener('pointermove', (event) => {
    if (grip.hasPointerCapture(event.pointerId)) fromPointer(event);
  });
  grip.addEventListener('keydown', (event) => {
    const step = { ArrowLeft: -4, ArrowRight: 4, Home: -100, End: 100 }[event.key];
    if (!step) return;
    touched = true;
    event.preventDefault();
    set(x + step);
  });

  const still = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  let visible = false;
  new IntersectionObserver((entries) => {
    visible = entries[0].isIntersecting;
    if (visible) requestAnimationFrame(sway);
  }).observe(reveal);
  const started = performance.now();
  function sway(now) {
    if (touched || still || !visible) return;
    set(56 + 7 * Math.sin((now - started) / 900));
    requestAnimationFrame(sway);
  }
}
