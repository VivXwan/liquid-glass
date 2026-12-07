import 'dart:math' as math;
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'bars.dart';
import 'hero.dart';
import 'tuner.dart';
import 'accordion.dart';
import 'action.dart';
import 'ripple.dart';
import 'sweep.dart';
import 'toast.dart';
import 'badge.dart';
import 'card.dart';
import 'choice.dart';
import 'checkbox.dart';
import 'compare.dart';
import 'droplet.dart';
import 'gallery.dart';
import 'group.dart';
import 'popups.dart';
import 'scroll.dart';
import 'refresh.dart';
import 'screen.dart';
import 'sheet.dart';
import 'context_menu.dart';
import 'vibrant.dart';
import 'app_bar.dart';
import 'field.dart';
import 'slide.dart';
import 'slider.dart';
import 'switch.dart';
import 'tabs.dart';

/// Capture mode, for checking the look without a person at the screen:
///   flutter build macos --debug --dart-define=CAPTURE=shot.png [options], then run the app.
/// It draws a scene, writes a PNG into the app's temp folder (the app is sandboxed; it prints
/// the path) and quits. Options, each a --dart-define:
///   SCENE=gallery|demo|compare|scroll|droplet|choice|badge|card|tabs|group|action|slide|slider|switch|checkbox|screen|…  which scene (default: the gallery of every part;
///                               DARK=true: the card and tabs scenes on a dark page)
///   CAPTURE_AT=ms               droplet scene: capture this long after its droplets split (default 1500)
///   PRESS=label                 hold a press on the button whose Text is `label`
///   PRESS_AT=x,y                or at this point (logical px from the top-left)
///   PRESS_HOLD=ms               how long the press is held before the capture (default 450)
///   DRAG=dx,dy                  then glide the held pointer this far over 200 ms, and hold it there
///   DRAG_HOLD=ms                how long it is held there before the capture (default 450)
///   LET_GO=ms                   then let go, and capture this long after
///   SCROLL=px | anim:px         scroll the scroll scene this far before the capture (anim:
///                               captures halfway through an animated scroll of SCROLL_MS, 800)
///   STILL=true                  reduced motion (the site's crops take `reducedMotion: 'reduce'`)
///   CAPTURE_DPR=2               the pixel ratio of the capture (the glass is drawn for it)
///   GLASS_STATS=true            instead of a PNG, print frame times and the glass's own cost
///                               (build with --profile for real numbers; GLASS_NOCACHE=true to compare)
///   STATS_MS=ms                 how long GLASS_STATS watches (default 900)
///   HOVER=label                 rest a mouse on the Text `label` for HOVER_WAIT ms (default 1200)
///   HOVER_AT=x,y                or at this point
///   SHOTS=ms,ms,...             with LET_GO: a capture at each of these times after letting go, NAME-ms.png
///   PRESS2=label, LET_GO2=ms    after the first press, press `label` too and let go (Start over)
///   QUALITY=low|full|adaptive   all glass at that GlassQuality (default: adaptive, full in captures)
///   FRAMES=k                    with PRESS and LET_GO: let go at once, then capture exactly k
///                               frames of 1/60 s later (tabs.mjs FRAMES=k drives the site the same way)
const _capture = String.fromEnvironment('CAPTURE');
const _scene = String.fromEnvironment('SCENE', defaultValue: 'gallery');
const _press = String.fromEnvironment('PRESS');
const _scroll = String.fromEnvironment('SCROLL');
const _captureDpr = String.fromEnvironment('CAPTURE_DPR', defaultValue: '2');
const _captureAt = int.fromEnvironment('CAPTURE_AT', defaultValue: 1500);
const _pressAt = String.fromEnvironment('PRESS_AT');
const _pressHold = int.fromEnvironment('PRESS_HOLD', defaultValue: 450);
const _drag = String.fromEnvironment('DRAG');
const _dragHold = int.fromEnvironment('DRAG_HOLD', defaultValue: 450);
const _letGo = int.fromEnvironment('LET_GO', defaultValue: -1);
const _statsMs = int.fromEnvironment('STATS_MS', defaultValue: 900);
const _smooth = String.fromEnvironment('SMOOTH');
const _scrollMs = int.fromEnvironment('SCROLL_MS', defaultValue: 800);
const _frames = int.fromEnvironment('FRAMES', defaultValue: -1);
const _hover = String.fromEnvironment('HOVER');
const _hoverAt = String.fromEnvironment('HOVER_AT');
const _hoverWait = int.fromEnvironment('HOVER_WAIT', defaultValue: 1200);
const _press2 = String.fromEnvironment('PRESS2');
const _letGo2 = int.fromEnvironment('LET_GO2', defaultValue: -1);
const _shots = String.fromEnvironment('SHOTS');
const _quality = String.fromEnvironment('QUALITY');
const _screenW = int.fromEnvironment('SCREEN_W');
// After the presses: type this into the focused text field, then wait TYPE_AT ms.
const _type = String.fromEnvironment('TYPE');
const _typeAt = int.fromEnvironment('TYPE_AT', defaultValue: 1500);

