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
