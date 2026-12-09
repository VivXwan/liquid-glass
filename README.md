# liquid_glass_ui

Liquid glass widgets for Flutter, drawn with a fragment shader over the real backdrop. The glass
does several things:
- it bends what lies behind it at its rim, splits its colours a little and frosts it;
- it lights its rim, and melts into nearby glass;
- buttons swell and follow a drag;
- menus and selects grow out of their controls;
- the page can lean in and ripple when something lands on it.

It is a port of [Liquid Glass UI](https://github.com/bilalgursen/liquid-glass) by Bilal Abdullah
Gürşen (React and WebGL2, MIT). It was compared against the original's
[demo site](https://liquidglass.onemorethink.dev) widget by widget. It also adds widgets the
original doesn't have (see [Beyond the original](#beyond-the-original)).

## Install

```yaml
dependencies:
  liquid_glass_ui:
    git: https://github.com/VivXwan/liquid-glass.git
```

It needs Flutter 3.47 or later.

## Start

```dart
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

GlassScope(
  surface: const Color(0xFFECECEE), // the page colour the glass sits on
  child: GlassButton(onPressed: () {}, child: const Text('Begin')),
)
```

Put one `GlassScope` near the top of the app. It tells the glass the colour of the page under it
(clear glass is tinted white on a light page and black on a dark one) and tracks the pointer for
the rim light. Without `surface` it takes `GlassTheme.surface`, or else the theme's
`scaffoldBackgroundColor`.

Toasts, the page ripple and the colour sweep each wrap the app once, in `MaterialApp.builder`:

```dart
MaterialApp(builder: (context, child) => GlassToaster(child: child!))
```

## Widgets

### Controls

| Widget | What it is |
|---|---|
| `GlassButton` | Clear or tinted glass, in sizes `sm` to `xl`. Pressed and dragged, it follows the finger, stretches and lights up. |
| `GlassButtonGroup` | Several buttons in one body of glass (`GlassButtonGroupItem`, `GlassButtonGroupSeparator`, `GlassButtonGroupText`). |
| `GlassActionButton` | A button for one async action. Its arrow is a droplet that melts into the body while the action runs (a spinner turns), then a check draws itself in. |
| `GlassSlideToConfirm` | Drag the thumb to the end and let go. Its pending and success labels follow the `Future`. |
| `GlassSwitch` | A switch whose knob swells into a lens as it crosses. |
| `GlassCheckbox` | A checkbox with a cap of glass over the box. |
| `GlassSlider` | A small pill at rest that opens into a lens while dragged. |
| `GlassTabs<T>` | A segmented choice: the selection is a lens that slides and can be dragged across. Side by side, or one under another (`direction: Axis.vertical`). |
| `GlassBadge` | A small pill whose text flows through the glass. |
| `GlassTextField` | A text field of glass (label, hint, prefix, suffix, error; one line or many) with a ring when focused. |

```dart
GlassActionButton(
  material: GlassMaterial.tinted,
  color: const Color(0xFF0A6CFF),
  pendingLabel: const Text('Offering'),
  successLabel: const Text('Offered'),
  onAction: offer, // return the Future: pending lasts until it completes
  child: const Text('Offer'),
)

GlassTabs<String>(
  semanticLabel: 'Range',
  value: range,
  onChanged: (v) => setState(() => range = v),
  options: const [GlassTabOption(value: 'day', label: 'Day'), GlassTabOption(value: 'week', label: 'Week')],
)
```

### Menus, selects and dialogs

| Widget | What it is |
|---|---|
| `GlassSelect<T>` | A select whose list swells out of the whole button, holds on by a neck that thins and snaps, and closes by the same motion backwards. |
| `GlassDropdownMenu` | A menu of actions that is one body of glass with its control. |
| `GlassMenu` | A menu with groups, labels, shortcuts, check and radio items and submenus (`GlassMenuItem`, `GlassMenuGroup`, `GlassMenuLabel`, `GlassMenuShortcut`, `GlassMenuCheckboxItem`, `GlassMenuRadioGroup`, `GlassMenuSub`, `GlassMenuSeparator`). |
| `GlassPopover` | Your own content, which its button unfolds into. |
| `GlassSearch` | A search field whose result layers (`GlassSearchLayer`, `GlassSearchItem`) bud off its end as droplets. Results are ranked and completed as you type, and can come from a `Future`. |
| `showGlassDialog`, `GlassDialog` | A dialog pane over a dimmed page (`GlassDialogTitle`, `GlassDialogDescription`, `GlassDialogField`, `GlassDialogFooter`, `GlassDialogClose`). |
| `GlassPopup` | The engine under the select, dropdown menu, menu and popover, for surfaces of your own. |

```dart
showGlassDialog(
  context: context,
  builder: (context) => const GlassDialog(children: [
    GlassDialogTitle('Begin the recitation?'),
    GlassDialogDescription('All eighteen chapters, in order.'),
    GlassDialogFooter(children: [
      GlassDialogClose(child: Text('Not now')),
      GlassDialogClose(value: true, child: Text('Begin')),
    ]),
  ]),
);
```

### Cards, groups and motion

| Widget | What it is |
|---|---|
| `GlassCard` | Frosted, clear or tinted glass around content. |
| `GlassAccordion` | Pills that grow into cards, or tiles that part to let one open (`GlassAccordionList`, `GlassAccordionItem`, `GlassAccordionPrevious`, `GlassAccordionNext`, `GlassAccordionClose`). |
| `GlassGroup` | Buttons inside it melt into one another when they come within reach. |
| `GlassBackdropGroup` | Glass inside it reads one copy of the screen instead of one each, for lists of glass cards that don't lie over other glass. |
| `GlassHero` | A shape of glass that flies from one route to the next, morphing as it goes (`GlassMorphTween`, `GlassHeroRoute`). |
| `GlassToaster`, `GlassToasts` | Toasts. The page leans in where one will land; a press opens the pile into a list; swipe one away. Toasts can follow a `Future` (`promise`). |
| `GlassPageRipple` | Press the page: it leans in, lets go, and a ripple runs out. |
| `GlassSweep` | A page that turns behind a wave of colour while work runs (`sweepTo`, `GlassSweep.turn`, `GlassSweepRoute`, `GlassSweepPull`). |
| `GlassLayer` | The glass itself, around any child: the base of the widgets above. |

```dart
GlassToasts.page.promise(
  save(),
  loading: GlassToastMessage('Saving…'),
  success: (_) => GlassToastMessage('Saved'),
  error: (_) => GlassToastMessage('Could not save'),
);
```

## Beyond the original

These widgets are not in the original.

| Widget | What it is |
|---|---|
| `GlassNavigationBar` | The bottom bar: places in a capsule of glass with the shown one on a sliding lens, and actions beside it. With `minimized`, or under a `GlassScrollMinimize`, it folds into a round pill of the shown place as the page scrolls down, and opens again as it scrolls back. |
| `GlassTabBar` | A tab bar of glass for an `AppBar`, following its `TabController` both ways. |
| `GlassDock` | Navigation floating in a capsule of glass at an edge of the window: a column at the side of a wide window, a row at the foot of a narrow one. Its handle drags it along its edge or across to the other, and tucks it into a tab at the edge (`GlassDockItem`, `GlassDockAction`, `GlassDockController`). |
| `GlassSliverAppBar` | A large title that folds into the bar as the page scrolls. Round glass back and action buttons. The page under the bar is softened once it scrolls under. |
| `showGlassSheet` | A bottom sheet of glass with detents and a grabber, grown out of the control that opened it. |
| `GlassContextMenu` | Long-press or right-click: the widget lifts over a blurred, dimmed page, and a glass menu opens beside it. |
| `GlassRefreshIndicator` | Pull to refresh with a drop of glass. It hangs from the top on a neck, lets go, turns while the work runs, then melts back. |
| `GlassShape` | Clear glass of a rounded shape you give it, with a second body melted into it. |
| `GlassVibrantText` | Text inked per pixel from what lies behind it: dark over light, light over dark. |
| `GlassPaintedBackground` | The page's glass drawn from a still picture of its background, and baked into an image while it holds still: see [Performance](#performance). `GlassLive` marks what floats over content and reads the screen live. |
| `GlassHaptic` | A light tap of the phone on presses, toggles, snaps and a confirmed slide. Off with `GlassTheme(haptics: false)`. |

```dart
GlassScrollMinimize(
  child: Scaffold(
    extendBody: true,
    body: ListView(children: verses),
    bottomNavigationBar: GlassNavigationBar(
      selectedIndex: page,
      onDestinationSelected: (i) => setState(() => page = i),
      destinations: const [
        GlassNavigationDestination(icon: Icon(Icons.auto_stories_outlined), selectedIcon: Icon(Icons.auto_stories), label: 'Shastras'),
        GlassNavigationDestination(icon: Icon(Icons.self_improvement), label: 'Self'),
      ],
    ),
  ),
)

showGlassSheet(
  context: context,
  from: context, // grows out of this control
  builder: (context, scroll) => ListView(controller: scroll, children: chapters),
);
```

## Theming and tuning

`GlassTheme` is a `ThemeExtension`, so the glass of the whole app can be set in one place:

```dart
MaterialApp(
  theme: ThemeData(extensions: const [GlassTheme.ios]),
  darkTheme: ThemeData.dark().copyWith(extensions: [GlassTheme.ios.copyWith(surface: const Color(0xFF0A0A0A))]),
)
```

### Looks

| Look | What it is |
|---|---|
| `GlassTheme.clear` | The default. |
| `GlassTheme.frosted` | Frosted glass. |
| `GlassTheme.tinted(color)` | Glass with a cast of `color`. |
| `GlassTheme.ios` | A rounded bezel that bends the page in at the rim, colours split at the rim, a lit rim, and smoothed corners. |

### `GlassOptics`

`GlassOptics` fine-tunes any glass, over the theme's own values:

| What | Values |
|---|---|
| Bend | `refraction`, `bendMode`, `bendDepth`, `bendCurve`, `dispersion`, `magnify`, `zoom` |
| Frost | `frostMix`, `frostEdge`, `saturation`, `clearBlur` |
| Light | `rim`, `rimWidth`, `fresnel`, `inner`, `reflection`, `caustic`, `mirror`, `cursorLight` |
| Shadow | `shadow`, `shadowSoftness`, `shadowOffset` |
| Colours | `tintColor`, `borderColor`, `outlineColor`, and `dark` for dark glass |
| Corners | `cornerSmoothing` (0–1): Apple's continuous corners in place of round ones |

Changing a value redraws the glass without rebuilding it, so it can follow a slider.

### Quality

`GlassTheme.quality` sets how much work the shader does:

| Value | What it does |
|---|---|
| `full` | The default. |
| `low` | About a third of the shader's reads. |
| `adaptive` | Full until frames run late, then low until they keep time again. `GlassAdaptiveQuality.low` says which one is in use. |

## Platforms

The shader needs Impeller. It has been run on macOS and Android. iOS also uses Impeller but has not
been tried. `GlassProgram.supported` says whether the shader can run.

Where it can't run (the web, or Skia), glass is drawn without it:
- glass layers and cards: the page blurred and made more vivid, with the glass's tint, a sheen
  across the top and a lit rim;
- the switch, slider and checkbox: plain fallbacks of their own.

Without the shader the glass does not swell or stretch, but the controls work the same.

## Accessibility

- **Reduce transparency:** with the system's high contrast, or `GlassTheme.reduceTransparency` /
  `GlassScope.reduceTransparency`, glass is drawn with flat fills and does not move.
- **Reduce motion:** the system's setting is honoured.
- **Screen readers:** controls carry labels and states for them.
- **Keyboard:**
  - the controls, menus, select, popover, search and dialog are covered by keyboard tests;
  - Escape closes the menus, select, popover, search, dialog and context menu.

## Performance

Each glass that reads the screen live is a backdrop filter running the shader over its own
bounds. On a phone the shader's cost follows the area of glass on screen, so a page covered in
live glass will not keep 120 Hz. Glass that hasn't changed reuses its last filter.

### Making an app fast

The kit can't tell which background is still or which glass floats, so an app says so:

1. Wrap each page in `GlassPaintedBackground`, with the page's still background (its colour,
   gradients, soft glows) as `background:` and everything else as `child:`.
2. Wrap your own floating glass (a custom top bar, a drawer, an overlay) in `GlassLive`. The kit's
   own floating widgets need nothing.
3. Check with `GlassStats.backdropsUnder` (below): the live passes should be the floating glass
   only.

Without these steps every glass reads the screen live, as before. On the test phone (Motorola
Signature, 120 Hz), an app's busiest page took 47–55 ms a frame with every glass live. Painted
and baked, it took 2–6 ms while still.

### Glass over a still page: `GlassPaintedBackground`

As Apple does, keep live glass for what floats over content (bars, docks, menus, dialogs), and
put the page's own glass (cards, fields, buttons on it) over a still background:

```dart
GlassPaintedBackground(
  background: const ColoredBox(color: Color(0xFF101014)), // colour, gradients, soft glows
  child: Scaffold(
    backgroundColor: Colors.transparent,
    body: ListView(children: cards),
  ),
)
```

- The background is captured as a picture whenever it repaints. Glass under it is drawn from that
  picture, with no backdrop pass.
- Glass that holds still is drawn once into an image (baked). After that, a scroll draws only
  the image. While its look changes (a press, a slide) it runs the shader. When it comes to rest
  more than 160 px from where it was baked, it is baked again there, one glass a frame, and only
  glass on screen. It is always baked at full quality.
- Painted glass shows the background only. It doesn't show content scrolling beneath it, or glass
  beneath it: a button on a card shows the page, not the card.
- The kit's floating widgets read the screen live by themselves: app bars, navigation and tab
  bars, the dock, dialogs, toasts, menus, popups and search. Wrap anything else that floats over
  content in `GlassLive(child: …)`.
- `enabled: false` turns it off, so every glass reads the screen live again.
- In a scrolling page, a finger that lands on glass doesn't light it straight away, as on iOS.
  A tap lights as the finger lifts, a press held still for 100 ms lights then, and a scroll lights
  nothing. With a mouse, or outside a scrolling page, a press lights as it lands.

### Measuring

- `GlassStats.backdropsUnder(layer, screen: rect)` counts the backdrop passes in a layer tree by
  kind, the painted glass, how many glass are on screen and how much of the screen they cover.
  `GlassStats.bakes` counts bakes, and `--dart-define=GLASS_BAKE_LOG=true` prints why each glass
  is baked.
- `GlassStats.drawGlass` and `GlassStats.drawShadows` leave the glass or its shadows undrawn, to
  see what of a frame they cost.
- Building with `--dart-define=GLASS_STATS=true` counts the glass's own CPU cost per frame.
- `example/lib/bench.dart` times glass laid out case by case over an animated background. Run it
  as a profile build: `flutter build macos --profile -t lib/bench.dart`.
- `low` and `adaptive` quality read less. On the test phone the shader was limited by its
  arithmetic, not its reads, so they gained little there.

## Testing your app

Widget tests have no shader. `package:liquid_glass_ui/testing.dart` makes the glass move as if it
were drawn, and lets a test wait for it to settle:

```dart
import 'package:liquid_glass_ui/testing.dart';

void main() {
  setUpGlassTests();
  testWidgets('saves', (tester) async {
    await tester.pumpWidget(glassTestApp(const SaveButton()));
    await tester.tap(find.text('Save'));
    await settleGlass(tester);
    expect(find.text('Saved'), findsOneWidget);
  });
}
```

- `settleGlass` pumps 16 ms frames until nothing is scheduled.
- `pumpGlass(tester, duration)` runs a length of time in 16 ms frames. The glass moves on at most
  1/30 s a frame, so one long `pump` does not move it that far.

## Example app

[example/](example/) has three tabs:
- **Components:** the widgets, with a switch between light and dark.
- **Demos:** a page for each widget and for the additions above, and a tuner for the glass's
  optics.
- **Screen:** a video editor laid out in glass.

```sh
cd example
flutter run
```

## Credits

The shader, constants and behaviour are ported from
[Liquid Glass UI](https://github.com/bilalgursen/liquid-glass), © 2026 Bilal Abdullah Gürşen,
MIT License. That project credits [Liquid Glass Studio](https://github.com/iyinchao/liquid-glass-studio)
(MIT) for the smooth union of shapes. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and
[LICENSE](LICENSE).