void main() => runApp(const DemoApp());

final _scrollController = ScrollController();

/// The app's light or dark mode: the system's, until the gallery's switch picks one (DARK=true
/// for a capture; other captures are light, whatever the system says).
final appMode = ValueNotifier<ThemeMode>(
  const bool.fromEnvironment('DARK') ? ThemeMode.dark : (_capture.isEmpty ? ThemeMode.system : ThemeMode.light),
);

class DemoApp extends StatelessWidget {
  const DemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    final Widget scene = switch (_scene) {
      'compare' => const CompareScene(),
      'scroll' => ScrollScene(controller: _scrollController),
      'droplet' => const DropletScene(),
      'choice' => const ChoiceScene(dark: true),
      'badge' => const BadgeScene(),
      'card' => const CardScene(dark: bool.fromEnvironment('DARK')),
      'tabs' => const TabsScene(dark: bool.fromEnvironment('DARK')),
      'group' => const GroupScene(),
      'action' => const ActionScene(),
      'slide' => const SlideScene(),
      'slider' => const SliderScene(),
      'switch' => const SwitchScene(),
      'checkbox' => const CheckboxScene(),
      'select' => const SelectScene(),
      'dropdown' => const DropdownScene(),
      'popover' => const PopoverScene(),
      'menu' => const MenuScene(),
      'dialog' => const DialogScene(),
      'search' => const SearchScene(),
      'accordion' => const AccordionScene(),
      'ripple' => const RippleScene(),
      'toast' => const ToastScene(),
      'sweep' => const SweepScene(),
      'bars' => BarsScene(controller: _scrollController),
      'hero' => const HeroScene(),
      'tuner' => const TunerScene(),
      // SCREEN_W=px (captures): laid out this wide (at 10:16) and scaled to the window.
      'screen' when _screenW > 0 => FittedBox(
          alignment: Alignment.topLeft,
          child: SizedBox(width: _screenW.toDouble(), height: _screenW * 0.625, child: const ScreenScene()),
        ),
      'screen' => const ScreenScene(),
      'refresh' => const RefreshScene(),
      'sheet' => const SheetScene(),
      'context' => const ContextMenuScene(),
      'vibrant' => const VibrantScene(),
      'appbar' => AppBarScene(controller: _scrollController),
      'field' => const FieldScene(),
      'demo' => const GlassScope(child: DemoPage()),
      _ => GalleryPage(controller: _scrollController),
    };
    ThemeData theme(Brightness b) => ThemeData(
          brightness: b,
          scaffoldBackgroundColor: b == Brightness.dark ? const Color(0xFF121315) : const Color(0xFFFAFAFA),
          useMaterial3: true,
          // QUALITY=, SMOOTH=0..1 (captures): the theme's quality and corner smoothing.
          extensions: [
            GlassTheme(
              // The app adapts to the phone; a capture is drawn at full unless it says.
              quality: switch (_quality) {
                'low' => GlassQuality.low,
                'adaptive' => GlassQuality.adaptive,
                'full' => GlassQuality.full,
                _ => _capture.isEmpty ? GlassQuality.adaptive : GlassQuality.full,
              },
              optics: _smooth.isEmpty ? const GlassOptics() : GlassOptics(cornerSmoothing: double.parse(_smooth)),
            ),
          ],
        );
    return ValueListenableBuilder(
      valueListenable: appMode,
      builder: (context, mode, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        themeMode: mode,
        home: scene,
        // Around the navigator, so what opens in its overlay (a popup) is captured too.
        builder: _capture.isEmpty ? null : (context, child) => _Capture(child: child!),
      ),
    );
  }
}

