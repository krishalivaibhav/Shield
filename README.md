# Shield

**Ads off. Claude in view.** A Safari app for macOS that blocks ads, trackers, annoyances and YouTube ads, plus **ShieldPilot**: lets Claude (via Claude Code) work in your real Safari while you watch every step.

[![Watch the 32-second demo](docs/media/shield-poster.jpg)](docs/media/shield-demo.mp4)

▶ **[Watch the demo (32 s, MP4, with sound)](docs/media/shield-demo.mp4)**

| | |
|---|---|
| ![Ads dissolving as the Shield line sweeps across a page](docs/media/shield-wipe.jpg) | **133,720 blocking rules** across three content blockers, each under Safari's 150,000-rule limit. **ShieldPilot**: Claude reads pages, fills whole forms in one call, shows what it sees, and never presses Submit, Pay or Sign in: those become numbered steps for you. |

Licensed under GPL-3.0 (see [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)).

| Component | Type | What it does |
|---|---|---|
| **Shield** (app) | SwiftUI host app | Shows each extension's state, rule counts and last update time. Has **Update filters**, **Open Safari Extensions settings**, and an allowlist editor. |
| **ShieldAds** | Content blocker | EasyList |
| **ShieldPrivacy** | Content blocker | EasyPrivacy + Peter Lowe's list |
| **ShieldAnnoyances** | Content blocker | Fanboy's Social + EasyList Cookie |
| **ShieldPilot** | Safari Web Extension (MV3) | Claude browser agent. Toolbar button opens a chat panel on the page; Claude reads the page, takes screenshots, clicks, types, scrolls and navigates in the current tab. Calls the Anthropic API directly with your own key (Settings ⚙︎ in the panel), default model Opus 5.5 with server-side refusal fallback. Asks before irreversible actions. Clicks/typing are synthetic DOM events, so some sites (rich editors, some logins/payments) may ignore them. |
| **ShieldTube** | Safari Web Extension (MV3) | Removes ads from YouTube player responses, skips or fast-forwards any ad that still plays, and hides banner and promoted ads. Its only host permission is `*://*.youtube.com/*`. |

The lists are split across three extensions so each stays under Safari's limit of 150,000 rules per extension. The lists include element-hiding rules (`css-display-none`), so empty ad boxes collapse.

## 1. Set your signing team (once)

1. In Xcode, open **Settings → Accounts** and add your Apple ID.
2. Copy your 10-character Team ID. It is shown under your team in Accounts, or at developer.apple.com → Membership.
3. In **`Config/Signing.xcconfig`**, set:
   ```
   DEVELOPMENT_TEAM = AB12CD34EF
   ```
   You can also change `SHIELD_BUNDLE_PREFIX` there if you want different bundle IDs.
4. Regenerate the project with `xcodegen generate`.

Signing is set to Automatic. The App Group is `$(TeamIdentifierPrefix)$(SHIELD_BUNDLE_PREFIX)`. Because it has the Team ID prefix, macOS needs no separate group registration, and the group ID follows your team automatically.

## 2. Build and run

```sh
brew install xcodegen          # once
xcodegen generate              # creates Shield.xcodeproj from project.yml
open Shield.xcodeproj          # then choose the Shield scheme and press Run
```

If Xcode asks you to trust the SafariConverterLib build-tool plugin, click **Trust & Enable**.

To build from the command line:
```sh
# Ad-hoc build (no Apple ID needed); this only checks that everything compiles:
xcodebuild -project Shield.xcodeproj -scheme Shield -derivedDataPath /Volumes/XcodeDisk/DerivedData/Shield \
  -skipPackagePluginValidation CODE_SIGN_IDENTITY=- build
# After setting DEVELOPMENT_TEAM, drop CODE_SIGN_IDENTITY=- and add -allowProvisioningUpdates
```

Safari only loads extensions from a properly signed app. An ad-hoc build will not show up in Safari unless you turn on **Safari → Develop → Developer Settings → Allow unsigned extensions**, and that setting resets every time Safari quits. For normal use, run the app once from Xcode after you set your team. You can also copy the built `Shield.app` into /Applications.

## 3. Enable in Safari

1. Launch Shield once. This registers the extensions.
2. Open **Safari → Settings → Extensions**. You can also click **Open Safari Extensions settings** in the app.
3. Check **ShieldAds**, **ShieldPrivacy**, **ShieldAnnoyances** and **ShieldTube**.
4. Select **ShieldTube** and set it to **Allow** on youtube.com: **Edit Websites… → youtube.com → Allow**. You can also click the extension's toolbar icon on YouTube and choose "Always Allow on This Website".
5. Click **Refresh status** in the app. Every row should say **On**.

## 4. Update filters

