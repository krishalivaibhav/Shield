// ShieldTube fallback (isolated world): if an ad still plays, click "Skip",
// or mute it and jump to the end. Restores mute state afterwards.
//
// Cheap by design: YouTube changes element classes thousands of times a second,
// so we never watch the whole document. We watch only the player element's own
// class (YouTube adds "ad-showing" there) and do one check per animation frame.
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
  let watchedPlayer = null;
  let scheduled = false;

  function check() {
    scheduled = false;
    try {
      const player = watchedPlayer;
      const video = player && player.querySelector('video');
      if (!video) return;

      if (player.classList.contains('ad-showing')) {
        player.querySelectorAll(SKIP_SELECTORS).forEach((b) => b.click());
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

  function schedule() {
    if (!scheduled) { scheduled = true; requestAnimationFrame(check); }
  }

  const playerObserver = new MutationObserver(schedule);

  // The player element can be created late or replaced on navigation, so look
  // for it once a second and re-attach the observer when it changes.
  function attach() {
    const player = document.querySelector('.html5-video-player');
    if (player && player !== watchedPlayer) {
      playerObserver.disconnect();
      watchedPlayer = player;
      playerObserver.observe(player, { attributes: true, attributeFilter: ['class'] });
    }
    if (watchedPlayer) schedule();
  }

  setInterval(attach, 1000);
  document.addEventListener('yt-navigate-finish', attach);
})();

// Fallback: if the enforcement dialog still renders, remove it and resume playback.
(() => {
  const kill = () => {
    const m = document.querySelector('ytd-enforcement-message-view-model');
    if (!m) return;
    const dlg = m.closest('tp-yt-paper-dialog');
    (dlg || m).remove();
    document.querySelectorAll('tp-yt-iron-overlay-backdrop').forEach((b) => b.remove());
    const v = document.querySelector('video');
    if (v && v.paused) v.play().catch(() => {});
  };
  new MutationObserver(kill).observe(document.documentElement, { childList: true, subtree: true });
})();
