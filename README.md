# Shield

A personal Safari blocker for macOS: ads, trackers, annoyances and YouTube ads.

| Component | Type | What it does |
|---|---|---|
| **Shield** (app) | SwiftUI host app | Shows each extension's state, rule counts and last update time. Has **Update filters**, **Open Safari Extensions settings**, and an allowlist editor. |
| **ShieldAds** | Content blocker | EasyList |
| **ShieldPrivacy** | Content blocker | EasyPrivacy + Peter Lowe's list |
| **ShieldAnnoyances** | Content blocker | Fanboy's Social + EasyList Cookie |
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