/// Draws [child] for a fixed pixel ratio and captures it (see the options above).
class _Capture extends StatefulWidget {
  const _Capture({required this.child});
  final Widget child;

  @override
  State<_Capture> createState() => _CaptureState();
}

class _CaptureState extends State<_Capture> {
  final _key = GlobalKey();
  final double _dpr = double.parse(_captureDpr);

  @override
  void initState() {
    super.initState();
    _run();
  }

  final _timings = <FrameTiming>[];

  Future<void> _run() async {
    await GlassProgram.load();
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    if (GlassStats.enabled) {
      GlassStats.calls = GlassStats.reused = GlassStats.micros = 0;
      SchedulerBinding.instance.addTimingsCallback(_timings.addAll);
    }
    if (_scene == 'droplet') {
      DropletScene.go.value = true;
      await Future<void>.delayed(Duration(milliseconds: _captureAt));
    }
    if (_scroll.startsWith('anim:')) {
      // Mid-flight: the capture is taken while the list is still moving.
      unawaited(
        _scrollController.animateTo(
          double.parse(_scroll.substring(5)),
          duration: const Duration(milliseconds: _scrollMs),
          curve: Curves.linear,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 380));
    } else if (_scroll.isNotEmpty) {
      _scrollController.jumpTo(double.parse(_scroll));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;
    if (_hover.isNotEmpty || _hoverAt.isNotEmpty) {
      final box = _hover.isEmpty ? null : _findText(context, _hover)?.findRenderObject() as RenderBox?;
      final xy = _hoverAt.isEmpty ? null : _hoverAt.split(',').map(double.parse).toList();
      if (box != null || xy != null) {
        final at = xy != null ? Offset(xy[0], xy[1]) : box!.localToGlobal(box.size.center(Offset.zero));
        GestureBinding.instance.handlePointerEvent(PointerAddedEvent(position: at, kind: PointerDeviceKind.mouse));
        GestureBinding.instance.handlePointerEvent(PointerHoverEvent(position: at, kind: PointerDeviceKind.mouse));
        await Future<void>.delayed(const Duration(milliseconds: _hoverWait));
      }
    }
    if (!mounted) return;
    Future<void> press(String label, String pressAt, int letGo) async {
      if (label.isEmpty && pressAt.isEmpty) return;
      final found = label.isEmpty ? null : _findText(context, label);
      final box = found?.findRenderObject() as RenderBox?;
      final xy = pressAt.isEmpty ? null : pressAt.split(',').map(double.parse).toList();
      if (box != null || xy != null) {
        final at = xy != null ? Offset(xy[0], xy[1]) : box!.localToGlobal(box.size.center(Offset.zero));
        // As a mouse does it: it comes over the button (hover), then presses.
        GestureBinding.instance.handlePointerEvent(
          PointerAddedEvent(position: at, kind: PointerDeviceKind.mouse),
        );
        GestureBinding.instance.handlePointerEvent(
          PointerHoverEvent(position: at, kind: PointerDeviceKind.mouse),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
        GestureBinding.instance.handlePointerEvent(
          PointerDownEvent(
            position: at,
            pointer: 99,
            kind: PointerDeviceKind.mouse,
            buttons: kPrimaryMouseButton,
          ),
        );
        var now = at;
        if (_drag.isNotEmpty) {
          final d = _drag.split(',').map(double.parse).toList();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          // As a hand does it: in steps a frame apart.
          for (var i = 1; i <= 12; i++) {
            final next = at + Offset(d[0], d[1]) * (i / 12);
            GestureBinding.instance.handlePointerEvent(
              PointerMoveEvent(
                position: next,
                delta: next - now,
                pointer: 99,
                kind: PointerDeviceKind.mouse,
                buttons: kPrimaryMouseButton,
              ),
            );
            now = next;
            await Future<void>.delayed(const Duration(milliseconds: 16));
          }
          await Future<void>.delayed(Duration(milliseconds: _dragHold));
        } else {
          await Future<void>.delayed(const Duration(milliseconds: _pressHold));
        }
        if (letGo >= 0) {
          if (_frames >= 0) GlassStats.debugFrameDt = 1 / 60;
          GestureBinding.instance.handlePointerEvent(
            PointerUpEvent(
              position: now,
              pointer: 99,
              kind: PointerDeviceKind.mouse,
            ),
          );
          if (_frames >= 0) {
            for (var i = 0; i < _frames; i++) {
              SchedulerBinding.instance.scheduleFrame();
              await SchedulerBinding.instance.endOfFrame;
            }
          } else {
            await Future<void>.delayed(Duration(milliseconds: letGo));
          }
        }
      }
    }
    await press(_press, _pressAt, _letGo);
    if (!mounted) return;
    await press(_press2, '', _letGo2);
    if (_type.isNotEmpty) {
      final field = FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>();
      field?.userUpdateTextEditingValue(
        TextEditingValue(text: _type, selection: TextSelection.collapsed(offset: _type.length)),
        SelectionChangedCause.keyboard,
      );
      await Future<void>.delayed(const Duration(milliseconds: _typeAt));
    }
    if (GlassStats.enabled) {
      await Future<void>.delayed(const Duration(milliseconds: _statsMs));
      final n = _timings.length;
      double avg(Duration Function(FrameTiming) f) => n == 0
          ? 0
          : _timings.map((t) => f(t).inMicroseconds).reduce((a, b) => a + b) /
                n /
                1000;
      // A frame's whole span, vsync to the raster thread's end: on a phone the raster thread waits
      // on the GPU for the next swapchain image, so a GPU-bound frame shows here.
      final spans = [for (final t in _timings) t.totalSpan.inMicroseconds / 1000]..sort();
      final budget = 1000 / ui.PlatformDispatcher.instance.views.first.display.refreshRate;
      final late = spans.where((s) => s > budget).length;
      final line =
          'frames $n, build ${avg((t) => t.buildDuration).toStringAsFixed(2)} ms, '
          'raster ${avg((t) => t.rasterDuration).toStringAsFixed(2)} ms, '
          'span ${avg((t) => t.totalSpan).toStringAsFixed(2)} ms (p90 ${n == 0 ? 0 : spans[(n * 0.9).floor().clamp(0, n - 1)].toStringAsFixed(2)}), '
          '${n == 0 ? 0 : (100 * late / n).round()}% over ${budget.toStringAsFixed(1)} ms; glass: ${GlassStats.calls} calls, '
          '${GlassStats.reused} reused, ${(GlassStats.micros / (GlassStats.calls == 0 ? 1 : GlassStats.calls)).toStringAsFixed(1)} µs each, '
          '${(GlassStats.micros / (n == 0 ? 1 : n) / 1000).toStringAsFixed(3)} ms per frame';
      // Android sends stdout nowhere; print reaches logcat.
      Platform.isAndroid ? debugPrint('GLASS_STATS $line') : stdout.writeln(line);
      exit(0);
    }
    final boundary =
        _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    if (_shots.isNotEmpty) {
      // A series, timed from the moment the press was let go (LET_GO of it already spent).
      final clock = Stopwatch()..start();
      final base = _capture.replaceAll('.png', '');
      for (final ms in _shots.split(',').map(int.parse)) {
        final wait = ms - math.max(0, _letGo) - clock.elapsedMilliseconds;
        if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait.toInt()));
        final at = clock.elapsedMilliseconds + math.max(0, _letGo);
        final shot = await boundary.toImage(pixelRatio: _dpr);
        final png = await shot.toByteData(format: ui.ImageByteFormat.png);
        final file = File('${Directory.systemTemp.path}/$base-$ms.png');
        await file.writeAsBytes(png!.buffer.asUint8List());
        stdout.writeln('shot ${file.path} at $at');
      }
      exit(0);
    }
    final image = await boundary.toImage(pixelRatio: _dpr);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final out = File('${Directory.systemTemp.path}/$_capture');
    await out.writeAsBytes(bytes!.buffer.asUint8List());
    stdout.writeln(
      'captured ${out.path} (${image.width}x${image.height}), shader: ${GlassProgram.program != null}',
    );
    exit(0);
  }

