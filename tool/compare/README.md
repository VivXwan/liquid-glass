# Side-by-side checks against the original

1. `npm i playwright && npx playwright install chromium` (in a folder of your own; headless, no app installed).
2. The site: `node crop.mjs https://liquidglass.onemorethink.dev/docs/button web.png 440 1930 520 480 [press-index]`
   (a 2× crop of the Button props demo; `press-index` holds a press on that glass host, given
   by its index or by its text, e.g. `"Hold and drag"`).
3. Flutter: `./shoot.sh OUT_DIR flutter SCENE=compare [PRESS=Clear]` (the same demo at 2×, `example/lib/compare.dart`).
4. `python3 sbs.py web.png OUT_DIR/flutter.png sbs.png`

Options for `crop.mjs` (environment variables):
- `EVAL='js'`: run a script on the page first, e.g. narrow the Button demo's first row to 3 px:
  `EVAL="(() => { const b=[...document.querySelectorAll('[data-glass-host]')].filter(b => b.textContent.trim()==='Clear'); const r=b.map(x=>x.getBoundingClientRect().top+scrollY); b[r.findIndex(t=>Math.abs(t-1960)<200)].parentElement.style.gap='3px' })()"`
  (the example's compare scene takes the same as `--dart-define=ROW_GAP=3`).
- `EVAL_WAIT=ms`: how long to wait after `EVAL` (default 1000).
- `HOVER='text'`: rest the pointer on the glass host whose text contains it, then wait
  `HOVER_WAIT` ms (default 2500): the Search demo buds its droplets on hover.
- `DRAG='dx,dy'`: with a press, glide the pointer that far over 200 ms and hold it there
  `DRAG_HOLD` ms (default 450); `LET_GO=ms` then lets go and waits that long. The example takes
  the same as `--dart-define`s (`PRESS="Hold and drag" DRAG=120,40 LET_GO=120`).
- `NOGL=1`: launch with WebGL off, so the site shows its plain CSS look (the example's
  `--dart-define=PLAIN=true`).
- `SETTLE=1`: resize the viewport by a pixel and back, then wait 3 s, so every glass has
  re-read its surroundings once all of it has drawn.

The example's capture can also press a point (`PRESS_AT=x,y`, logical px) and hold it for
`PRESS_HOLD` ms. `SCENE=choice` is the Card demo's second card in dark mode, at (40, 40), with
its first row a choice: the site's side is captured by hiding the demo's moving rows and marking
that row `data-glass-item` before the press (`DARK=1 node choice.mjs OUT_DIR`).

`SCENE=card` is the whole Card demo under reduced motion (its rows of colour still), the stage at
the top-left: `node card.mjs OUT_DIR` captures the site's stage (`DARK=1`, `NOGL=1` as above; the
example's `DARK=true`, `PLAIN=true`). Build the example with `GLASS_SHADER_FROST=true` to frost in
the shader, as the original does, instead of in a blur pass of its own; `STRESS=n` stacks n more
cards over the stage, and `STATS_MS` lengthens what `GLASS_STATS` watches.

`SCENE=tabs` is the Tabs demos (the basic one at (40, 40), its labels in Geist, as the example
bundles it); `node tabs.mjs OUT.png` crops the site's control (`GROUP=Billing` for the custom
demo) after an `ACTION`: `hold:Week`, `drag:Week:80`, or `click:Year` with `FRAMES=k`, which
drives the page's animation frames by hand and captures exactly k frames after the click. The
example takes the same as `PRESS=Year PRESS_HOLD=0 LET_GO=0 FRAMES=k` (frames of 1/60 s each,
`GlassStats.debugFrameDt`), so the two line up frame for frame.

`SCENE=group` is the Button Group demo, its stage (576 × 288) at the top-left; the site's stage
is `node crop.mjs https://liquidglass.onemorethink.dev/docs/button-group OUT.png 394 504.375 576 288`
(`HOVER=Back HOVER_WAIT=1200` to bring in Back's word; `PRESS=Archive` to press). The example's
`HOVER_AT=124,144` rests the mouse on Back's icon (`HOVER=label` finds a Text, and Back's word is
hidden until hovered).

`SCENE=action` is the Action Button demo, 480 × 200 about it: `ACTION=click|hold|reset node
action.mjs OUT.png` (`AT=ms` after the click; the site's sweep is turned off). The example takes
`PRESS="Deploy to production" PRESS_HOLD=0 LET_GO=ms`, and for reset `PRESS2="Start over"
LET_GO2=ms` too. The site's screenshot lands ~100 ms after `AT`, so the pending light looks a
little stronger in the example at the same number.

`SCENE=slide` is the compact Slide to Confirm demo at (48, 48): `ACTION=drag:dx|release:dx|confirm
node slide.mjs OUT.png` crops the site's with 48 px around it (`LABEL` picks another demo). The
example takes `PRESS_AT=96,96 DRAG=dx,0` with `DRAG_HOLD` and `LET_GO` (to confirm, `DRAG=256,0
DRAG_HOLD=100 LET_GO=800` for pending, `2400` for success).

`SCENE=slider` is the Slider demo (Brightness) at (48, 48): `ACTION=hold|drag:dx|release:dx node
slider.mjs OUT.png` crops the site's with 48 px around it. The example presses the thumb with
`PRESS_AT=208,92.25` (and `DRAG=dx,0 DRAG_HOLD=ms`).

`SCENE=switch` is the Switch demo (Notifications) at (48, 48): `ACTION=hold|click node switch.mjs
OUT.png` (`AT=ms` after a click). The example presses the knob with `PRESS_AT=90.9,66.8`.

`SCENE=checkbox` is the Checkbox demo (Remember this device; Circle) at (48, 48): `ACTION=hold|click|circle
node checkbox.mjs OUT.png` (`AT=ms` after a click). The example presses the first box with
`PRESS_AT=59,59` and the circle with `PRESS_AT=59,97`.

On Android, `android_screen.sh opengles|vulkan OUT.png [defines]` runs the example with that
Impeller backend on the connected device or emulator and saves a screenshot: the two should
match (they do within 2 levels on the compare and droplet scenes).
