# Gravel Times for iPhone

A native shell around [graveltimes.com](https://www.graveltimes.com) that adds what a web app can't do:
**Live Activities**. Follow a car and its stage times, position and on-stage clock appear on the Lock
Screen and in the Dynamic Island.

- The main screen *is* the web app (a `WKWebView`), so every existing feature works as is.
- The ⚡ button opens a native panel: pick a live rally and a car, then **Follow on Lock Screen**.
- Positions come from the web app's own scoring code (`model.js`, run in JavaScriptCore), so the
  Lock Screen always agrees with the team page.

Companion to the web app repo, [stage-times](https://github.com/rocket-wagon/stage-times).

## What's where
| Path | What |
|---|---|
| `project.yml` | XcodeGen project definition. **The `.xcodeproj` is generated from it and not committed.** |
| `App/` | The app: `GravelTimesApp` (entry), `ContentView` (web view, ⚡ button, deep links), `WebView` (WKWebView + JS bridge), `LiveActivitySheet` (the native panel), `LiveActivityManager` (start/update/end, polling), `LiveFeed` (fetching live files with 304s), `CoreModel` (runs the JS), `AppSettings` (production vs. test data). |
| `App/JS/model.js` | **Generated** copy of stage-times `public/js/model.js` (`scripts/sync-model.sh`). Don't edit it here. |
| `App/JS/activity.js` | Works out one car's Live Activity state with model.js. |
| `Shared/GravelTimesActivityAttributes.swift` | The Live Activity's data (`ActivityAttributes` + `ContentState`) and its wording, compiled into both targets. |
| `LiveActivity/` | The widget extension: Lock Screen and Dynamic Island views (with Xcode previews). |
| `Config/` | Build settings; your Team ID goes in the git-ignored `Local.xcconfig`. |
| `tools/test-core.mjs` | Tests `activity.js` with Node against a live file or the replay server. |

Bundle IDs: app `com.graveltimes.app`, extension `com.graveltimes.app.LiveActivity`. URL scheme:
`graveltimes://` (`graveltimes://r/live-1/team/24` opens that team page;
`graveltimes://follow?slot=1&car=24` starts a Live Activity for car 24 in live slot 1). iOS 17+, iPhone, portrait.

## First-time setup
1. **Install Xcode** from the Mac App Store (it's large) and open it once to finish setup. Then:
   `sudo xcode-select -s /Applications/Xcode.app` (only needed if `xcode-select -p` still shows
   `CommandLineTools`).
2. `brew install xcodegen`
3. **Team ID:** `cp Config/Local.xcconfig.example Config/Local.xcconfig` and put your Team ID in it.
   It's at developer.apple.com → Account → Membership details, 10 characters.
4. `xcodegen generate && open GravelTimes.xcodeproj`
5. In Xcode → Settings → Accounts, sign in with your Apple Developer account.
6. Signing is **automatic**. The first build registers both bundle IDs in your developer account,
   with the Push Notifications capability (the app's entitlements include `aps-environment`, for Live
   Activity push tokens). You don't need to create anything by hand on developer.apple.com. If you
   prefer to, create two App IDs, `com.graveltimes.app` (enable Push Notifications) and
   `com.graveltimes.app.LiveActivity`.

### No paid team in Xcode yet?
Xcode → Settings → Accounts must list your paid team. An organization (LLC) membership only appears once
Apple has finished verifying the enrollment, and only for an Apple ID that's a member of the team. Until
then you can sign with the free **Personal Team**: in `Config/Local.xcconfig`, set `DEVELOPMENT_TEAM` to
the Personal Team's ID and add `GT_ENTITLEMENTS = App/GravelTimes-free.entitlements`. That drops the push
entitlement, which a Personal Team can't sign. Live Activities still work (updated while the app is
open, without push tokens), but builds expire on the phone after 7 days.

## Running on your iPhone
1. Connect the phone by cable (or the same Wi-Fi once paired). Trust the computer.
2. On the phone: **Settings → Privacy & Security → Developer Mode → On** (it restarts).
3. In Xcode choose the phone as the run destination (top bar), pick the **GravelTimes** scheme, then
   Run (⌘R).
4. The first time, if the phone says the developer isn't trusted: Settings → General → VPN & Device
   Management → your developer app → Trust.
5. In the app tap ⚡, pick a rally and a car, then **Follow on Lock Screen**, and lock the phone.

There's nothing to follow unless a rally is live, so use a replay (next section).

Tip: in Debug builds the web view can be inspected. On the Mac, Safari → Settings → Advanced → "Show
features for web developers", then Develop → your iPhone → the page.

## Testing with a replay
The stage-times repo has a replay server that plays past rallies back as if they were live
(stage-times README → "Replaying a rally"). On the Mac, in the stage-times checkout:

    node tools/replay-server.mjs --archive 2026:olympus_rally_2026 --speed 20
    node server.js --live http://localhost:8799/live/      # the web app, reading the replay

Then in the iPhone app: ⚡ → **Data source** → enter the Mac's IP address (`ipconfig getifaddr en0`)
→ **Use replay on this computer**. The web view and the Live Activity both switch to the replay. The
phone must be on the same Wi-Fi. iOS asks once for **local network** access; allow it. "Back to
graveltimes.com" switches back.

Drive the replay from the Mac (keys in its terminal, or http://localhost:8799/) and watch the Lock
Screen: times post, positions change, the on-stage clock runs. Recordings of real rallies
(`--recording`) also show corrections and late penalties.

`node tools/test-core.mjs --check http://localhost:8799/live/event1.json` checks that `activity.js`
gives every car the same positions as the web app.

## How updates reach the Lock Screen
**Now (phase 1):** the app checks the car's live file every 15 s **while it's open**, and updates the
Live Activity itself. iOS suspends an app soon after it leaves the screen. After that, the Lock Screen
keeps the last state, and its "Updated … ago" line shows how old that is. Opening the app catches up
at once.

**Next (phase 2): background updates by push.** Live Activities are built to be updated by APNs pushes
while the app is closed. The pieces:
- The app already asks ActivityKit for a **push token per activity**. With "Request push tokens" on,
  it's shown in the ⚡ panel and printed to the Xcode console, ready for a by-hand test with an
  APNs tool.
- The **Cloudflare Worker** (stage-times `worker/`) already polls every live file and works out what
  changed per car for web push. It would also keep a table of Live Activity tokens (`car`, `slot`,
  `token`), work out the new `ContentState` (it can run `activity.js` the same way, since it already
  bundles `model.js`), and send an APNs `liveactivity` push to each token.
- It needs an **APNs auth key** (developer.apple.com → Keys → new key with APNs → a `.p8` file plus
  its Key ID and your Team ID) stored as Worker secrets. Pushes go to
  `api.sandbox.push.apple.com` for Xcode builds and `api.push.apple.com` for TestFlight/App Store.
  The topic is `com.graveltimes.app.push-type.liveactivity`, and the payload is
  `{"aps":{"timestamp":…,"event":"update","content-state":{…}}}`.
- `content-state` is decoded with ActivityKit's default decoder, so dates (`updatedAt`, `startedAt`,
  `firstCar`) must be **numbers of seconds since 2001-01-01**, not ISO strings. See the comment in
  `Shared/GravelTimesActivityAttributes.swift`.
- iOS 17.2+ can also **start** a Live Activity by push (a push-to-start token), e.g. when a followed
  car's rally begins, with no need to open the app.

## Web page ↔ app bridge
Inside the app, the web page sees `window.GravelTimesNative = { liveActivities: true, version: 1 }`
and can send:

    window.webkit.messageHandlers.gravelTimes.postMessage({ action: 'startLiveActivity', slot: 1, car: '24' })
    window.webkit.messageHandlers.gravelTimes.postMessage({ action: 'endLiveActivities' })
    window.webkit.messageHandlers.gravelTimes.postMessage({ action: 'openLiveActivities' })

The web app doesn't use these yet. The natural next step is a "Follow on Lock Screen" button on the
team page (`#/r/live-N/team/<car>`), shown only when `GravelTimesNative` exists. Until then, the ⚡
panel suggests the car whose team page is open.

## Keeping model.js in sync
`App/JS/model.js` is a copy of stage-times `public/js/model.js`, minus the `export` keywords (it
runs in JavaScriptCore, which has no ES modules). After scoring changes in stage-times:

    scripts/sync-model.sh            # expects ../stage-times; or pass its path
    node tools/test-core.mjs --check http://localhost:8799/live/event1.json
    git commit -am "Sync model.js"

## Known limits
- Web push (the web app's notifications) doesn't work inside a WKWebView. On this app, notifications
  will come from the native side (phase 2). The home-screen web app keeps its own.
- Plain-http test servers are allowed only on the local network (`NSAllowsLocalNetworking`).
- Not on TestFlight/App Store yet. For a release: production APNs, privacy details, screenshots, and
  App Review's rule against apps that are "just a website" (the Live Activity is the native feature
  that answers that).
