// Scroll effects: things slide in as they come into view, clips play only
// while on screen, and a few pictures move with the scroll. All of it is
// skipped for people who turn motion off on their device.
{
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const root = document.documentElement;

  // Clips play while visible and pause when scrolled away (saves phone battery).
  const clips = [...document.querySelectorAll('video.clip')];
  const clipWatch = new IntersectionObserver((entries) => {
    for (const e of entries) {
      const v = e.target;
      if (e.isIntersecting) v.play().catch(() => {});
      else v.pause();
    }
  }, { threshold: 0.25 });
  clips.forEach((v) => clipWatch.observe(v));

  if (still) {
    root.classList.add('still');
  } else {
    root.classList.add('moving');

    // Slide things in once, as they first come into view.
    const revealWatch = new IntersectionObserver((entries) => {
      for (const e of entries) {
        if (!e.isIntersecting) continue;
        e.target.classList.add('in');
        revealWatch.unobserve(e.target);
      }
    }, { threshold: 0.15, rootMargin: '0px 0px -8% 0px' });
    document.querySelectorAll('.reveal').forEach((el) => revealWatch.observe(el));

    // Stagger lists: each child gets its place in line.
    document.querySelectorAll('.stagger').forEach((list) => {
      [...list.children].forEach((child, i) => child.style.setProperty('--i', i));
    });

    // Scroll-linked motion: --p runs from 0 (just below the screen) to 1 (just above it).
    const linked = [...document.querySelectorAll('[data-scroll]')];
    const bar = document.querySelector('.progress');
    const top = document.querySelector('.top');
    let ticking = false;
    const update = () => {
      ticking = false;
      const vh = innerHeight;
      for (const el of linked) {
        const r = el.getBoundingClientRect();
        if (r.bottom < -200 || r.top > vh + 200) continue;
        const p = Math.min(1, Math.max(0, (vh - r.top) / (vh + r.height)));
        el.style.setProperty('--p', p.toFixed(4));
      }
      root.style.setProperty('--sy', Math.round(scrollY));
      const max = root.scrollHeight - vh;
      if (bar) bar.style.transform = `scaleX(${max > 0 ? scrollY / max : 0})`;
      if (top) top.classList.toggle('scrolled', scrollY > 8);
    };
    const onScroll = () => {
      if (!ticking) {
        ticking = true;
        requestAnimationFrame(update);
      }
    };
    addEventListener('scroll', onScroll, { passive: true });
    addEventListener('resize', onScroll);
    update();
  }
}