- **From the app:** click **Update filters**. The app downloads every list and converts it in-process with SafariConverterLib. It writes `Filters/<Blocker>.json` into the App Group container, then calls `SFContentBlockerManager.reloadContentBlocker` for each blocker. Each extension uses the container copy if one exists. Otherwise it uses the copy bundled inside it.
- **Refresh the bundled fallback lists** (the developer path), then rebuild:
  ```sh
  swift run --package-path Tools/ShieldConverter -c release \
    --scratch-path /Volumes/XcodeDisk/DerivedData/ShieldConverter shield-convert "$PWD"
  ```
  This prints the rule counts and checks each output parses as a JSON array. It writes `Extensions/<Blocker>/blockerList.json` and `App/Resources/BundledFilters.json`.

## Allowlist

Domains you add in the app are saved to `allowlist.json` in the App Group. When Safari asks a content blocker for its rules, the extension adds one rule as the **last** rule:
`{"trigger":{"url-filter":".*","if-domain":["*example.com"]},"action":{"type":"ignore-previous-rules"}}`.
The `*` prefix also covers subdomains. Changing the allowlist reloads all three blockers. ShieldTube is not affected by the allowlist; to stop it on a site, turn it off in Safari's per-site settings.

## Design notes

- **Conversion happens at runtime, inside the app.** `Tools/ShieldConverter` is a Swift package with two parts: the `ShieldCore` library (list catalog plus download and convert) and the `shield-convert` CLI. The app links `ShieldCore` directly, which pulls in AdGuard's SafariConverterLib 4.3.1. A full update takes a few seconds, so there was no need to bundle a separate helper binary. The CLI uses the same code to generate the bundled fallback lists. The extensions do not link the converter; they only read JSON.
- Rules are converted with Safari 16.4 syntax. The 150k limit per extension applies, and the CLI warns if a blocker gets close to it. To split further, add a `BlockerDefinition` in `FilterCatalog.swift` and a matching target in `project.yml`; the targets are generated from one template.
- ShieldTube's `yt-main.js` runs in the page's MAIN world at `document_start`. It wraps `JSON.parse`, `Response.prototype.json` (for `/youtubei/v1/player|next|reel`) and the `ytInitialPlayerResponse` and `ytInitialData` globals, and deletes `adPlacements`, `playerAds`, `adSlots` and `adBreakHeartbeatParams`. `yt-skip.js` is the fallback. `yt-hide.css` hides display ads.
- YouTube changes often. If ads come back, the CSS selectors and skip-button selectors are the first things to update.

## ShieldPilot remote control (Claude Code ⇄ Safari)

- **PilotBridge** (`Tools/PilotBridge`, LaunchAgent `com.krishalivaibhav.pilotbridge`, runs from `~/Library/Application Support/PilotBridge/` — copy `bridge.mjs`/`mcp.mjs` there after edits). Claude Code's `safari` MCP server (`mcp.mjs`) relays browser tools to the extension. Only loopback `Host` headers and extension origins are accepted (DNS-rebinding guard). `upload_file` reads files under `~` or `/Volumes`, never hidden files or `~/Library`.
- **Steps for the user:** `mark_for_user` numbers hand-offs in order. The page shows a pill "Your step N of M · Done · Next step"; Done jumps to the next step. Steps survive Safari restarts (re-matched by URL). `close_tab` refuses marked tabs.
- **Panel:** with Remote on, the panel shows Claude's tab (Go), your numbered steps (Go) and a chat with the Claude Code session (`tell_user` / `check_messages`; panel messages are appended to the next browser tool result, or pushed live with `PILOT_CHANNEL=1` + Claude Code channels).
- **Where is Claude:** every tab shows a floating pill ("Claude is working here" / "Claude is in <tab> · Go to tab"). Tab titles carry invisible markers (U+2063 Claude's tab, U+2064 a user step).
- LaunchAgent plists in the repo use `/Users/YOUR_USER`: replace it with your home folder before loading them.
- **PilotGlow** (`Tools/PilotGlow`, app in `~/Applications/PilotGlow.app`, LaunchAgent `com.krishalivaibhav.pilotglow`): reads Safari's tab bar through the Accessibility API and draws a pulsing orange glow on Claude's tab and an amber outline on step tabs, in normal and fullscreen windows. Needs **Privacy & Security → Accessibility**. Build: `xcrun swiftc -O Tools/PilotGlow/main.swift -o …/PilotGlow.app/Contents/MacOS/PilotGlow`, sign with your Apple Development identity. `PilotGlow --dump` prints what it sees.
- **Forms:** `read_form` lists every field on the page (off-screen too) with its question, options, hints and value; `fill_form` fills many fields in one call by id or question words (text, select, radio, checkbox groups, tag inputs), reads them back, and never presses submit.
- **Never edit files inside /Applications/Shield.app** (breaks the signature; Safari drops the extension). Rebuild with xcodebuild and `ditto` the Release app, then `lsregister -u` the DerivedData copy to avoid duplicate extensions in Safari.
