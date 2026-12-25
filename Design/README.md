# App icon

Retro stopwatch over a vaporwave sunset ("design 3, neon outline", chosen Dec 2026), deliberately different
from the web app's mountain icon so the native app and the Home Screen web app can be told apart.

- `AppIcon.svg`, `AppIcon-tinted.svg`: the sources (1024 x 1024, full bleed: iOS applies its own mask).
- `app-icon.mjs` draws the candidates (R1-R3; R3 is the one in use), `app-icon-tinted.mjs` the tinted
  version (grayscale on black: iOS tints by brightness). The dark appearance uses the regular image.
- Rendered with headless Chrome at 1024, then through JPEG to drop the alpha channel (App Store icons
  must have none):
  `"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --window-size=1024,1024 --screenshot=out.png file://.../page.html`
  then `sips -s format jpeg -s formatOptions best out.png --out x.jpg && sips -s format png x.jpg --out AppIcon.png`.

# Live Activity

`live-activity.html` (open in a browser): the Live Activity as built (design F of the Dec 2026 review),
with screenshots in `live-activity/` from the debug gallery (`graveltimes://gallery`) rendering car 978's
replayed RallySprint. Layout per phase, the Dynamic Island, and when the Worker pushes.

# Launch splash

`splash.html`: the animated launch splash's design page (knobs for grid and hand speed); `App/SplashView.swift`
draws it with the same numbers.
