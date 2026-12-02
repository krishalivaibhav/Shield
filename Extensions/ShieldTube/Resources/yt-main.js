// ShieldTube: runs in the page's MAIN world at document_start, before YouTube's own
// scripts, and removes ad data from player responses so ads are never scheduled.
(() => {
  'use strict';

  // Keys that carry ad schedules / ad renderers in player responses.
  const AD_KEYS = ['adPlacements', 'playerAds', 'adSlots', 'adBreakHeartbeatParams'];

  // Delete ad keys from a response object and from the wrappers it is commonly nested in.
  // Defensive: never throws, tolerates missing/frozen fields, bounded depth.
  function strip(obj, depth = 0) {
    if (!obj || typeof obj !== 'object' || depth > 4) return obj;
    try {
      if (Array.isArray(obj)) {
        for (const item of obj) strip(item, depth + 1);
        return obj;
      }
      for (const key of AD_KEYS) {
        if (key in obj) delete obj[key];
      }
      // Anti-adblock "Ad blockers are not allowed" dialog payload.
      const mr = obj.auxiliaryUi && obj.auxiliaryUi.messageRenderers;
      if (mr && mr.enforcementMessageViewModel) delete mr.enforcementMessageViewModel;
      if (obj.playerResponse) strip(obj.playerResponse, depth + 1);
      if (obj.response) strip(obj.response, depth + 1);
    } catch (_) { /* frozen or exotic object: leave it alone */ }
    return obj;
  }

  const hasAds = (o) => o && typeof o === 'object' &&
    (AD_KEYS.some((k) => k in o) || 'playerResponse' in o || 'auxiliaryUi' in o);

  // 1. JSON.parse: covers XHR and inline JSON parsing.
  const origParse = JSON.parse;
  JSON.parse = function (...args) {
    const result = origParse.apply(this, args);
    return hasAds(result) ? strip(result) : result;
  };

  // 2. fetch: /youtubei/v1/player and /next responses are read with response.json().
  const origJson = Response.prototype.json;
  Response.prototype.json = function (...args) {
    return origJson.apply(this, args).then((data) => {
      try {
        if (/\/youtubei\/v1\/(player|next|reel)/.test(this.url || '')) strip(data);
      } catch (_) {}
      return data;
    });
  };

  // 3. Initial page load: the first player response is assigned to a global.
  for (const name of ['ytInitialPlayerResponse', 'ytInitialData']) {
    try {
      let value = strip(window[name]);
      Object.defineProperty(window, name, {
        configurable: true,
        get: () => value,
        set: (v) => { value = strip(v); },
      });
    } catch (_) {}
  }
})();
