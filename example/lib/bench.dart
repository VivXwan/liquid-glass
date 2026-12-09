import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// What a frame of glass costs, case by case: an animated background under glass laid out in
/// different ways, each case held a few seconds and its frame times printed.
///   flutter build macos --profile -t lib/bench.dart, then run the app (a profile build: debug
///   frame times say nothing). BENCH_SECONDS=n holds each case n seconds (default 4).
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await GlassProgram.load();
  runApp(const _Bench());
}

const _hold = int.fromEnvironment('BENCH_SECONDS', defaultValue: 4);

/// BENCH_ONLY=1,3,4: only these cases (their indices in [_cases]).
const _only = String.fromEnvironment('BENCH_ONLY');

/// How the glass of a case is laid out over the area it covers.
enum _Layout { none, grid, scroll, list }

/// What each piece of glass is.
enum _Kind { glass, noop, blur }

class _Case {
  const _Case(this.name, this.layout,
      {this.n = 1, this.kind = _Kind.glass, this.area = 1, this.grouped = false, this.optics, this.low = false, this.blur = 3});
  final String name;
  final _Layout layout;
  final int n;
  final _Kind kind;
  final double area; // of the covered area: 1 the whole, 0.25 a quarter
  final bool grouped;
  final GlassOptics? optics;
  final bool low;
  final double blur;
}

const _cases = [
  _Case('background only', _Layout.none),
  _Case('glass  1 card, full area', _Layout.grid),
  _Case('glass  1 card, quarter area', _Layout.grid, area: 0.25),
  _Case('glass  4 cards, full area', _Layout.grid, n: 4),
  _Case('glass 12 cards, full area', _Layout.grid, n: 12),
  _Case('glass 12 cards, grouped', _Layout.grid, n: 12, grouped: true),
  _Case('noop  12 filters, full area', _Layout.grid, n: 12, kind: _Kind.noop),
  _Case('blur  12 filters, full area', _Layout.grid, n: 12, kind: _Kind.blur),
  _Case('glass 24 cards in a Column, 4 on screen', _Layout.scroll, n: 24),
  _Case('glass 24 cards in a ListView, 4 on screen', _Layout.list, n: 24),
  _Case('noop  24 filters in a Column, 4 on screen', _Layout.scroll, n: 24, kind: _Kind.noop),
  _Case('glass  4 cards, low quality', _Layout.grid, n: 4, low: true),
  _Case('glass  4 cards, no frost (blur 0)', _Layout.grid, n: 4, blur: 0),
  _Case('glass  4 cards, no mirror', _Layout.grid, n: 4, optics: GlassOptics(mirror: 0)),
  _Case('glass  4 cards, no dispersion', _Layout.grid, n: 4, optics: GlassOptics(dispersion: 0)),
  _Case('glass  4 cards, no corner smoothing', _Layout.grid, n: 4, optics: GlassOptics(cornerSmoothing: 0)),
  _Case('glass  4 cards, full area (again)', _Layout.grid, n: 4),
  _Case('glass 12 cards, tenth area', _Layout.grid, n: 12, area: 0.1),
  _Case('glass  4 cards, no mirror, no frost', _Layout.grid, n: 4, blur: 0, optics: GlassOptics(mirror: 0)),
];

class _Bench extends StatefulWidget {
  const _Bench();
  @override
  State<_Bench> createState() => _BenchState();
}

