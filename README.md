# liquid_glass_ui

Liquid glass widgets for Flutter, drawn with a fragment shader over the real backdrop: the glass
bends what lies behind it at its rim, splits its colours a little, frosts it, lights its rim, and
melts into neighbouring glass. Buttons swell and follow a drag, menus grow out of their controls
on one spring, and a page leans in and ripples when something lands on it.

A port of [Liquid Glass UI](https://github.com/bilalgursen/liquid-glass) by Bilal Abdullah Gürşen
(React and WebGL2, MIT), matched to the original
[demo site](https://liquidglass.onemorethink.dev) capture by capture. It also adds widgets that
the original doesn't have (see [Beyond the original](#beyond-the-original)).

- [Install](#install)
- [Start](#start)
- [Widgets](#widgets)
- [Beyond the original](#beyond-the-original)
- [Theming and tuning](#theming-and-tuning)
- [Platforms and fallbacks](#platforms-and-fallbacks)
- [Accessibility](#accessibility)
- [Performance](#performance)
- [Testing your app](#testing-your-app)
- [The example app](#the-example-app)
- [Credits](#credits)

## Install

The package is not on pub.dev yet. Depend on it from git:

```yaml
dependencies:
  liquid_glass_ui:
    git: https://github.com/VivXwan/liquid-glass.git
```

It needs Flutter 3.47 or later and Dart 3.13 or later.

## Start

```dart
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

MaterialApp(
  // Optional app-wide parts: toasts, the page ripple, the colour sweep.
  builder: (context, child) => GlassToaster(child: GlassPageRipple(child: GlassSweep(child: child!))),
  home: GlassScope(                         // once, near the top: the page colour and pointer light
    surface: const Color(0xFFECECEE),
    child: Scaffold(
      body: Center(
        child: GlassButton(onPressed: () {}, child: const Text('Begin')),
      ),
    ),
  ),
);
```

`GlassScope` tells the glass the colour of the page it sits on: clear glass is tinted white on a
light page and black on a dark one. Leave out `surface` to use the theme's
`scaffoldBackgroundColor`.

## Widgets

Every widget follows light and dark pages, reduced motion, text direction and the screen reader.

### Controls

| Widget | What it is |
|---|---|
| `GlassButton` | Clear or tinted glass, sizes `sm` to `xl`. Press and drag it: it follows, stretches and lights where it is pressed. |
| `GlassButtonGroup` | Several buttons in one body of glass; labels reveal and merge. `GlassButtonGroupItem`, `GlassButtonGroupSeparator`, `GlassButtonGroupText`. |
| `GlassActionButton` | A button that works: its arrow floats off as a droplet while the `Future` runs, then lands as a tick (or sweeps the page with `GlassActionSweep`). |
| `GlassSlideToConfirm` | Drag the thumb to the end and let go; pending and success labels follow the `Future`. |
| `GlassSwitch` | Its knob swells into a lens as it crosses. |
| `GlassCheckbox` | A cap of glass over the box; press and hold it. |
| `GlassSlider` | A small pill at rest that opens into a lens while dragged. |
| `GlassTabs<T>` | Segmented choice: the selection is a lens that slides, and can be dragged across. |
| `GlassBadge` | A small pill whose text flows through the glass. |
| `GlassTextField` | A field of glass with label, hint, prefix, suffix, error, one line or many; a ring when focused. |

```dart
GlassActionButton(
  material: GlassMaterial.tinted,
  color: const Color(0xFF0A6CFF),
  pendingLabel: const Text('Offering'),
  successLabel: const Text('Offered'),
  onAction: offer,            // return the Future: pending lasts until it completes
  child: const Text('Offer'),
)

GlassTabs<String>(
  semanticLabel: 'Range',
  value: range,
  onChanged: (v) => setState(() => range = v),
  options: const [GlassTabOption(value: 'day', label: 'Day'), GlassTabOption(value: 'week', label: 'Week')],
)

GlassSwitch(value: on, onChanged: (v) => setState(() => on = v))
GlassSlider(value: volume, onChanged: (v) => setState(() => volume = v))
GlassTextField(label: 'Name', hint: 'As on the scroll', prefix: const Icon(Icons.person_outline))
```

### Surfaces that open out of their control

| Widget | What it is |
|---|---|
| `GlassSelect<T>` | A select whose list swells out of the control on a neck that thins and snaps. |
| `GlassDropdownMenu` | A menu of actions that is one body of glass with its control. |
| `GlassMenu` | A menu with groups, labels, shortcuts, check and radio items, and submenus (`GlassMenuItem`, `GlassMenuGroup`, `GlassMenuLabel`, `GlassMenuCheckboxItem`, `GlassMenuRadioGroup`, `GlassMenuSub`, `GlassMenuSeparator`, `GlassMenuShortcut`). |
| `GlassPopover` | A card that grows out of its button. |
| `GlassSearch` | A search field whose result layers bud off its end as droplets; ranked, with completion, and slow sources (`GlassSearchLayer`, `GlassSearchItem`). |
| `showGlassDialog` / `GlassDialog` | A dialog pane over a dimmed page (`GlassDialogTitle`, `GlassDialogDescription`, `GlassDialogField`, `GlassDialogFooter`, `GlassDialogClose`). |
| `GlassPopup` | The engine under all of these, for surfaces of your own. |

```dart
GlassMenu(
  label: 'View',
  items: [
    GlassMenuItem(icon: const Icon(Icons.bookmark_border), label: const Text('Save verse'), onSelected: save),
    const GlassMenuSeparator(),
    GlassMenuItem(label: const Text('Remove'), destructive: true, onSelected: remove),
  ],
)

showGlassDialog(
  context: context,
  builder: (context) => const GlassDialog(children: [
    GlassDialogTitle('Begin the recitation?'),
    GlassDialogDescription('All eighteen chapters, in order.'),
    GlassDialogFooter(children: [GlassDialogClose(child: Text('Not now')), GlassDialogClose(value: true, child: Text('Begin'))]),
  ]),
);
```

### Cards, layout and motion

| Widget | What it is |
|---|---|
| `GlassCard` | Frosted, clear or tinted glass around content. |
| `GlassAccordion` | Pills that grow into cards, and tiles that part to let one open (`GlassAccordionList`, `GlassAccordionItem`, previous/next/close controls). |
| `GlassGroup` | Glass inside it melts together where it comes near (cohesion). |
| `GlassBackdropGroup` | Glass in it shares one backdrop read: cheaper for long lists of glass. |
| `GlassHero` | Glass that flies between routes, morphing its shape (`GlassMorphTween`, `GlassHeroRoute`). |
| `GlassToaster` / `GlassToasts` | Toasts that land with the page leaning in; a press fans the pile into a list; swipe one away; promises. |
| `GlassPageRipple` | The page leans in where something lands and a ripple runs out (`GlassPageRipple.gather`). |
| `GlassSweep` | A page turned behind a wave of colour while work runs (`sweepTo`, `GlassSweep.turn`, `GlassSweepRoute`, `GlassSweepPull`). |
| `GlassLayer` | The glass itself, around any child: the base of every widget above. |

```dart
GlassToasts.page.promise(
  save(),
  loading: GlassToastMessage('Saving…'),
  success: (_) => GlassToastMessage('Saved'),
  error: (_) => GlassToastMessage('Could not save'),
);
```

## Beyond the original

These widgets are not in the React original. Flutter makes them possible, and they follow iOS 26.

| Widget | What it is |
|---|---|
| `GlassNavigationBar` | The bottom bar: places in a capsule, the shown one on a sliding lens, actions beside it in glass of their own. Pass `minimized`, or wrap the screen in `GlassScrollMinimize`, and it folds into a round pill of the shown place as the page scrolls down and opens again as it scrolls back. |
| `GlassTabBar` | A `TabBar` of glass under an `AppBar`, following its `TabController` both ways. |
| `GlassSliverAppBar` | A large title that folds into the bar as the page scrolls, round glass back and action buttons, and a soft scroll edge that comes in as the page passes under. |
| `showGlassSheet` | A bottom sheet of glass with detents, a grabber, and a morph out of the control that opened it. |
| `GlassContextMenu` | Long-press or right-click: the widget lifts over a blurred, dimmed page and a glass menu opens beside it. |
| `GlassRefreshIndicator` | Pull to refresh with a drop of glass that hangs from the top on a neck, lets go, turns while the work runs, and melts back. |
| `GlassShape` | Clear glass of any rounded shape you give it, with a second body melted into it. |
| `GlassVibrantText` | Text inked per pixel from what lies behind it: dark over light, light over dark, taking some of the backdrop's hue. |
| `GlassHaptic` | Haptics matched to the glass's motion (press, toggle, snap, confirm); off with `GlassTheme.haptics`. |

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

GlassContextMenu(
  items: [GlassMenuItem(icon: const Icon(Icons.copy_rounded), label: const Text('Copy'), onSelected: copy)],
  child: const VerseCard(),
)

GlassRefreshIndicator(onRefresh: reload, child: ListView(children: sayings))

showGlassSheet(
  context: context,
  from: context,                              // grows out of the control
  detents: const [0.5, 1],
  builder: (context, scroll) => ListView(controller: scroll, children: chapters),
);
```

## Theming and tuning

`GlassTheme` is a `ThemeExtension`, so the whole app's glass is set in one place and animates with
the theme:

```dart
MaterialApp(
  theme: ThemeData(extensions: const [GlassTheme.ios]),
  darkTheme: ThemeData.dark().copyWith(extensions: [GlassTheme.ios.copyWith(surface: const Color(0xFF0A0A0A))]),
)
```

- **Looks:** `GlassTheme.clear` (the default, as the original), `GlassTheme.frosted`,
  `GlassTheme.tinted(color)`, and `GlassTheme.ios` (a rounded bezel that bends the page in at the
  rim, split colours, a lit rim, and smoothed corners).
- **`GlassOptics`** tunes any glass, under the theme's own:
  - the bend: `refraction`, `bendMode` (edge or bezel), `bendDepth`, `bendCurve`, `dispersion`, `magnify`, `zoom`;
  - the frost: `frostMix`, `frostEdge`, `saturation`, `clearBlur`;
  - the light: `rim`, `rimWidth`, `fresnel`, `inner`, `reflection`, `caustic`, `mirror`, `cursorLight`;
  - the shadow: `shadow`, `shadowSoftness`, `shadowOffset`;
  - the colours: `tintColor`, `borderColor`, `outlineColor`;
  - **`cornerSmoothing`**: Apple's continuous "squircle" corners, 0 to 1;
  - and a `dark` override for dark glass.

  Changing a value redraws the glass without a rebuild, so it can follow a slider.
- **`GlassTheme.quality`:**
  - `full`;
  - `low`: about a third of the shader's reads, for slow phones;
  - `adaptive`: full until frames run late, then low until they have kept time a while. Listen to
    `GlassAdaptiveQuality.low` to see which.
- **`GlassTempo`:** how fast a control's labels change: `standard` (about 400 ms) or `quick` (250 ms).

## Platforms and fallbacks

The shader runs where Flutter uses **Impeller**: iOS, Android and macOS.

Where it cannot run (the web, or Skia), each glass falls back to a look built from blur and
paint: the page blurred and made more vivid, the glass's tint, a sheen across its top, and a rim
lit at the top left. The motion is the same as with the shader. `GlassProgram.supported` says
which one you get.

## Accessibility

- **Reduce transparency and high contrast** (from the system, `GlassTheme.reduceTransparency` or
  `GlassScope.reduceTransparency`) draw every glass plainly, with flat fills and no motion of the
  glass.
- **Reduce motion** turns springs and morphs into fades or instant changes.
- **Screen readers:** every control has semantics (labels, states, live regions for toasts and
  refreshes). Menus and dialogs trap and restore focus, and Escape closes them.
- **Keyboard:** tabs, menus, select, search and dialogs can be driven by keyboard.

## Performance

- Each glass is a backdrop filter that runs the shader over its own bounds. Unchanged glass
  reuses its last filter.
- Working out each glass's place costs 4–16 µs per glass per frame.
- On a 120 Hz Android phone (Android 17), the gallery was not GPU-bound. `GlassQuality.low` and
  `adaptive` are there for phones where the GPU is the limit.
- `GlassBackdropGroup` shares one backdrop read among many glasses (long lists).
- Build with `--dart-define=GLASS_STATS=true` to print the glass's per-frame cost.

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
    await settleGlass(tester);        // frames of 16 ms until nothing moves
    expect(find.text('Saved'), findsOneWidget);
  });
}
```

`pumpGlass(tester, duration)` runs time in 16 ms frames, because the glass's clock takes at most
1/30 s a frame.

## The example app

[example/](example/) is a gallery of every widget, with three tabs:

- **Components:** every widget in light and dark, under a glass bottom bar that folds as you
  scroll.
- **Demos:** one page per scene.
  - From the original site: card, tabs, droplet, compare.
  - Added in this port: bars, pull to refresh, sheet, context menu, vibrant text, app bar.
  - Tools: the tuner, for every optic.
- **Screen:** a video editor laid out in glass (three columns when wide, tabs when narrow).

```sh
cd example
flutter run -d macos          # or an Android or iOS device
flutter build apk --release   # build/app/outputs/flutter-apk/app-release.apk
```

The demos' content is drawn from Hindu philosophy: the Vedas, Upanishads and the Gita. The
example also has a capture harness (`--dart-define=CAPTURE=…`, see the top of
[example/lib/main.dart](example/lib/main.dart)) used to compare each widget with the original
site frame by frame. The comparison tools are in [tool/compare/](tool/compare/).

How the port was built, step by step, with what was measured: [PLAN.md](PLAN.md).

## Credits

The shader, constants and behaviour are ported from
[Liquid Glass UI](https://github.com/bilalgursen/liquid-glass), © 2026 Bilal Abdullah Gürşen,
under the MIT License. Its own credits carry over: the smooth union of shapes comes from
[Liquid Glass Studio](https://github.com/iyinchao/liquid-glass-studio) (MIT). Full notices:
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
