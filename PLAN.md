# liquid_glass_ui: plan

A Flutter port of [Liquid Glass UI](https://github.com/bilalgursen/liquid-glass) (React + WebGL2, MIT, v3.0),
matching its look exactly, plus extras that suit Flutter apps.

## How the port works

- **Shader:** `shaders/liquid_glass.frag` is the original's lens shader from `engine.ts`, with its constants kept.
  It runs as a backdrop filter (`ImageFilter.shader`), so it reads the real pixels behind the glass. The original
  has to repaint the page into a canvas to do that (`dom-snapshot.ts`).
- **Shader inputs:** the original's 70 inputs are packed into 8 `mat4`s, because Metal allows 31 buffer slots.
  `tool/gen_uniforms.py` writes both `shaders/uniforms.glsl` and `lib/src/engine/uniform_layout.g.dart`.
- **Motion:** springs and constants come from `engine.ts` (`SPRINGS`, `GLOW`, `LIGHT`, `MIRROR`…) in
  `lib/src/engine/constants.dart`.
- **Glass inside a layer:** Impeller draws some widgets into a layer of their own: `Opacity` below 1,
  `ImageFiltered`, `ShaderMask`, and Android's stretching overscroll. Glass inside one reads that layer's
  texture, not the screen's, so it was drawn in the wrong place.
  - **What went wrong:** while a list stretched on Android, the glass showed as blank. A disabled
    control, drawn at `Opacity(0.4)`, lost its glass everywhere.
  - **The fix:** the shaders work out the screen position as `uPass + gl_FragCoord`. `uPass` is the top-left
    of the clips above the glass, floored (`glassPassOrigin`); the backdrop filter's layer fills that area.
    `FlutterFragCoord − that position` then maps screen positions into the texture.
  - **To check on a desktop:** `SUBPASS=stretch|opacity|filter` in the example puts the gallery into such a layer.

## Done: phase 0 (spike)
- [x] Shader compiles and runs on macOS (Impeller/Metal).
- [x] `GlassButton` (clear and tinted, sizes, tint, corners) over a picture, a light page and a dark page.
- [x] Hover swell, press swell, press glow and press light, cursor rim light, rim reflection of what lies around it (and, since step 2, of glass painted after it).
- [x] Capture mode in the example (`--dart-define=CAPTURE=name.png`) for screenshot checks.
- [x] Side-by-side check against the site's Button demo (tool/compare): rest and press match.
      Remaining differences: the font (the site uses Geist) and the two items marked * below.
- [x] Glass that moves without repainting (ListView items, cached subtrees, animated transforms):
      the glass works out its position and scale as each frame's scene is built, not at paint time.

## Steps

You test the example app once the whole port is done. Until then, every step is checked here before
the next one starts:

- **Look:** each component has a scene in the example that rebuilds its docs demo. It is captured at
  rest and in each state (hover, press, open, dragged), next to the same states on the site (`tool/compare`).
- **Behaviour:** widget tests for state, callbacks, keyboard and semantics; unit tests for springs and geometry.
- **Cost:** `GLASS_STATS` in a profile build, compared with the numbers above.

Each step names its source in the original (`src/components/liquid-glass/`).

### Part A: finish the engine (everything after it depends on these)

1. ✅ **Restructure the engine for reuse** (`glass-layer.tsx`). Split today's `GlassButton` into a
   `GlassLayer` widget that turns any child into glass: material, tint, swell, press light, droplets and
   corners. The button is then a thin wrapper, as in the original. Add `GlassTone`, so the label turns
   light or dark with the glass, and `GlassSwap`, which brings a new label in letter by letter out of a blur.
   *Done; droplets moved to step 3, with the blobs. All of `GlassOptics` is in; keyboard press, async
   pending and semantics are tested. The icon is now the original's size (lg: 18 px, was 17).*
2. ✅ **Groups and neighbours** (`engine.ts` COHESION, MIRROR). Add a `GlassGroup` that knows every glass in it,
   where it is and what colour it is. It does two things:
   - rims mirror glass painted after them (closes the Clear/Save difference);
   - glass within reach melts into its neighbours (`uNear*` back as numbered `mat4` slots, 4 at most).
   *Done. The top `GlassScope` is a group; `GlassGroup` makes another. Paint order comes from the
   order the glass is added to the scene. Glass painted after this one is passed to its rim as
   its body and colour. Checked against the site with the first row 1, 3, 4 and 6 px apart:
   bridges start between 3 and 4 px, are crisp, and match closely at 1 px. At exactly 3 px the
   site's bridge waist is a little thicker (its labels lay out a fraction wider). Melted glass
   antialiases with a real fwidth. Scrolling 16 glass, 8 of them melted pairs: 29–35 µs each
   on the CPU, raster 2.9 ms a frame (2.1 ms for 8 single glass).*
3. ✅ **Droplets and blobs** (`uDrops`, `uBlob`, BUD, GOOEY). Up to 4 droplets that bud off a body, and a
   second rounded box joined by a neck that stretches and snaps. Many later components need these.
   *Done: `GlassLayer.droplet` (none, apart, merged) with `GlassDrop` marking what rides on a
   droplet. One is a single droplet (Action Button); two to four bud off as a chain (Search),
   each riding along (`GlassDropRide`). The lens takes a droplet, a row and a blob, its neck,
   fade and own glass; GOOEY's motion comes with the popups (Part D). Also fixed: a button's
   canvas keeps room for its side of a bridge (step 2 missed it). Checked side by side with the
   site (profile build, so the clock runs in real time). The Action Button is the same at rest
   and through its split: neck at 430 ms, droplet free at 560 ms. Search, with GlassSearch's
   own optics, matches the site at 240, 400 and 1300 ms after the buds start: the same
   geometry, and colour within 2 levels. Its icons blurring in one by one belong to Search
   (step 24).*
4. ✅ **Pull** (PULL). A held button follows the pointer through a rubber band, stretches along the pull and
   swings back like gel. It can be turned off per button.
   *Done: `GlassLayer.pull` and `GlassButton.pull` (default on, only for glass that swells). The
   innermost glass under the press takes it, and follows the pointer outside itself until it
   is let go. The host moves and stretches, content and all; the canvas undoes the stretch and
   the lens draws it, so the glass stays a pill. Its canvas keeps room for the longest stretch.
   Checked against the site's Button `pull` row (profile build, 2× crops): dragged (120, 40),
   held, and 120 and 250 ms after letting go, the edges agree within 1 px, and it melts into
   "Stays put" the same way. A pull costs no more than a press (0.27 ms of glass a frame).*
5. ✅ **Light of a choice and a surface** (GLOW `select`, `cover`, halo). The light that fills a surface as it
   opens, and the softer light around an option chosen in it.
   *Done: a press now lights only the innermost glass under it: a button where it lands, or a
   surface around a `GlassChoice` pressed in it (or chosen with Space or Enter), with GLOW's
   `select` values measured in the choice's height. `GlassLayer.choices: false` opts a surface
   out. `GlassLayer.light(context)` lights glass that lands by itself (a press's light on a
   button; a choice's on a surface, or a press's spilling past its edge with `press: true`).
   The lens takes the light's `blob` share and its halo. The `cover` light grows with a surface
   as it opens, so it comes with GlassPopup (step 18); its values are in `GlowTune`. Checked
   against the site's Card demo in dark mode (its first row marked a choice, pressed): held,
   the light is within 4 levels of the site's along both axes. At 60 ms in and 300 ms after
   letting go, the port is 10–20 ms behind, the capture's usual lag.*
6. ✅ **Fallbacks and accessibility.** Reduced motion freezes springs at their targets. Reduced transparency,
   no Impeller (web) or a shader that fails to load gives the original's plain CSS look. Semantics and
   keyboard focus on every glass control.
   *Done: glass that is not drawn (no Impeller, the shader not loaded or failed, or drawn plainly)
   shows the original's CSS look and holds still, as the site's does without WebGL: no swell,
   pull or light. Flutter is not told of the system's "reduce transparency", so
   `GlassScope.reduceTransparency` takes it from the app; left out, the system's high contrast
   decides, and nested scopes inherit it. The plain look now has Tailwind 4's `shadow-sm`, painted
   only outside the box as CSS does, and tinted glass keeps its line. Checked against the site with
   WebGL off (the Button props demo): fills, lines and shadows within 1 level; the frost over
   colour within 6. Reduced motion was done with each feature; GlassButton has had its semantics,
   focus ring and keys since step 1, and GlassChoice chooses with Space and Enter (step 5).*
7. ✅ **Android OpenGL ES.** Flip y (`uFlipY`) when the backend needs it, and check on an emulator with
   OpenGL ES forced.
   *Done, without a flip. ImageFilter.shader's docs say a shader must flip y on OpenGL ES, but
   Impeller hands a backdrop filter its texture the right way up there: on an Android 37 emulator
   (Flutter 3.47.8), flipped, the glass reads the wrong part of the screen (the tint row's orange
   discs vanish); unflipped, OpenGL ES draws the compare and droplet scenes as Vulkan does,
   within 2 levels, on screen and offscreen alike. `uFlipY` is gone from the shader and the
   uniform layout; macOS draws pixel for pixel as before. `tool/compare/android_screen.sh`
   repeats the check. (The compare scene is wider than a phone and overflows there: it is laid
   out to match the site's crop.)*

### Part B: components on the main shader, simplest first

8. ✅ **Badge** (`glass-badge.tsx`). A small glass pill with its text flowing through the lens.
   *Done: `GlassBadge`. What its glass bends is painted beneath it, kept to the pill (the glass
   samples inwards): what lies behind, softly blurred, the colour at `tint`, and the text running
   at `speed` copies a second, three and a half times as fast while the stack it sits in is
   hovered. Still and centred under reduced motion; a plain pill with the text masked at its ends
   where glass is not drawn. At `tint` 0.6 or less its rim mirrors the page. Checked against the
   site's Badge demo (reduced motion, 2× crops): the badge's box within half a pixel and its
   colours within 2 levels; running, the letters bend through the rim as the site's do. The site
   does not show the repo's tint demo yet; the example has it below the card.*
9. ✅ **Card** (`glass-card.tsx`). Frosted glass with a blur. This is where the blur moves to its own pass
   (a blur filter before the shader), because 32 × 4 reads per pixel is too slow on phones.
   *Done: `GlassCard`, the card's optics (`GlassCard.optics0`, yours merged over them with the new
   `GlassOptics.merge`), its dark glass, its two-layer CSS shadow painted only outside it, text and
   icons in the glass's tone, and its CSS look where glass is not drawn. A frost over the whole face
   (frostMix 1, frostEdge 1, no droplets) is now a clipped `BackdropFilter` blur beneath the glass,
   and the shader reads the blurred picture once a pixel; only in the rim band, where the bend moves
   what the frost reaches by half a pixel or more, does it smear the bent picture with 12 single
   reads (`uPreBlur`), as the original's frost of the bent picture does. Checked against the
   site's Card demo under reduced motion (2× crops of the stage): the frost within 2 levels (p95)
   in light and dark, the rims within 7–9 (the shader's frost: 5–6), the plain look within 2. The
   dark rims sit one device pixel lower than the site's: the site's stage lies at a fractional y.
   Cost on this Mac (Metal System Trace, 16 cards stacked over the stage) is within noise either
   way: its GPU is barely busy. The phone measurement is left for step 34
   (`GLASS_SHADER_FROST=true` switches back to the shader's frost). Surfaces with frostMix 0.89 or
   frostEdge 1.15 (popup, dialog, toast, accordion) still frost in the shader: step 34 too.*
10. ✅ **Tabs** (`glass-tabs.tsx`, `glass-lens.tsx`). A segmented control whose selection travels as a lens.
    The selected label rides on the lens (the original's front layer, as a widget over the glass).
    *Done: `GlassTabs` with `GlassTabOption`s (label, icon), three sizes and the custom demo's
    look (highlight and track colours and corners, label colours, option size). The lens is a
    `GlassCanvas` driven as glass-lens.tsx drives its own: it leaves the flat highlight, swells
    clear while it travels and frosts back into it, lit softly as it lands (the landing light is
    now `GlassFlash`, shared with GlassLayer). Held on the selected option it opens in place; held
    on another (100 ms) or dragged, glass grows out of the press while the highlight fades, and a
    press let go there chooses (80 ms grace). The labels under the lens are painted in the colour
    they take beneath it, cut to its shape, and the labels in the selected colour lie over it,
    fading as it clears. Arrow keys, Home and End choose (the lens is there at once); the focus
    ring shows only after a key, as `:focus-visible`. Compared with the site frame by frame: the
    site's animation frames are driven by hand (tabs.mjs `FRAMES`), the example's by a fixed step
    (`FRAMES`): at frames 4–24 of a travel the lens's place, swell, clearness and labels match;
    held, dragged and apart likewise, in light and dark, and the plain look. Labels lay out a few
    px wider than the site's even in Geist (the example bundles it), and the rim mirrors a little
    more strongly (step 34).*
11. ✅ **Button Group** (`glass-button-group.tsx`). Several buttons in one body of glass that swells as a whole.
    *Done: `GlassButtonGroup` (three sizes, horizontal or vertical, any material and colour) with
    `GlassButtonGroupItem`, `GlassButtonGroupSeparator` and `GlassButtonGroupText`. A group of
    groups lays them out 8 px apart, each its own glass. The body is one `GlassLayer` that swells
    and lights as a whole when an item is pressed (by pointer or key); a vertical group takes the
    stacked look's tighter shadow. An icon item can carry a word that comes in under the pointer
    or the focus (320 ms; held 1.2 s after a touch), or always. The outermost group is a toolbar:
    one tab stop that remembers the item focused last, arrows (right to left too), Home and End,
    round the ends; disabled items stay reachable and are faded. Compared with the site at rest,
    with Back's word in and with Archive pressed: they match, apart from the icons (Material in
    place of Hugeicons) and More's menu, which comes with step 20.*
12. ✅ **Action Button** (`glass-action-button.tsx`). An arrow that floats apart as a droplet and melts back
    when pressed; it stays pending while its async action runs.
    *Done: `GlassActionButton` (three sizes, any material) with pending, success and error
    labels, `resetAfter` and `resetKey`. The arrow is a `GlassDrop` that melts into the body on a
    press and stays merged while the action runs and after it succeeds; the spinner, check (drawn
    in) and arrow are painted as the original's strokes. A success pulses the glass, held until the
    label is in (`pulseHold`); labels change letter by letter (`GlassSwap` gained `turn`, to replay
    a label that keeps its words). While busy the glass takes no new hover or press but keeps the
    one it has and still nods and pulses (`GlassLayer.busy`, the original's `aria-disabled`):
    without it the merged body came out ~15 px narrower than the site's. A screen reader hears the
    idle label as the name and the state as a live region. Compared with the site (its sweep turned
    off, action.mjs) at rest, pending, success, after Start over and plain: they match, the body
    within the few px Geist lays out wider. The sweep (`sweep`) came with step 28.*
13. ✅ **Slide to Confirm** (`glass-slide-to-confirm.tsx`). A glass thumb dragged along a track; it springs back
    if let go early and runs the action at the end.
    *Done: `GlassSlideToConfirm` (four sizes; pending, success and error labels, threshold,
    resetAfter, hint, shimmer, icon, fill colours, bare track, mirror). The thumb is a
    `GlassCanvas` lens over the track, the label and the fill painted beneath it, so the shader
    bends what the original's DOM picture holds: frosted white at rest, clear while it moves,
    stretched by its speed and squashed against the start. The springs, the track's membrane, the
    fill's bridge, the flick, the draw-in to a ring with the status beside it, the dissolve into
    the fill's colour and the chevron bending into the check are ported line for line. Keys:
    arrows in tenths, Page Up/Down, Home, End, Space or Enter held glides it. A screen reader hears
    a slider with its percentage, and the state as it changes. Compared with the site's compact
    demo (slide.mjs) at rest, held mid-drag, let go early, pending, success and plain: they match;
    the let-go and success frames differ only by the two harnesses' timing.*

### Part C: the controls' own lens

14. ✅ **Port the controls' shader** (`controls/glass/runtime.ts`, `physics.ts`, `tokens.ts`). The slider,
    switch and checkbox use a second lens shader (from a hero slider, no longer on three.js), with
    its own physics for a lens that swells while held. It becomes `shaders/control_lens.frag`, run
    over the real backdrop like the main one.
    *Done: `shaders/control_lens.frag` is runtime.ts's FRAGMENT statement for statement (mip
    levels as boxes of taps, the edge one device px soft, as in the main shader), run as a
    backdrop filter by `ControlCanvas` (engine/control_lens.dart): it reads what lies behind the
    control's canvas, clamped to that canvas as the original's own picture is, and hands back the
    glass inside the lens and the backdrop under its shadow outside. Labels and icons are widgets
    over it, so there is no front layer. `ControlLens.pressed` is physics.ts `pressedLens`,
    `ControlOptics` its optics (with `scaled`), `ControlTokens` tokens.ts. On the site the
    controls' surface is the stage colour (`--glass-surface`), which is what the backdrop holds.
    Verified through the Slider (step 15).*
15. ✅ **Slider** (`RangeSlider.tsx`): a small pill at rest that opens into a wide lens while held.
    *Done: `GlassSlider` (Material has a `RangeSlider`): label and value above, start and end
    icons, four track sizes, rest frost, the optics and motion knobs. The pill opens into the
    lens on a press, leads the finger by 22 units, stretches with its speed; a press on the
    track jumps there; keys step it (Page Up/Down a tenth, Home, End); a screen reader hears a
    slider. Compared with the site's Brightness demo (slider.mjs) at rest, held and dragged: the
    lens within 5–8 levels (p95), the rest within 1.*
16. ✅ **Switch** (`Switch.tsx`): a knob that swells into a clear lens as it crosses the track.
    *Done: `GlassSwitch` (three sizes, label and description on either side, colour, lens scale,
    refraction, knob bounce). The white knob swells into the controls' lens while held or
    crossing, the track's colour fades in with it; a tap, a drag past half way or a flick
    toggles, as do the label, Space and Enter; a screen reader hears a toggle. Compared with the
    site's demo (switch.mjs) on, held and off: within 1 level (p95); only the label's text sits a
    pixel apart.*
17. ✅ **Checkbox** (`Checkbox.tsx`): the box and its mark always seen through a cap of glass.
    *Done: `GlassCheckbox` (rounded or circle, three sizes, colour, swell, label and
    description) over a shared `GlassCap`, which the radio group will reuse: a cap of clear glass
    over a recessed box whose fill and check draw in beneath it; it swells while pressed and the
    press lights it where it landed (Space/Enter at its centre). Space or a tap on the box or its
    label toggles; a screen reader hears a checkbox. Compared with the site's demo
    (checkbox.mjs) at rest, held and with the circle checked: within 1 level (p95).
    Along the way: every label in the kit had taken Material's `bodyMedium` letter spacing
    (0.25 px); each now sets CSS's `normal` (0), and the Action Button's label width matches the
    site exactly. Labels still sit 1–1.5 px lower than Chrome's: Chrome rounds the
    font's ascent and descent and Flutter does not.*

### Part D: surfaces that grow out of their button

18. ✅ **GlassPopup** (`glass-popup.tsx`). The shared building block: a surface swells out of its button as
    one body of glass, holds on by a neck that thins and snaps, and closes by the same motion backwards.
    It sits in Flutter's overlay, positioned by the anchor, and keeps both as one glass shape.
    *Done: `GlassPopup` with a `GlassPopupController`, its three openings (`stretch`, `morph`,
    `grow`) on the original's springs (GOOEY, MORPH, MENU, QUICK), `GlassPopupItem`,
    `GlassPopupSeparator` and `GlassPopupText`. As in the original, two canvases draw one shape:
    the control's under its label, kept to its box while the surface is out, and the surface's
    in an `OverlayPortal`, with a hole where the control is. The overlay follows the control
    through a `CompositedTransformFollower`, so it scrolls with it without being rebuilt. The
    stretch records its opening frame by frame and plays it backwards to close; the morph
    carries the list on the glass (zoomed, cut to it, out of a blur) and brings the label back
    letter by letter; the grow pours the control's outline towards the surface. The light of the
    press that opens it grows with the surface, a choice lights it around itself, and a press
    lights it where it lands. Shut, the control is a button (hover swell, press growth); the
    surface opens when the press is let go on it, and from the keyboard (Enter, Space, the
    arrows) it opens and shuts at once. The surface takes the focus; the arrows move it, and
    Escape, Tab and a press outside shut it. Placement is UI SDK's: side, align and offset,
    flipped when there is no room, kept 5 px inside the screen. Without Impeller it is a plain
    frosted panel. Not ported: the control's pull (drag) while shut, and the content's white
    bloom under a morph's light (it only brightens).
    Along the way: the rim's mirror read four taps a quarter box apart where the original reads
    a mip level of the whole box. Text near a rim (a select's label) showed in it as crisp
    copies, so each of its nine reads now takes its taps on its own turn of a spiral out to half
    the box. The example captures around the navigator, so what opens in the overlay is in the
    picture (`tool/compare/popup.mjs` drives the site's demos the same way: press, pick, frames).*
19. ✅ **Select** (`glass-select.tsx`).
    *Done: `GlassSelect` (options with disabled ones, value, placeholder, label above, width,
    tempo) on `GlassPopup`'s stretch: the list as wide as the button, 12 px below it, flipped
    above when there is no room; the options come in one after another, a chosen one is set in
    semibold, a disabled one stays at 40%. The focus opens on the chosen option (or the first);
    a screen reader hears a button that expands. Compared with the site's demo (`popup.mjs
    select`) at rest, opening (100, 250 and 500 ms) and open: within 1 level at rest and 4 open
    (p95); the motion keeps the original's shape frame by frame, a frame or two ahead of the
    site's, whose first frames also paint its picture of the page.*
20. ✅ **Dropdown Menu** (`glass-dropdown-menu.tsx`), opening from a button or a whole Button Group.
    *Done: `GlassDropdownMenu` (items with an icon, destructive in red, disabled, separators;
    label, icon and trailing icon on its own glass control, or `inGroup`: a 52 × 40 pill of a
    toolbar's white glass) on `GlassPopup`: stretched out 12 px below, or with `over` the
    control unfolds into the menu (morph, around it or from its edge). `GlassChevron` is the
    select's chevron, public. As a menu (Radix), a pointer opens it on the surface, and an item
    lights only once the pointer moves onto it (a list opening under a still pointer lights
    nothing; this also changed the select's items, which lit on enter); a key opens it on the
    first item. Compared with the site's three demos (`popup.mjs dropdown-menu`, 0, 1 and 5):
    within 2 levels (p95) at rest and open; at 250 ms the morph is a little behind the site's.
    Hugeicons are Material icons in the example.*
21. ✅ **Popover** (`glass-popover.tsx`). The button lets go of its label and unfolds into the surface.
    *Done: `GlassPopover` (label and icon on Button's glass; children in a 288 px surface,
    radius 26, 16 px in, 12 apart) on `GlassPopup`'s morph from below, around the button or
    from its edge; `GlassPopoverTitle`, `GlassPopoverDescription` (4 px under the title),
    `GlassPopoverClose` quiet or solid (a press lights the glass, scales to 0.97, shuts it).
    The label and its icon come back with the glass (`GlassPopupLabel`, any widget). A pointer
    opens it on the surface, a key on the first close; Tab moves among its controls
    (`GlassPopup.tabCloses: false`), Escape shuts it. Compared with the site (`popup.mjs
    popover`): within 2 levels (p95) at rest and after a pick, about 10 open (the icons);
    the unfolding keeps the site's shape, 15–25 ms behind it at 250 ms, where it grows fastest.*
22. ✅ **Menu** (`glass-menu.tsx`). Submenus, checkbox and radio items, groups and shortcuts; it pours
    towards the side the menu lies on.
    *Done: `GlassMenu` (label and icon, or a round icon button) on `GlassPopup`'s grow: the
    control's glass grows into the menu, 8 px off its side, lined up at its start. Entries:
    `GlassMenuItem` (with a `GlassMenuShortcut`), `GlassMenuCheckboxItem` (a check, stays open),
    `GlassMenuRadioGroup`/`GlassMenuRadioItem` (a dot), `GlassMenuGroup` under a
    `GlassMenuLabel` (not an item), `GlassMenuSeparator`, and `GlassMenuSub`: a card of the
    surface glass 14 px off its row, 6 px up, fading and growing from 97% in 150 ms; it opens
    when pointed at, pressed or on the arrow away, shuts on the arrow back or when another item
    is pointed at, and a choice in it shuts the whole menu. Items come in one after another
    through groups. Menu rows measure their label once (a Row with two flexible children counted
    it twice: the dropdown's too). Compared with the site (`popup.mjs menu`, 0 and 5, and the
    submenu open): within 1 level (p95) open, 3 for the options menu; the growth at 100–250 ms
    a little behind the site's, like the morph.*
23. ✅ **Dialog** (`glass-dialog.tsx`). A frosted pane that rises over a dimmed page and keeps the focus.
    *Done, to the live site (which has moved on from the repo's source): `showGlassDialog` pushes
    a route that dims the page to 30% black and raises a `GlassDialog` pane (448 wide, radius 38,
    the surface glass, a deeper shadow) from 92% on the original's `linear()` spring while it
    fades in; closing, it sinks to 97% and fades in 150 ms. The dim is painted after the pane,
    around it, so the glass bends the page undimmed (the site's backdrop is `data-glass-skip`).
    Parts: `GlassDialogTitle` (17/22 semibold), `GlassDialogDescription` (15/20 at 70%, 6 px
    under the title), `GlassDialogIcon`, `GlassDialogField` (a 48 px pill), `GlassDialogFooter`
    (buttons sharing the width, stacked where narrow), `GlassDialogClose` quiet, solid (blue
    #0088FF, as the site) or destructive, closing with its value. `alert`: no closing from
    outside. Focus goes to the first control and stays in the pane. Compared with the site's
    open pane: the same size, layout and tone. Added later: the inline variant (`useRootNavigator:
    false` opens it on a navigator around a frame; `dimListenable` lets the dim follow a slider),
    the alert demo's "Don't ask again" (and its "You can't undo this."), and `shadows`.*
24. ✅ **Search** (`glass-search.tsx`). Its layers bud off the empty field as droplets and melt back as you
    type; the field grows down into results (sync or async).
    *Done: `GlassSearch` (layers of items known up front or found later, `onAction` that may
    take a while) on `GlassLayer`'s droplet row: waited on empty for 2 s under the focus or the
    pointer, up to four layers bud off as droplets, their icons coming into focus as they land; a
    press on one looks in that layer alone (a chip in the field; Backspace lets it go). Typing
    melts them back in, ranks the results as the original does (label start, word start,
    anywhere, keyword), completes the text with the best match (Tab or →), and the field's
    height rides the original's springs down into the list, with the layers that answered as
    chips. Arrows move the highlight, Enter runs it, Escape empties the field. Open, the field is
    lifted into the overlay (the same glass, kept by its key) so it lies over what follows it.
    The capture harness can type (`TYPE`). Compared with the site (`search.mjs`): at rest, with
    the droplets out (settled: body end and droplet places within a pixel) and typed into (the
    same layout, completion and rows). Not ported: a placeholder too long for the field flowing
    as a marquee (it is cut short), `arrive`.*

### Part E: choreography

25. ✅ **Accordion** (`glass-accordion.tsx`). Pills that grow into cards while the others make room, with
    up and down buttons; also a block of tiles that part.
    *Done: `GlassAccordion` (a controller or `initialValue`/`onChanged`, `multiple`, `collapsible`,
    `bounce`, tempo, the surface glass) around a `GlassAccordionList` of `GlassAccordionItem`s, and
    `GlassAccordionPrevious`/`Next`/`Close`, 36 px glass discs placed where you like, shown only
    while a card is open. Pills: 56 px, 12 apart; one grows in width and height together into a
    card (at most 400 px, or the accordion less 80) on cubic-bezier(0.645, 0.045, 0.355, 1) over
    450 ms, turning back half way as a reversed CSS transition does, and is lit as it opens. Its
    label fades and shrinks to 90% in 150 ms and returns 200 ms into the close. The content is there
    at once, as on the live site (its `starting-style` arrival does not play there), and fades out
    in 150 ms. The focus goes into the card from its label and back to the pill on Escape or the
    close button; arrows walk the labels. Tiles: the open one stands 10 px off its neighbours with
    all corners 18 px, closed ones overlap by 1 px, and the height, the space and the corners ride
    a spring of 300/20 (it goes past its size and, closing, sinks under nothing), while the answer
    clears from a 2 px blur. `GlassButton` gained `height` and `GlassCard` `shadows`. The demos use
    Hindu philosophy (the five yamas; questions on the Gita and the Upanishads). Compared with the
    site (`accordion.mjs`): the pills at rest and open (the card's size, the buttons' places) and
    the tiles at rest, open and mid-spring line up; the text sits about 1 px lower. Not ported:
    find in page (`hiddenUntilFound`).*
26. ✅ **Page ripple** (`glass-gather.ts`). The page leans in towards a point, lets go, and a ripple runs out.
    A full-screen backdrop shader of its own.
    *Done: `GlassPageRipple` hosts the field over its child; `GlassPageRipple.gather(context, point)`
    leans the page in for 360 ms (ease(p) × p), lets go as (1 − t / 220)² and runs one crest out over
    1100 ms, and `leanOf` is the lean alone, told how far in it is and where the crest is (for
    Sweep). `shaders/gather.frag` is the original's FRAGMENT with its numbers (`GlassGather`): the
    gather, the ring of blur, the crest and trough, the colour split, and a box left as it is
    (`keep`). Unlike the original it needs no picture of the page: a backdrop filter reads the live
    page under the field, so nothing goes stale, and what is painted over the host (a toast) is not
    moved. It is drawn only as far from the point as it shows (`shownWithin`), runs one at a
    time (a second takes over where the first had the page), stops when the host changes size,
    and does nothing under reduced motion. glimm's credit joins THIRD_PARTY_NOTICES.md. Checked
    on macOS: the lean, the crest with its colour edges, and the fade at the field's end; compared
    with the site with the toast that brings it (step 27). Not ported: `warmLean` (nothing to warm:
    no picture is taken).*
27. ✅ **Toast** (`glass-toast.tsx`). It arrives out of that ripple; toasts stack, open into a list under
    glass buttons, and are swiped away.
    *Done: `GlassToasts` is the queue (newest first; `show`, `success`/`info`/`warning`/`error`/
    `loading`, `promise`, `update`, `dismiss`, and why each went), `GlassToaster` hosts it over the
    page. Each toast is a 360-wide glass card (radius 22) 16 px in from its corner; three show, the
    rest wait. In a pile each one behind sits 10 px further and 5% smaller; a press opens a list
    10 apart under a 44 px header (the title, Show less, Clear, which shows its word on hover). The
    newest arrives out of the page ripple: the page leans in where it will stand, 48 ms after it is
    sent, and it springs up from 0.8 (k 256, c 19.2) as the lean lets go. It leaves in 150 ms,
    blurring and growing to 1.03, or slides off the way it was swiped (40 px, or a 0.3 px/ms flick;
    up for the top, and towards its own side). Five seconds each (loading: until it changes),
    paused under the pointer, focus, a swipe, or a hidden app; a promise turns into its answer in
    place and starts its time again. The corner close shows on hover or focus, and always on a phone
    with no mouse. Under reduced motion toasts are simply there and simply gone. Compared on macOS
    with the site, which has the UI SDK's numbers: one toast's size and place, the arrival at 250,
    400 and 1500 ms after the press (the ripple with it), the pile and the open list, all within
    1 px.*
28. ✅ **Sweep** (`glass-sweep.ts`, `glass-wave-model.ts`, `glass-wave-renderer.ts`). A wave of colour crosses
    the screen, bending and blurring the page, and the next page is behind it. It becomes a page
    transition (`GlassSweepRoute` and a `sweepTo()` call). The wave is Jakub Antalik's Distortion Waves (MIT):
    its notice joins THIRD_PARTY_NOTICES.md.
    *Done: `GlassSweep` goes over what turns (the app's navigator, through `MaterialApp.builder`).
    `GlassSweep.turn(context, change:, work:, control:, from:, colors:)` leans the page in
    (`GlassPageRipple.leanOf`) towards where the wave comes from, to 1.35 over the 1.5 s the work is
    given at least, strikes it to 1.8 in what is left of 700 ms, and turns it: a picture of the old
    page is held over the live page while `change` runs (200 ms at most, else the wave runs over the
    next page alone), the next page's picture is taken under it, and the wave leaves at once while
    the lean lets go over 240 ms. `glass_wave.dart` is his timeline line for line (the front, the
    particles, the lumps on the edges) and `shaders/wave.frag` his renderer's main pass (the lens
    with its colour split, the progressive blur from a near and a far blurred copy of each picture,
    the colour on the front and the edges); the old page is cut along the front, a little behind
    it, as the kit cuts its view transition. From the top or the right it is his wave in a mirror.
    A ring (`center`) comes out from under the control, which stays live and clear of it (with its
    glass's overflow) until the old page has gone. `sweepTo(context, route)` pushes a route
    (`GlassSweepRoute`: no transition of its own) behind it, or pushes it as it is where nothing can
    play (reduced motion, no shaders); `GlassActionButton.sweep` turns the page on a success, which
    lands inside the turn. Demos (`SCENE=sweep`): an offering of daana (a green ring from the
    button), the options (where from, six colour sets) turning one line of the Brihadaranyaka
    Upanishad into the next, and the verses as routes. Compared on macOS with the site's Pay now
    (sweep.mjs, shots at the same ms): the lean, the ring opening green and blurred from under the
    button, the colour left on the edges and gone by 3.6 s; ours turns ~0.4 s sooner, the time the
    browser takes for its view transition and its pictures. Not ported: the band (the kit's fallback
    without WebGL2, which Flutter does not need), `pullPage` (a slide's pull leaning the page in
    before its sweep), `sink`, `warmSweep`, and the lean cut to the old page (it bends the next page
    too as it lets go, for its 240 ms). Fixed on the way: a droplet measured mid-frame after its
    element had gone asserted (GlassLayer).*

### Part F: extras

29. ✅ **`GlassTheme`** (a `ThemeExtension`) and presets: clear, frosted, tinted, iOS-like. It also sets the
    page colour, so a `GlassScope` is only needed where a panel differs.
    *Done: `GlassTheme(surface, optics, blur, reduceTransparency, haptics)` in `ThemeData.extensions`,
    read with `GlassTheme.of`. Every glass draws through GlassLayer, which merges the theme's optics
    under its own (the glass's values win) and frosts clear glass at least the theme's blur; the
    sliders' and switches' lens keeps its own look. `GlassScope.surfaceOf`/`plainOf`, and a scope
    with no surface of its own, fall back to the theme's surface and plain mode before the
    scaffold's colour and high contrast. Presets: `clear`, `frosted` (8 px, richer colour),
    `tinted(color, darkColor:)`, `ios` (the bezel bend, split colours, a lit rim, the middle 1.04×).
    `lerp` runs the colour and the blur, the rest changes half-way (MaterialApp animates a theme
    change over 200 ms). The gallery's bar picks the look (LOOK= for captures); checked on macOS in
    all four. No counterpart on the site (it themes with CSS variables).*
30. ✅ **Haptics** on snaps, toggles, a confirmed slide and a press, off with one switch in the theme.
    *Done: `GlassHaptic` (press, toggle, snap, confirm) with `.play(context)`, which does nothing
    where `GlassTheme.haptics` is off. A press (a light tap) on a button, an item of a button group
    and an action button; a toggle (a light tap) on a switch and a checkbox; a snap (the selection
    click) on a tab and a slider's step: each step where there are 24 or fewer, else only at the
    ends; a confirmed slide (a medium tap) when the thumb reaches the end. Disabled parts and
    keyboard changes are not felt. The gallery's look menu turns them off. The site has none to
    compare with (the web cannot reach a phone's haptics but on Android Chrome's vibrate).*
31. ✅ **`GlassNavigationBar` and `GlassTabBar`**, built from Tabs and Button Group, for the bottom of an app.
    *Done: both float in a capsule of clear glass (tint 0.6, a 4 px frost so their labels read over
    a page), their options on `GlassTabs`, which gained `expand` (the options share the width) and
    `stacked` (the icon over the label). `GlassNavigationBar` has `NavigationBar`'s index and
    callback, `GlassNavigationDestination`s (a selected icon too), labels or icons only (54 or
    44 px), and `actions` beside it in a clear `GlassButtonGroup` (a search); it keeps clear of the
    system's bottom inset, for `Scaffold(extendBody: true)`. `GlassTabBar` is `TabBar`'s
    counterpart, driven by a `TabController` (its own or the default one) both ways, a
    `PreferredSizeWidget` for an `AppBar`'s bottom or the foot of an app. Inside, a `GlassScope`
    gives the glass's colour as the surface the lens sits on. Demo: `SCENE=bars`, the shelves of
    the Vedas, Upanishads and Gita under a tab bar and the places of the app in a navigation bar,
    checked on macOS light and dark. No counterpart on the site (its dock demo is a plain nav).*
32. ✅ **Glass across routes.** A glass shape that morphs from one screen into the next, Hero-style, using
    the popup's morph.
    *Done: `GlassHero(tag, borderRadius, material, tint, blur, color, optics)` is a `Hero` whose
    rect runs on the popup's morph springs (`GlassMorphTween`): the axis that changes most leads
    (Morph.openSpeed, steady), the other follows (crossSpeed, damping 0.58: it swings past and
    back), the corners come round on the calm spring. The springs are sampled over the route's
    own time and brought home by its end, and the flight's curve is linear (the springs are the
    easing; Hero's default fastOutSlowIn would rush them). In flight one glass, the new end's,
    carries both contents at their own sizes, stretched at most 6% off even (the popup's cap):
    the old blurs out early (5.5 px, Morph.contentBlur), the new sharpens in as the glass nears its
    shape. Popping flies it back the same way. `GlassHeroRoute` fades the next page in over
    `GlassHero.duration` (520 ms, time for the follow to swing and settle). Large glass is shaded
    as a card (its own shadow reached far below a tall panel, cut off in a band). Reduced motion:
    a straight line and a cross-fade. Demo: `SCENE=hero`, Upanishad tiles opening into a panel of
    the verse (HERO_OPEN, HERO_AT and HERO_SLOW for captures), checked frame by frame on macOS
    in slow motion. No counterpart on the site (it has no routes between screens).*
33. ✅ **Tuner screen** in the example (after the site's `glass-tuner.tsx`): sliders for every look value,
    live, with the settings to copy out.
    *Done: `SCENE=tuner` (Scenes: Tuner), the site's three views under one panel. Lens: Glisse's
    "As a lens", a round glass (tint 0.03, bezel bend) to drag over the site's picture of sky, sun,
    clouds, hills, fine lines and type, kept inside it, lifted while held (6% larger, zoom +0.16,
    rim shine 1, Glisse's 0.18 a frame), with its six sliders. Card: two stages over the Card demo's
    sliding rows (its row and card faces now shared with the Card scene), today's card above and
    the tuning below. Dialog: the real GlassDialog open in a frame over the site's article, with a
    tuning of its own (the pane's glass) and its dim, closed with its buttons and opened again.
    The site's sections, 23 sliders, ranges and steps, bend mode, cursor light, colours per theme
    (a colour picker in a glass dialog, and alpha), border width, rim shine, presets (the card's
    four, the dialog's three), each slider with a way back to its default, reset all, light and
    dark. Copy values puts the view's settings on the clipboard as Dart (a GlassCard, a
    GlassDialog with its dim, a GlassLayer lens); the Code fold shows it. The tuning is kept across
    launches (L8 below). Along the way: a button's label wider
    than the button is cut short and a checkbox's long label wraps, instead of overflowing.*

### Left over from earlier steps
Found going back over parts D to F against the original; each done as a step of its own.

- L1. ✅ **Search arrives** (`glass-search.tsx` `arrive`): the field comes in out of a blur, a little large,
  over 149 ms.
  *Done: `GlassSearch(arrive: true)` plays it once as the field is built: opacity 0 → 1, scale
  1.1 → 1 and a 4 px blur → none, all on the site's `cubic-bezier(.2,.9,.3,1.12)` (so it dips a
  touch under its size and settles); under reduced motion only a 150 ms fade. The blur takes the
  glass with it, as CSS `filter` does, and the glass still bends the page under it (checked frozen
  at 15% and 40%). Gallery: "Summon the search" builds the field anew; ARRIVE for captures.*
- L2. ✅ **Search's long placeholder** scrolls across as a marquee when it is wider than the field.
  *Done: the placeholder is measured against the room the text has (narrower with the droplets
  out); while it does not fit, two copies 40 px apart slide by one at 44 px a second without end,
  faded out over 14 px at both ends (the site's FLOW_MASK); under reduced motion it stays still,
  still faded. Its clock runs only while it flows. LONG in the search scene for captures (light and
  dark checked).*
- L3. ✅ **Popup pull while shut** (`glass-popup.tsx`): dragging on the control leans it towards the finger
  before it opens.
  *Done: the pull (PULL) is now its own engine piece, `GlassPull` (engine/pull.dart), shared by
  GlassLayer (unchanged: its pull tests pass as before) and the popup. Shut, a held press pulls
  the control: its glass moves and stretches along the pull, thinning across, its label with it,
  and its canvas leaves room for the longer side; it stays pressed outside it while held. It opens
  when let go on it, wherever the pull has it; let go away, nothing opens and it swings back like
  gel. Open, the pull lets go (`triggerView.pull = shut`); none under reduced motion. Select,
  Dropdown Menu, Popover and Menu all get it.*
- L4. ✅ **Popup morph bloom**: the content takes a white bloom under the morph's light, not only a brightening.
  *Done: the site's CONTENT_GLOW in full: under light `a` the content is brightened by `a × 0.55`
  and takes a white `drop-shadow` of `7 × min(a, 1)` px at `0.65 × min(a / 2, 1)`. Flutter has no
  drop-shadow filter for a widget, so `_Bloom` paints the content once off screen (as
  SnapshotWidget does) and draws that picture twice, blurred white under it and as it is; only
  while lit. The light now comes first, as CSS orders it: the label's then blurs and fades, the
  list's is softened and cut to the glass, bloom and all.*
- L5. ✅ **Sweep `pullPage`**: a slide's pull leans the page in before its sweep.
  *Done: `GlassSweepPull` around a `GlassSlideToConfirm` (the site's `data-sweep-keep` box: the
  page leans in around it). The slide tells the tree where its thumb is and whether it is held
  (`GlassSlideNotification`); from the thumb's first move after a press the page leans
  `drag × along^dragCurve` in, its ring `dragHaze × along^dragCurve` soft (0.2, 3 and 1 on
  `GlassSweepTune`, the site's), and back with the thumb when let go early. The `GlassSweep.turn`
  of the slide's `onConfirm` takes that lean and goes on from it (`leanFrom`, `hazeFrom`); a turn
  that cannot play lets it go. A new lean needs a new press, as the site's watch does. Example:
  SWEEP=slide (Scenes: Sweep, a slide), the landing page's turn (a ring from the slide, the kit's
  palette, a 380 ms beat). Not ported: the landing's `sink` (the slide going in with the page).*
- L6. ✅ **Sweep's lean cut**: the lean is cut to the old page as the sweep crosses it.
  *Done: `GlassPageLean.cut(path)` keeps the lean's field to a path; while the wave crosses, the
  sweep cuts it every frame to what is ahead of the front (the old page's own cut), so the next
  page behind the front is not bent by it. (One commit with L5: both are in the sweep's turn.)*
- L7. ✅ **Rim reflection of later glass**: a rim also mirrors glass painted after it.
  *Already in: step 2 (fb85bcd) hands glass painted after a rim to its shader as its body and
  colour (`GlassNeighbours.of(...).late`, up to four, nearest first), checked against the site
  then (the Clear/Save difference). The "not yet" in phase 0 above was out of date and is
  corrected; no code changed. (It is drawn only where shaders run, so it is checked by capture,
  not by a widget test.)*
- L8. ✅ **Tuner keeps its tuning** across launches (the site's localStorage).
  *Done: the card's tuning, the dialog's with its dim, the lens's and the view are kept under the
  site's keys (`shared_preferences`, in the example only), written 300 ms after the last change and
  read as the tuner opens, laid over the defaults as the site's `merged` does (unknown or broken
  values are left at the default; the lens's are kept in range). A capture that sets TUNE_* reads
  and writes nothing, so captures stay the same.*
- L9. ✅ **Dialog `initialFocus="none"`** for the tuner's inline dialog.
  *Done: `showGlassDialog(focusFirst: false)` leaves the focus where it was (the default still puts
  it on the pane's first control); the tuner's dialog uses it, as the site's does.*

### Part G: performance, then release

34. **Performance pass.** Fewer backdrop reads in the rim reflection (72 per rim pixel today),
    read from one small blurred picture as the original does (its picture is half resolution
    and read from mip levels): that also fixes the rim mirroring a neighbour about 1.4× as
    strongly as the site (Clear next to Save, measured in step 2),
    `BackdropGroup` sharing, a lower-quality mode for slow devices and low-power mode. Profile on a
    mid-range Android phone and an older iPhone.
    ✅ *Done: `GlassBackdropGroup`, the glass under it sharing one picture of the page
    (Impeller's backdrop id; Flutter's own `BackdropKey` keeps its id private, so the kit gives out
    its own). Opt-in only: each glass sees the page as it was at the first, so it is for glass that
    lies over neither glass nor what is painted after the first (a list over one page, not rows
    that paint their own backgrounds; SCENE=scroll FIXED=true [SHARED=true] shows both). Captures
    shared and not are the same to 4 levels in 255.
    The rim's mirror reads half as much: 2 taps a read on the spiral instead of 4 (36 per rim pixel,
    from 72), the compare capture within 0.03 levels on average of before. A small blurred picture
    as the original's cannot be had (a backdrop shader filter gets one texture, no mips), and a
    wider gaussian gather in its place (σ half a box, as a mip read) spread the colour inwards
    and lost the thin bright line, so the three reads across stay. The 1.3× stronger mirror is not
    the blur: Clear and Back mirror Save and Next, which are painted after them and come in as
    solid shapes (`uLate`); their softness moves it slowly (0.6× as soft: 16.4 → 14.2, the site
    11.8), so it is left as the original's model gives it and noted here as unexplained.
    `GlassTheme(quality: GlassQuality.low)`: every blurred read of the backdrop one read, the
    mirror one tap a read, a shader frost 12 taps (`uQuality`); the bend's softening at the rim
    is grainier, the rest the same. The kit cannot see the system's power saving (Flutter does
    not say), so the app sets it, e.g. from a battery plugin.
    Profiled on a Motorola Signature (Android 17, 120 Hz) in a profile build, the gallery
    scrolling for 3 s (SCROLL=anim:5000 SCROLL_MS=3000 GLASS_STATS=true; the stats
    line now gives the frame's whole span and the share over budget, printed to logcat on
    Android). Interleaved runs, old shader / new / low: raster 9.8–10.6 ms each, 33–48 % of
    frames over 8.3 ms, all within noise. With no glass shader at all the gallery still has 23 %
    over (raster 5.2 ms): what holds this phone back is the page and the number of backdrop
    passes, not the reads in the shader; the scroll scene (cards over one page) has 4–6 % over,
    shared or not. A phone that warms up moves the numbers more than any of this (raster
    6.4 → 10 ms over a dozen runs). Left to the user: an older iPhone (none attached).*
35. **The example app.** One screen per component that rebuilds its docs demo, plus a full screen built
    from them (after the site's "Building a screen"). This is the app you test.
    ✅ *Done: three tabs. Components, the gallery; Demos, each component's docs demo on a screen of
    its own (the capture scenes, as before); Screen, a video editor after "Building a screen"
    (`screen.dart`, SCENE=screen, SCREEN_W=px to capture it wider): the bar with the name, a
    transport group, an edit group (undo, redo disabled, a separator, split) and one tinted Export;
    under it media (a search and the clips), the preview (colour, a sun and the verse, a badge and
    a card of glass over them) over the timeline (clips, the narration, the verse captions, the
    playhead and a zoom slider) and an inspector (a menu, tabs, a select, sliders, a switch, a
    checkbox). Wide, three columns; under 1000 px, the preview and the panels behind tabs. Export
    asks in a dialog, then a toast runs while it renders. The clips are of the Gita.
    Light and dark: the mode is the app's (`MaterialApp` theme and darkTheme), the system's until
    the gallery's switch picks one, so every demo and the screen follow it (before, only the
    gallery did: what it pushed was always light). Captures stay light unless DARK=true and are
    the same to the pixel as before. Found on the way: a switch's label did not wrap in a narrow
    row (it overflowed); it does now, as the checkbox's did.*
36. **Release.** Golden tests from the compare scenes, API docs, README, CHANGELOG, then pub.dev
    (the name `liquid_glass_ui` to be checked).

### Part H: what Flutter can add (not in the original) ✅ *(all done; 210 package tests, 10 example tests)*
Each step: a widget or option the React kit has no counterpart for, in the kit's own look and
motion; tests; a gallery entry and a demo screen; one commit.

37. **`GlassShape`, glass of any body and blob.** A plain widget that draws one lens over its own box
    (a rounded body, and a second body melted into it by a neck), the clear glass's look from the
    theme: the base for glass that is neither a button nor a card (the refresh drop).
    ✅ *Done: `GlassShape(body:, radius:, blob: GlassShapeBlob(rect:, softness:, neck:), tint:,
    optics:, child:)`, the lens of a resting clear glass over the widget's whole box (the theme's
    optics under its own, the scope's page), the plain look where it cannot be drawn. Checked
    through the refresh drop's captures; tests of the plain look.*
38. **Pull to refresh as a drop of glass (`GlassRefreshIndicator`).** Pulled down, a drop of glass
    hangs from the top on a neck that thins as it stretches; past the line it lets go, rounds and
    spins while the work runs, then rises back and melts away. Bouncing and clamping lists alike.
    ✅ *Done: `GlassRefreshIndicator(onRefresh:, triggerDistance: 88, edgeOffset:)`, and `show()` on
    its state. A drop on a neck (the shader's blob melt only bridges a gap more than twice as soft
    as it is wide, so the softness starts at 90 px and the neck keeps it narrow), a snap haptic as
    it lets go at the line, a ring that turns while the work runs (still under reduced motion),
    the drop rising back into the edge after. The list's own motion after the finger lifts (a
    bounce back, a fling) ends the pull: taken as the pull it let a long pull fall short.
    Demos: "Pull to refresh" (SCENE=refresh, CLAMP=true for a clamping list).*
39. **A sheet of glass (`showGlassSheet`).** From the bottom, at detents (half, full, your own);
    dragged between them by its grabber or its content's scroll, flung down to close; floating
    clear of the edges below the top detent, flush at it (iOS 26). Given the control it opens
    from, it morphs out of it (the popup's morph) and back into it.
    ✅ *Done: `showGlassSheet(context:, builder: (context, scroll) => …, detents: [0.5, 1],
    initialDetent:, from:, dim: 0.2, showGrabber:)`, on Flutter's `DraggableScrollableSheet` (its
    snap and its hand-over between the sheet and the content's scroll), in the dialog pane's glass.
    The grabber's strip drags it too (to the nearest detent, or the next for a fling; closed below
    the smallest). Below the top detent it floats 8 px clear (the bottom inset at least the safe
    area), rounded 38 all round; towards the top one it meets the edges. From a control, the
    glass flies on `GlassMorphTween` and the content, clipped to the flying glass, comes in over
    its second half; with nothing to grow from it rises from the bottom; under reduced motion it
    fades. Demos: "Sheet" (SCENE=sheet).*
40. **A tab bar that shrinks on scroll.** `GlassNavigationBar(minimized:)`, and
    `GlassScrollMinimize` that says when: scrolling on folds the bar into the chosen item's pill,
    scrolling back (or a tap on it) opens it again.
    ✅ *Done: `minimized` (null: as a `GlassScrollMinimize` above says) and `onExpand`. Folding
    (420 ms, easeOutCubic; instant under reduced motion) narrows the capsule to a round pill
    (height + 8 across) at its start; the tabs, kept at their full width and clipped, fade out
    over the first 45%, the shown place's selected icon fades in over 45–90%; the actions stay.
    The pill is a button named for the place, with a hint to show the bar. `GlassScrollMinimize`
    listens to any vertical list below it (a pager's pages too): 24 px one way folds, 24 px back
    or the top 24 px opens. The example app's own bar (Components / Demos / Screen) was Material's
    `NavigationBar`; it is now a `GlassNavigationBar` over the page (`extendBody`), folding as the
    gallery scrolls; the bars demo folds too.*
41. **A context menu (`GlassContextMenu`).** Long-pressed (or right-clicked), the widget lifts, the
    page dims and blurs behind it, and a glass menu opens beside it; the menu's items as
    `GlassMenu`'s.
    ✅ *Done: `GlassContextMenu(child, items, minWidth 220, lift 1.04, dim 0.18, blur 8)` and
    `GlassContextMenu.open(context)`. A long press (with the press haptic) or a right click
    pushes a popup route on the root navigator: the page behind blurs (sigma 8) and dims (black
    18%, twice on a dark page); the child is built again over it where it was and grows 4% on a
    spring that runs a touch past; the menu, the submenu's glass card (the surface glass), grows
    from 55% out of its corner nearest the child, its items coming in one after another as in
    `GlassMenu`. Below the child where there is room, else above, else the child is drawn up the
    screen to make room; lined up with its leading edge, kept 12 px inside the safe area. A
    choice, a tap off it or Escape closes it (260 ms); the child in the page is hidden until the
    copy has settled back. Demo: "Context menu" (SCENE=context, OPEN=n to open the nth card's).*
42. **Corners as Apple draws them.** `GlassOptics(cornerSmoothing:)`: a squircle in place of the
    round corner, in the shader's shape and in the plain look and its clips (`ClipRSuperellipse`).
    ✅ *Done: `GlassOptics.cornerSmoothing` (0–1; merged, compared, through the theme) reaches the
    shader as `uSmooth`. There `roundRect` draws a superellipse corner: at s the curve starts
    r × (1 + 0.53 s) from the corner, exponent 2 + 1.26 s (at 1, the continuous corner the wave
    shader already draws for iOS's screen; at 0, exactly the circle's arc). The smoothing gives
    way where the sides have no room for it, so capsules stay capsules, as Apple's do. The frost
    pre-blur's clip, the plain looks of `GlassLayer`, `GlassCard` and `GlassShape` clip with
    `ClipRSuperellipse` and fill with `RoundedSuperellipseBorder` when it is set (Flutter's
    superellipse is Apple's at full smoothing, whatever the amount). `GlassTheme.ios` turns it on.
    Glass this one melts into shares its smoothing. Captures: SMOOTH=0..1.*
43. **Text that reads on any backdrop (`GlassVibrantText`).** Its ink chosen per pixel from what
    lies behind it, dark over light and light over dark, as Apple's labels on glass.
    ✅ *Done: `GlassVibrantText(text, style, textAlign, maxLines, light, dark, vibrancy 0.6,
    threshold 0.55)`, a leaf render object that lays out as `Text` does. Its glyphs are drawn once
    into a mask image (again when the text, style, size or pixel ratio change); a backdrop filter
    over its box (shaders/vibrant.frag, placed each frame as the glass is, through its pass
    corner) passes the backdrop through outside the glyphs and inks them from the backdrop
    around each pixel (five reads 6 px apart): near-black over light, white over dark, the change
    soft over ±0.1 of luminance, each taking some of the backdrop's hue. The experiment the plan
    asked for (a blend mode inside a saveLayer) was not needed: a second sampler on the backdrop
    shader works. Without the shader (tests, the web) the text is plain, inked for the page.
    Demo: "Vibrant text" (SCENE=vibrant), beside plain text on the same band.*
44. **Adaptive quality.** `GlassQuality.adaptive`: full until frames run late while glass is
    drawn, low until they have kept time a while.
    ✅ *Done: `GlassQuality.adaptive`, ruled by `GlassAdaptiveQuality` (one for the app; it
    watches frame timings only while adaptive glass is in the scene). A frame is late when its
    build or raster runs past the display's frame (its refresh rate, plus a tenth). Five late of
    the last 30 drop all adaptive glass to low; back to full after 4 s with no late frame, the
    wait doubling (to 32 s at most) each time it drops again within 10 s of coming back, so it
    does not flicker. `GlassAdaptiveQuality.low` can be listened to. The example app runs
    adaptive (captures stay at full unless QUALITY= says). On the test phone the gallery was not
    GPU-bound (step 34), so it will mostly stay at full there; it is for phones where it is.*
45. **A truer look without the shader.** Where glass cannot be drawn (the web, Skia): a blurred,
    tinted body with a lit rim and a sheen, nearer the glass than the plain fill.
    ✅ *Done: `PlainGlass` (internal), used where the shader cannot draw by clear and tinted
    `GlassLayer`s, `GlassCard` and `GlassShape`: the page blurred (sigma 12; the card's own blur)
    and 1.5 × as vivid, the tint over it (white 50% on a light page, 14% on a dark one; tinted
    glass its colour), a sheen of white falling over its top 45% (32%, or 10% when dark), and a
    rim stroke lit at the top left and in shade at the bottom right, in the glass's outline
    (squircle too). Glass drawn plainly by choice (reduced transparency, high contrast) keeps
    the flat fills. Captures: GLASS_NO_SHADER=true draws every glass this way.*
46. **A glass app bar.** `GlassSliverAppBar`: a large title over the page that folds into a small
    one as it scrolls; round glass buttons for back and actions; the bar's glass comes in as the
    content passes under it.
    ✅ *Done: `GlassSliverAppBar(title, leading, automaticallyImplyLeading, actions, largeTitle,
    toolbarHeight 52, titleStyle, largeTitleStyle)`, a pinned sliver. The large title (34,
    bold) sits in a 52 px row under the bar and scrolls up under it, fading over the second half;
    the small one (17, semibold, centred) fades in over the last quarter (only one is read out
    at a time). With nothing under the bar it has no fill; once the page passes under it (or the
    large title has folded) the scroll edge fades in over 220 ms: the page blurred (sigma 10) and
    veiled in its colour at 72%, the veil fading out 24 px below. A page that can go back gets a
    round glass back button; actions are round `GlassButton`s. Done as iOS 26 draws it, with no
    glass slab across the top: the plan's "bar's glass" is that scroll edge. Demo: "App bar"
    (SCENE=appbar, SCROLL=px).*
47. **A glass text field (`GlassTextField`).** A field of glass, one line or many, with label, hint,
    prefix and suffix, focused as the search field is.
    ✅ *Done: `GlassTextField` (controller, focusNode, label, hint, prefix, suffix, errorText,
    minLines, maxLines, keyboard and input action, capitalisation, obscureText, maxLength,
    inputFormatters, the callbacks, tint, blur, optics, style). One line: a capsule 48 px high in
    clear glass, as the search field's; more lines: a rounded box (20) that grows with them. The
    label over it (13, semibold, muted) names it for a screen reader; the hint shows while empty;
    a press anywhere on the glass focuses the text. Focused, a 1.5 px ring of the ink at 45% runs
    round the edge (160 ms), red with an error, whose text is read out under it; drawn over the
    glass, so the plain looks have it too. Disabled: at half opacity. In the gallery ("Text
    field") and SCENE=field.*
48. **Testing helpers.** `package:liquid_glass_ui/testing.dart`: set up widget tests with glass
    (moving as if drawn), and wait for its motion to settle.
    ✅ *Done: `setUpGlassTests()` (glass moves as if drawn, the adaptive quality starts afresh,
    for every test of the file), `pumpGlass(tester, [duration])` (time in 16 ms frames, as the
    glass's clock takes at most 1/30 s a frame), `settleGlass(tester, {timeout})` (frames until
    nothing is scheduled; a `FlutterError` if it never rests) and `glassTestApp(child,
    {brightness, surface, theme})`. `flutter_test` moves to the package's dependencies for it
    (imported by tests only, so nothing of it reaches an app).*

### Part I: in a real app, then fast enough for a 120 Hz phone *(231 package tests, 10 example tests)*
The kit's first app (a page of cards, fields and charts under a top bar and a
rail) ran at about 20 fps on the test phone. Its needs, then the work on the frame time. The aim is
120 Hz: a frame in 8.3 ms.

49. **A dock (`GlassDock`), and tabs one under another.** Navigation in a capsule of glass at an
    edge of the window, as the app's rail.
    ✅ *Done: `GlassDock` (`GlassDockItem`s, `GlassDockAction`s past a rule, a `GlassDockController`):
    a column at the side of a wide window, a row at the foot of a narrow one; its handle drags it
    along its edge or across to the other and tucks it into a tab at the edge, which brings it
    back. A `prominent` place sits on a disc of `prominentColor`. Its places are `GlassTabs` with
    `direction: Axis.vertical` (new): the options one under another, sharing the widest width, the
    lens travelling and dragged down the column, arrows choosing. The current place tapped again
    is told apart from a new one. 6 tests (`dock_test.dart`).*
50. **Fixes the app found.**
    ✅ *Done:
    - A menu shutting with its submenu open takes the submenu with it, cleanly.
    - A toast sent before the `GlassToaster` is built shows once it is.
    - A `GlassBadge` at speed 0 holds its text still and asks for no frames.
    - The cursor light's angle is worked out in one place (`glassLightAim`, half-degree steps)
      for the layer, cap, switch and slider; a pointer moving over the page redraws a glass only
      if its light turned.
    - What sits on a `GlassLayer` is a `GlassBackdropGroup` of its own: it lies over that glass and
      must see it, so it cannot share the page's picture. A card's buttons and fields share one
      read between them.
    - A box moved under a parent not yet laid out has no place on screen until it is
      (`on_screen_test.dart`).*
51. **Tools to see where a frame goes.**
    ✅ *Done:
    - `GlassStats.drawGlass` / `drawShadows`: leave the glass or its shadows undrawn, to see what
      of a frame they are. Changing one repaints what is on screen, behind a repaint boundary too.
    - `GlassStats.backdropsUnder(layer, screen:)`: the backdrop passes in a layer tree by kind
      (`glass`, `control`, `vibrant`, `ripple`, `blur` for a plain `BackdropFilter`), the painted
      glass (`painted`), how many glass are on screen and how much of the screen their canvases
      cover. `GlassStats.bakes` counts painted glass drawn into an image (step 54).
    - `example/lib/bench.dart`: an animated background under glass laid out case by case (1, 4
      and 12 cards; a tenth of the area; no mirror, no frost…), each case held `BENCH_SECONDS`
      and its frame times printed (`BENCH_ONLY=1,3` for some). Run as a profile build.
    - GPU time per frame on macOS: Instruments' Metal System Trace (`xctrace`), 30 s at most and
      its scratch files on a disk with room: a longer trace filled 40 GB.*
52. **Measure first.** Where the time goes, on a MacBook (M4, 2560 × 1664) and the phone (Motorola
    Signature, Vulkan, 120 Hz).
    ✅ *Measured:
    - macOS, GPU per frame (bench): 1 card 12 ms, 4 cards 19, 12 cards 32. Each backdrop pass costs
      about 0.8 ms for its own sake (the render pass ends, the backdrop is copied, the filter
      runs, the pass resumes); the rim's mirror about 1.6 ms a card.
    - The phone, the app's busiest page (26 passes, glass over about 130% of the screen), raster
      per frame: as it is 47–55 ms; no mirror 22–27; no corner smoothing 43–49; neither about 25;
      plain blurred glass in place of the shader about 17; no glass 2–9.
      `GlassQuality.low` (fewer reads) gained nothing: on the phone the shader is limited by its
      arithmetic, not its reads, and the cost follows the area of glass. A page with 31 small
      glass was cheap.
    - So the shader cannot be made cheap enough by trimming it: even plain blur is twice the
      budget. What must change is how much of the screen runs it each frame.*
53. **Deep in the glass, skip the rim.** Most terms of the look (bevel, its shading, the bend, rim
    light, mirror, lines, the drop shadow) are nothing past a certain depth.
    ✅ *Done: a pixel further in than any rim term reaches, in a glass with no neighbour melted
    into it and no blob, skips them (`deep` in the shader): no height field, no normal, no
    shadow, no bezel pull. The mirror's band counts in that reach only while the glass mirrors.
    Captures the same to 1 level.*
54. **Glass on the page painted from a picture (`GlassPaintedBackground`, `GlassLive`).** Glass on
    a page that is a still background (colour, soft glows) needs no backdrop pass: it can be drawn
    from a picture of that background.
    ✅ *Done: `GlassPaintedBackground(background:, child:, enabled:)` takes a picture of its
    background after each frame it is painted (`toImageSync`, the screen's resolution), and the
    glass under it is drawn as ordinary painting: the shader as a `Paint`'s shader over its own
    box, reading that picture (`uPaint` tells the shader so; it then draws only its own colour).
    Frosted glass reads a blurred copy of the picture, kept per blur, in place of a frost pass.
    What floats over content and must see it is live, reading the screen as before:
    `GlassLive(child:)` marks it. The kit's floating widgets are live by themselves (app bars,
    navigation and tab bars, the dock, dialogs, toasts, menus, popups, search), and so is glass
    that bends what its own widget paints beneath it (a badge's text, the tabs' lens, the
    slide-to-confirm's thumb: `GlassCanvas(live: true)`).
    Captures, live against painted: within 23 levels over about 3,000 px, light and dark. Seen in
    the app: round buttons on a card are a little darker (they show the page, not the card under
    them), and a field no longer mirrors a ghost of the label above it. On the phone the page went
    from 26 passes to 6, yet its frame time hardly moved (37–47 ms; no mirror 22–26): the passes
    were not the cost, the shader's arithmetic over the area is.*
55. **Painted glass baked into an image.** Painted glass reads a still picture, so its look depends
    only on its own state and where it lies over that picture: it can be drawn once and kept.
    ✅ *Done: painted glass whose look (every uniform but its position) held still for a frame is
    drawn into an image at the screen's resolution, and the image is drawn after that: a scroll
    costs one image a glass, not the shader over every pixel. While its look changes (a press, a
    slide) the shader runs straight onto the screen. At most 1 glass is baked a frame, and only glass on the screen
    (glass waiting its turn asks for another frame). Come to rest (150 ms in place) more than 160 px from where it was
    baked, a glass is baked again there; while it moves, its image goes along as it is. Until
    then the image shows the page where it was baked: over a soft background, not to be seen.
    The app's pages baked are the same as painted but for the clock. Not covered by a widget
    test: the shader does not load under `flutter test`.
    On the phone, the page held still: raster 3–7 ms, 90 fps of 90 (from 37–47 ms). Scrolling, at
    first it baked again whenever a glass had moved 32 px: two bakes nearly every frame (about 40
    in half a second), each as dear as the glass drawn live, and raster stayed 25–30 ms. Now a
    glass is baked again only once it comes to rest. That left 20–38 bakes a half second while
    scrolling: the look of each card held the live top bar its rim mirrors (`uLate`), which moves
    against the card on every scroll, so the card was never still. Painted glass now heeds only
    painted glass (which moves with it; live glass is not in its picture anyway), painted glass
    counts as in the scene for its neighbours (before, it was never mirrored by the card under
    it), and two looks the same but for rounding are the same.
    Then (120 Hz): still, 2–6 ms at 120 fps; scrolling 16–20 ms at worst, 10–45 bakes a half
    second. Baked glass is now drawn at full quality whatever `GlassQuality.adaptive` says (its
    turn to low baked every glass again, which made frames late, which kept it low), and is
    baked again only once it comes to rest over 160 px from where it was baked, from 32.
    Then: scrolling at 95–118 fps, raster 4.5–11 ms on average, the worst frames (18–28 ms) the
    ones with bakes. `GLASS_BAKE_LOG=true` prints why each glass is baked or stops being steady;
    a finger scroll on macOS (the app's capture tool) showed three causes, all fixed: a frame
    between two moves of a finger counted as rest (rest is now 150 ms in place); glass off the
    screen was baked too (now only glass on screen); and `GlassQuality.adaptive`'s turn marked
    every glass stale (baked glass now goes by its look alone). One bake a frame, from two: a
    large card's bake is a frame's budget on the phone. A 600 px scroll of the busiest page: each
    glass on screen baked once, none while moving, 7 once it came to rest (1 a frame). To
    measure again.*
56. **A cheaper mirror for live glass.** What is still live (the floating bars) runs the mirror
    over a band up to 0.58 × its reach deep.
    ✅ *Done: one read each way a depth (the mirrored and what lies under it), along the rim by
    turns, in place of three across: 6 reads of 3 taps, 18 points a rim pixel from 36. With 2
    taps (12 points) text and stripes near the rim showed as streaks; with 3 they do not. The
    demo and scroll captures are within a few levels of before, and the rim lines the same.*

57. **A scroll does not light the glass it starts on.** A finger that lands on a card to scroll
    lit it (its press light and glow), and the lit card was drawn live, not baked, while it faded.
    ✅ *Done: in a scrolling page (a `Scrollable` above it), a finger (touch or stylus; not a
    mouse) landing on a `GlassLayer` is not a press yet, as iOS delays touches in a scroll view.
    It becomes one if it holds still for `kPressTimeout` (100 ms), or lifts within `kTouchSlop`
    (18 px) of where it landed: a tap, which plays the press as the finger lifts (held 120 ms,
    then let go). Moved further first, it is a scroll and lights nothing; a press already held
    that then moves past the slop lets go. Outside a scrolling page, and with a mouse, a press
    lights as it lands, as before. The tap's callbacks are not touched. 5 tests
    (`scroll_press_test.dart`). The 600 px scroll on macOS: no glass changes its look.*

### Measured so far
Working out each glass's place per frame costs 4–16 µs per glass (about 0.1 ms a frame for 8–18 glass),
and unchanged glass reuses its last filter. The real cost is the shader on the GPU: about 1 ms a frame
for 8 glass while scrolling (macOS, profile build, `GLASS_STATS`).
On a phone the shader's arithmetic over the area of glass is the cost (step 52): about 0.35 ms a
frame for each percent of the screen under glass. Glass over a still page is baked (steps 54–55),
so only floating glass runs the shader each frame.

### On hold
- Tilt lighting from the gyroscope.

## Known limits
- **Web:** `ImageFilter.shader` needs Impeller, which Flutter web does not use, so web gets the plain fallback.
- **Mip levels:** Flutter shaders cannot read mip levels, so the original's slight blur of clear glass
  (`blurCenter`/`blurEdge`) is a small box of taps. Close, but not bit-exact.