  Element? _findText(BuildContext context, String text) {
    Element? found;
    void visit(Element e) {
      if (found != null) return;
      final w = e.widget;
      if (w is Text && w.data == text) {
        found = e;
        return;
      }
      e.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  @override
  Widget build(BuildContext context) {
    // The glass is drawn for the capture's pixel ratio, not the screen's.
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        devicePixelRatio: _dpr,
        disableAnimations: const bool.fromEnvironment('STILL') ? true : null,
      ),
      child: RepaintBoundary(key: _key, child: widget.child),
    );
  }
}

class DemoPage extends StatelessWidget {
  const DemoPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Liquid Glass — phase 0',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 28),
            _Row(
              prop: 'material',
              children: [
                GlassButton(
                  size: GlassButtonSize.lg,
                  onPressed: () {},
                  child: const Text('Clear'),
                ),
                GlassButton(
                  size: GlassButtonSize.lg,
                  material: GlassMaterial.tinted,
                  color: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  onPressed: () {},
                  child: const Text('Save'),
                ),
                GlassButton(
                  size: GlassButtonSize.lg,
                  material: GlassMaterial.tinted,
                  color: const Color(0xFFE11D48),
                  foregroundColor: Colors.white,
                  onPressed: () {},
                  child: const Text('Delete'),
                ),
              ],
            ),
            const SizedBox(height: 36),
            _Row(
              prop: 'tint',
              children: [
                for (final t in [0.0, 0.25, 0.5, 0.75, 1.0])
                  Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF6B35),
                          shape: BoxShape.circle,
                        ),
                      ),
                      GlassButton(tint: t, onPressed: () {}, child: Text('$t')),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 36),
            _Row(
              prop: 'size',
              children: [
                for (final s in GlassButtonSize.values)
                  GlassButton(
                    size: s,
                    onPressed: () {},
                    icon: const Icon(Icons.arrow_forward),
                    child: Text(s.name),
                  ),
              ],
            ),
            const SizedBox(height: 36),
            const Text(
              'Over a picture',
              style: TextStyle(fontSize: 13, color: Color(0xFF525252)),
            ),
            const SizedBox(height: 12),
            const _Picture(),
            const SizedBox(height: 36),
            const _DarkPanel(),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.prop, required this.children});
  final String prop;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 90,
          child: Text(
            prop,
            style: const TextStyle(
              fontFamily: 'Menlo',
              fontSize: 12,
              color: Color(0xFF525252),
            ),
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        ),
      ],
    );
  }
}

