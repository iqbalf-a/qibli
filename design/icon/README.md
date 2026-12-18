# Qibli launcher icon — "5 Waktu"

Sun path over the horizon with five dots for the five daily prayers; the
brightest dot is Dhuhr. Inkstone Teal palette with a soft glow.

- `final.py` (uses `lib.py`) writes the SVG layers:
  `full.svg` (legacy icon), `fg.svg` + `bg.svg` (adaptive icon),
  `mono.svg` (Android 13+ themed icon).
- Render each SVG to a 1024×1024 PNG, then resize into
  `android/app/src/main/res/mipmap-*/` (48/72/96/144/192 px for
  `ic_launcher.png`, 108/162/216/324/432 px for the adaptive layers).
