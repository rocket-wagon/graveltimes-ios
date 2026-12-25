# Gravel Times for iPhone

A native shell around [graveltimes.com](https://www.graveltimes.com) that adds what a web app can't do:
**Live Activities**. Follow a car and its stage times, position and on-stage clock appear on the Lock
Screen and in the Dynamic Island.

- The main screen *is* the web app (a `WKWebView`), so every existing feature works as is.
- **Per competitor you follow, choose Off / Alerts / Lock Screen** on the web app's Competitors page
  (the three-way switch appears only inside this app; a browser shows a single Alerts toggle).
  - **Alerts**: native notifications for each new stage time, penalty or retirement.
  - **Lock Screen** (up to 2): a Live Activity that starts by itself on rally day (push-to-start) and
    is updated by push, instead of separate alerts. If it doesn't come up, alerts resume.
- **Settings → Live Activities on this iPhone** opens a native panel: what's on the Lock Screen, end
  one, or start one by hand for any car in a live rally. Its **Data source** section is for testing.
- Positions come from the web app's own scoring code (`model.js`, run in JavaScriptCore), so the
  Lock Screen always agrees with the team page.

Companion to the web app repo, [stage-times](https://github.com/rocket-wagon/stage-times).

## What's where
| Path | What |
|---|---|
| `project.yml` | XcodeGen project definition. **The `.xcodeproj` is generated from it and not committed.** |
| `App/` | The app: `GravelTimesApp` (entry), `ContentView` (web view, launch splash, deep links, bridge messages), `WebView` (WKWebView + JS bridge), `SplashView` (animated launch splash, designed in `Design/splash.html`), `WebStore` (Keychain backup of key localStorage values), `PushNotifications` (native alerts, APNs token), `LiveActivitySheet` (the native panel), `LiveActivityManager` (start/update/end, Lock Screen picks, push token registration), `LiveFeed` (fetching live files with 304s), `CoreModel` (runs the JS), `AppSettings` (production vs. test data). |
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
5. On the Competitors page, follow someone and set them to **Lock Screen** (or **Alerts**), then lock
   the phone. To start one by hand: Settings → **Live Activities on this iPhone**, under **Follow a car** pick a
   rally and a car, then **Follow on Lock Screen**.

There's nothing to follow unless a rally is live, so use a replay (next section).

Tip: in Debug builds the web view can be inspected. On the Mac, Safari → Settings → Advanced → "Show
features for web developers", then Develop → your iPhone → the page.

## Testing with a replay
The stage-times repo has a replay server that plays past rallies back as if they were live
(stage-times README → "Replaying a rally"). On the Mac, in the stage-times checkout:

    node tools/replay-server.mjs --archive 2026:olympus_rally_2026 --speed 20
    node server.js --live http://localhost:8799/live/      # the web app, reading the replay

Then in the iPhone app: Settings → **Live Activities on this iPhone** → **Data source** → enter the Mac's IP address (`ipconfig getifaddr en0`)
→ **Use replay on this computer**. The web view and the Live Activity both switch to the replay. The
phone must be on the same Wi-Fi. iOS asks once for **local network** access; allow it. "Back to
graveltimes.com" switches back.

Drive the replay from the Mac (keys in its terminal, or http://localhost:8799/) and watch the Lock
Screen: times post, positions change, the on-stage clock runs. Recordings of real rallies
(`--recording`) also show corrections and late penalties.

`node tools/test-core.mjs --check http://localhost:8799/live/event1.json` checks that `activity.js`
gives every car the same positions as the web app.

## How updates reach the Lock Screen
- **By push (the normal path).** The **Cloudflare Worker** (stage-times `worker/`) is the single poller of
  the live files. For each change it works out the car's new `ContentState` (it runs `activity.js`, with
  the same `model.js`) and sends an APNs `liveactivity` push to every registered activity token.
  Topic `com.graveltimes.app.push-type.liveactivity`; payload `{"aps":{"timestamp":…,"event":"update",
  "content-state":{…}}}`. Pushes go to `api.sandbox.push.apple.com` for Xcode builds and
  `api.push.apple.com` for TestFlight / App Store. The APNs key is a Worker secret.
- **Push-to-start (iOS 17.2+).** The app registers a push-to-start token plus its Lock Screen picks
  (`/la/start-token`); on rally day the Worker starts the Live Activity with no need to open the app.
- **While the app is open** it also checks the car's live file every 15 s and updates the activity
  itself, so an open app catches up at once.
- **No double alerts.** The app links its activity tokens to its alert token (Worker table `la_quiet`),
  so this phone gets no plain alert for a car whose Live Activity is running (10-minute grace after a
  start, so alerts resume if the activity never comes up).
- `content-state` is decoded with ActivityKit's default decoder, so dates (`updatedAt`, `startedAt`,
  `firstCar`) must be **numbers of seconds since 2001-01-01**, not ISO strings. See the comment in
  `Shared/GravelTimesActivityAttributes.swift`.
- The panel's **Request push tokens** switch (Data source) shows each activity's token for by-hand tests.
- Full history and checklist: stage-times `worker/HANDOFF-live-activity-push.md`.

## Web page ↔ app bridge
Inside the app, the web page sees `window.GravelTimesNative = { liveActivities: true, version: 2, push: true,
pushPermission, pushToken? }` and can send (`window.webkit.messageHandlers.gravelTimes.postMessage(…)`):

| Message | What it does |
|---|---|
| `{action: 'follows', uids, lockScreen}` | The Lock Screen picks (sent on every page load and change). |
| `{action: 'requestPush'}` | Asks for notification permission; answered with `window.__gtPush({token, env, permission})`. |
| `{action: 'ready'}` | The first screen is drawn: ends the launch splash (else it ends after 5 s). |
| `{action: 'openLiveActivities'}` | Opens the native panel (Settings → Live Activities on this iPhone). |
| `{action: 'startLiveActivity', slot: 1, car: '24'}` / `{action: 'endLiveActivities'}` | Start one / end all by hand. |
| `{action: 'store', key, value}` | Sent by the app's own startup script, not the page: keeps the Keychain backup (`WebStore`) of the sync session, follows, settings, alert choices and push registration current, so they survive deleting the app. |

## Keeping model.js in sync
`App/JS/model.js` is a copy of stage-times `public/js/model.js`, minus the `export` keywords (it
runs in JavaScriptCore, which has no ES modules). After scoring changes in stage-times:

    scripts/sync-model.sh            # expects ../stage-times; or pass its path
    node tools/test-core.mjs --check http://localhost:8799/live/event1.json
    git commit -am "Sync model.js"

## Known limits
- Web push doesn't work inside a WKWebView, so this app's alerts are native (APNs); the home-screen web
  app keeps web push.
- Plain-http test servers are allowed only on the local network (`NSAllowsLocalNetworking`).
- On TestFlight, not the App Store. TestFlight builds expire 90 days after upload. For an App Store
  release: privacy details, screenshots, and App Review's rule against apps that are "just a website"
  (Live Activities and native alerts are the native features that answer that).
- Switching between a debug build and TestFlight leaves a dead push-to-start token: delete and reinstall
  the app (the Keychain backup keeps your settings). Deleting the app also resets developer-profile trust
  (Settings → General → VPN & Device Management).