class _BenchState extends State<_Bench> with SingleTickerProviderStateMixin {
  final _t = ValueNotifier<double>(0);
  late final _ticker = createTicker((now) => _t.value = now.inMicroseconds / 1e6);
  var _index = 0;
  final _raster = <double>[], _build = <double>[];
  var _frames = 0, _seen = 0;
  var _measuring = false;
  final _clock = Stopwatch();

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_timings);
    _ticker.start();
    _run();
  }

  void _timings(List<ui.FrameTiming> list) {
    _seen += list.length;
    if (!_measuring) return;
    for (final t in list) {
      _raster.add(t.rasterDuration.inMicroseconds / 1000);
      _build.add(t.buildDuration.inMicroseconds / 1000);
    }
    _frames += list.length;
  }

  Future<void> _run() async {
    // A window macOS does not show (behind others, on another Space) is not drawn: wait until it is,
    // then give a moment to resize it.
    stdout.writeln('[bench] waiting for the window to be on screen');
    while (true) {
      final before = _seen;
      await Future<void>.delayed(const Duration(seconds: 1));
      if (_seen - before >= 40) break;
    }
    stdout.writeln('[bench] on screen: starting in 6 s');
    await Future<void>.delayed(const Duration(seconds: 6));
    final size = WidgetsBinding.instance.platformDispatcher.views.first;
    stdout.writeln('[bench] window ${(size.physicalSize.width).round()}x${(size.physicalSize.height).round()} px, dpr ${size.devicePixelRatio}');
    final only = _only.isEmpty ? null : _only.split(',').map(int.parse).toSet();
    for (var i = 0; i < _cases.length; i++) {
      if (only != null && !only.contains(i)) continue;
      setState(() => _index = i);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      _raster.clear();
      _build.clear();
      _frames = 0;
      _measuring = true;
      stdout.writeln('[bench] start ${DateTime.now().microsecondsSinceEpoch} $i');
      _clock
        ..reset()
        ..start();
      await Future<void>.delayed(const Duration(seconds: _hold));
      _measuring = false;
      stdout.writeln('[bench] end ${DateTime.now().microsecondsSinceEpoch} $i');
      final secs = _clock.elapsedMicroseconds / 1e6;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      _raster.sort();
      _build.sort();
      double at(List<double> l, double q) => l.isEmpty ? 0 : l[math.min(l.length - 1, (l.length * q).floor())];
      stdout.writeln(
        '[bench] ${_cases[i].name.padRight(44)} ${(_frames / secs).toStringAsFixed(0).padLeft(3)} fps · '
        'raster median ${at(_raster, 0.5).toStringAsFixed(1)} p90 ${at(_raster, 0.9).toStringAsFixed(1)} ms · '
        'build median ${at(_build, 0.5).toStringAsFixed(1)} ms',
      );
    }
    stdout.writeln('[bench] done');
    exit(0);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _cases[_index];
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(extensions: [GlassTheme(quality: c.low ? GlassQuality.low : GlassQuality.full)]),
      home: GlassScope(
        surface: const Color(0xFFECECEE),
        child: Material(
          color: const Color(0xFFECECEE),
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(child: CustomPaint(painter: _Stripes(_t))),
              Padding(padding: const EdgeInsets.all(32), child: KeyedSubtree(key: ValueKey(_index), child: _glassFor(c))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _piece(_Case c) {
    final r = BorderRadius.circular(28);
    return switch (c.kind) {
      _Kind.glass => GlassCard(shadows: const [], borderRadius: r, optics: c.optics, blur: c.blur, child: const SizedBox.expand()),
      _Kind.noop => ClipRRect(
          borderRadius: r,
          child: BackdropFilter(filter: ui.ImageFilter.matrix(Matrix4.identity().storage), child: const ColoredBox(color: Color(0x22FFFFFF))),
        ),
      _Kind.blur => ClipRRect(
          borderRadius: r,
          child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12), child: const ColoredBox(color: Color(0x22FFFFFF))),
        ),
    };
  }

  Widget _glassFor(_Case c) {
    switch (c.layout) {
      case _Layout.none:
        return const SizedBox.shrink();
      case _Layout.grid:
        final cols = c.n == 1 ? 1 : (c.n == 4 ? 2 : 3);
        final rows = (c.n / cols).ceil();
        Widget grid = Column(
          children: [
            for (var r = 0; r < rows; r++)
              Expanded(
                child: Row(
                  children: [
                    for (var k = 0; k < cols; k++)
                      Expanded(child: Padding(padding: const EdgeInsets.all(6), child: _piece(c))),
                  ],
                ),
              ),
          ],
        );
        if (c.grouped) grid = GlassBackdropGroup(child: grid);
        final side = math.sqrt(c.area);
        return Center(child: FractionallySizedBox(widthFactor: side, heightFactor: side, child: grid));
      case _Layout.scroll:
      case _Layout.list:
        return LayoutBuilder(
          builder: (context, box) {
            final h = box.maxHeight / 4;
            Widget item(int i) => SizedBox(height: h, child: Padding(padding: const EdgeInsets.all(6), child: _piece(c)));
            return c.layout == _Layout.scroll
                ? SingleChildScrollView(child: Column(children: [for (var i = 0; i < c.n; i++) item(i)]))
                : ListView.builder(itemCount: c.n, itemBuilder: (_, i) => item(i));
          },
        );
    }
  }
}

/// Diagonal stripes of colour sliding by: something behind the glass that changes every frame.
class _Stripes extends CustomPainter {
  _Stripes(this.t) : super(repaint: t);
  final ValueNotifier<double> t;
  static const _colours = [Color(0xFFFF375F), Color(0xFFFFD60A), Color(0xFF30D158), Color(0xFFBF5AF2), Color(0xFF0A84FF)];

  @override
  void paint(Canvas canvas, Size size) {
    const w = 60.0;
    final shift = (t.value * 80) % (w * 2 * _colours.length);
    final paint = Paint();
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.4);
    final span = size.longestSide * 1.5;
    var k = 0;
    for (var x = -span - w * 2 * _colours.length + shift; x < span; x += w * 2, k++) {
      paint.color = _colours[k % _colours.length];
      canvas.drawRect(Rect.fromLTWH(x, -span, w, span * 2), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Stripes old) => false;
}
