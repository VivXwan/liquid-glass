# Side-by-side checks against the original

1. `npm i playwright && npx playwright install chromium` (in a folder of your own; headless, no app installed).
2. The site: `node crop.mjs https://liquidglass.onemorethink.dev/docs/button web.png 440 1930 520 480 [press-index]`
   (a 2× crop of the Button props demo; `press-index` holds a press on that glass host).
3. Flutter: `./shoot.sh OUT_DIR flutter SCENE=compare [PRESS=Clear]` (the same demo at 2×, `example/lib/compare.dart`).
4. `python3 sbs.py web.png OUT_DIR/flutter.png sbs.png`