/// Something with edges and colour behind the glass, so the bend shows.
class _Picture extends StatelessWidget {
  const _Picture();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: 260,
        width: 720,
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xFF0EA5E9),
                      Color(0xFF8B5CF6),
                      Color(0xFFF97316),
                    ],
                  ),
                ),
              ),
            ),
            // Stripes and text: straight lines show refraction best.
            for (var i = 0; i < 18; i++)
              Positioned(
                left: i * 42.0,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 14,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
              ),
            const Positioned(
              left: 24,
              top: 20,
              child: Text(
                'Glass that bends the page.',
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            const Positioned(
              left: 30,
              top: 80,
              child: Icon(
                Icons.wb_sunny_rounded,
                size: 120,
                color: Color(0xFFFDE047),
              ),
            ),
            Positioned(
              left: 60,
              top: 120,
              child: Row(
                spacing: 14,
                children: [
                  GlassButton(
                    size: GlassButtonSize.xl,
                    onPressed: () {},
                    child: const Text('Over stripes'),
                  ),
                  GlassButton(
                    size: GlassButtonSize.lg,
                    tint: 0,
                    onPressed: () {},
                    child: const Text('Clear 0'),
                  ),
                  GlassButton(
                    size: GlassButtonSize.lg,
                    borderRadius: BorderRadius.circular(12),
                    tint: 0.2,
                    onPressed: () {},
                    icon: const Icon(Icons.add),
                    child: const Text('Corners'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DarkPanel extends StatelessWidget {
  const _DarkPanel();

  @override
  Widget build(BuildContext context) {
    const dark = Color(0xFF0A0A0A);
    return GlassScope(
      surface: dark,
      child: Container(
        width: 720,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: dark,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            GlassButton(
              size: GlassButtonSize.lg,
              onPressed: () {},
              child: const Text('Dark page'),
            ),
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFF22C55E),
                shape: BoxShape.circle,
              ),
            ),
            GlassButton(
              size: GlassButtonSize.lg,
              onPressed: () {},
              child: const Text('Beside green'),
            ),
            GlassButton(
              size: GlassButtonSize.lg,
              material: GlassMaterial.tinted,
              color: Colors.white,
              onPressed: () {},
              child: const Text('White'),
            ),
          ],
        ),
      ),
    );
  }
}
