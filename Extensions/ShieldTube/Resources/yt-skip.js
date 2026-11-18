// ShieldTube fallback (isolated world): if an ad still plays, click "Skip",
// or mute it and jump to the end. Restores mute state afterwards.
(() => {
  'use strict';

  const SKIP_SELECTORS = [
    '.ytp-ad-skip-button',
    '.ytp-ad-skip-button-modern',
    '.ytp-skip-ad-button',
    'button[id^="skip-button"]',
    '.ytp-ad-overlay-close-button',
  ].join(',');

  let mutedByUs = false;

  function tick() {
    try {
      document.querySelectorAll(SKIP_SELECTORS).forEach((b) => b.click());

      const player = document.querySelector('.html5-video-player');
      const video = player && player.querySelector('video');
      if (!video) return;

      if (player.classList.contains('ad-showing')) {
        if (!video.muted) { video.muted = true; mutedByUs = true; }
        if (Number.isFinite(video.duration) && video.duration > 0) {
          video.currentTime = video.duration; // fast-forward to the end of the ad
        }
      } else if (mutedByUs) {
        video.muted = false;
        mutedByUs = false;
      }
    } catch (_) {}
  }

  // Cheap poll + DOM observer; both are no-ops when there are no ads.
  setInterval(tick, 250);
  new MutationObserver(tick).observe(document.documentElement, {
    subtree: true, attributes: true, attributeFilter: ['class'],
  });
})();
