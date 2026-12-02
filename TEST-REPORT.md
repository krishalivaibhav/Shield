# Overnight test report — 2026-12-02

Run by Claude Code against a local test page (`127.0.0.1:8765`), plus real-screen captures for the UI parts.
Nothing was submitted, sent or bought; the Flywheel step was left untouched (still step 1).

## Results

**Browser tools — all pass:** read_page (incl. icon-only buttons and shadow DOM), click (id, icon, shadow DOM), type (input, textarea, contenteditable, `<select>`, submit), key, find (off-screen), scroll (page, to top/bottom, inner container at x,y), page_text (+offset/limit), wait_for (appear / gone / timeout), upload_file, screenshot, navigate (+back/forward), new_tab / list_tabs / switch_tab / close_tab.

**Steps & tabs — all pass:** numbered marks, renumbering after clear, close refused on marked tabs, island "N for you" jumps to step 1, "Done · Next step" removes the step and jumps to the next, steps survive a Safari restart on the right page.

**Chat — all pass:** panel → Claude (appended to next tool result), check_messages, "Seen by Claude", Claude → panel (tell_user).

**Security — all pass:** web origins rejected, DNS-rebinding Host rejected, uploads of hidden files / ~/Library refused.

**Scheduler — pass:** two named agents served in turn; lease log in browser_status.

**PilotGlow — pass:** orange pulse on Claude's tab, amber outline on step tabs, works in fullscreen (tab bar visible).

## Fixed tonight
1. DNS rebinding could let a web page drive the bridge (Host header check).
2. upload_file could attach ~/.ssh, ~/.aws, ~/Library files (now refused).
3. Scheduler: lease could be revoked/corrupted during switch-back; parallel calls cleared each other's busy flag (now a counter, reserved on grant).
4. Chat long-poll leaked a closure every 25 s.
5. Bridge task waiters never timed out after a Safari service-worker restart (now 120 s).
6. One failed tab query wiped every user step; tab listeners ran before state loaded.
7. Remote leader could be replaced mid slow tool (keep-alive while running).
8. Panel chat: failed sends stuck on "Sending…", duplicate texts cleared each other (now matched by message id, failures shown).
9. Steps landed on the wrong tab after a Safari restart (re-matched by URL).
10. Step amber outline never drew (marker compare), glow missing in fullscreen (searches all windows, draws above the fullscreen toolbar), multi-display / no-display guards.
11. Panel: steps scrolled out of view under messages (messages now scroll on their own); untitled step tabs show the site name; read_page titles no longer contain the invisible marker; dead favicon/theme code removed; title marker regex no longer eats real titles starting with emoji.

## Fixed later (Dec 2)
- **Content blockers never loaded any rules.** The blocker plugins didn't link AppKit/SafariServices, so PlugInKit flagged them "misconfigured plugin", the handshake never completed and Safari timed out after 2 min (SFErrorDomain 3 / WKErrorDomain 7). Now linked, and rules are handed over as a file URL. Verified: AdSense and Google Analytics blocked, `#adbox` hidden on a real hostname (lvh.me). Element hiding does not apply on localhost/127.0.0.1, so test cosmetic rules on a real hostname.

## Needs you
- **Hover** can't trigger CSS `:hover` menus (synthetic events) — a browser limit; sites with JS hover handlers work.
- **Channel mode** (`PILOT_CHANNEL=1`) marks messages "seen" once pushed, even if Claude Code didn't enable channels. Leave it off unless you start Claude with channels.
- Nothing is committed to git yet (ShieldPilot, PilotBridge, PilotGlow, README). Say "commit" when you want it.
