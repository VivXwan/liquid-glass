import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'engine/render_glass.dart';
import 'glass_scope.dart';

/// Text that reads on any backdrop: each pixel of its letters is inked from what lies behind
/// it, dark over light and light over dark, taking a little of the backdrop's own colour (Apple's
/// vibrant labels). For text over glass and over pictures, whose backdrop changes under it.
///
/// The ink is [dark] and [light] (default: near-black and white), [vibrancy] how much of the
/// backdrop's colour they take (0–1), and [threshold] where one gives way to the other in the
/// backdrop's luminance. Where backdrop shaders cannot run (the web, Skia) and in tests, the
/// text is plain, inked for the [GlassScope]'s page.
///
/// ```dart
/// GlassVibrantText('Tat tvam asi', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700))
/// ```
class GlassVibrantText extends LeafRenderObjectWidget {
  const GlassVibrantText(
    this.text, {
    super.key,
    this.style,
    this.textAlign = TextAlign.start,
    this.maxLines,
    this.light = const Color(0xF2FFFFFF),
    this.dark = const Color(0xE6111111),
    this.vibrancy = 0.6,
    this.threshold = 0.55,
  });

  final String text;
  final TextStyle? style;
  final TextAlign textAlign;
  final int? maxLines;

  /// The ink over a dark backdrop and over a light one; their alpha is how strongly they cover it.
  final Color light, dark;
  final double vibrancy;
  final double threshold;

  /// The shader, once loaded (null where it cannot be).
  static ui.FragmentProgram? get program => _program;
  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram?>? _loading;

  /// Loads the shader (once); the text is plain until it has.
  static Future<ui.FragmentProgram?> load() {
    if (!ui.ImageFilter.isShaderFilterSupported) return SynchronousFuture(null);
    return _loading ??= ui.FragmentProgram.fromAsset('packages/liquid_glass_ui/shaders/vibrant.frag').then(
      (p) => _program = p,
      onError: (Object e) {
        debugPrint('[liquid_glass_ui] vibrant text shader failed to load: $e');
        return null;
      },
    );
  }

  TextStyle _style(BuildContext context) => DefaultTextStyle.of(context).style.merge(style);

  @override
  RenderGlassVibrantText createRenderObject(BuildContext context) => RenderGlassVibrantText(
        text: text,
        style: _style(context),
        textAlign: textAlign,
        maxLines: maxLines,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        dpr: MediaQuery.devicePixelRatioOf(context),
        light: light,
        dark: dark,
        vibrancy: vibrancy,
        threshold: threshold,
        page: GlassScope.surfaceOf(context),
      );

  @override
  void updateRenderObject(BuildContext context, RenderGlassVibrantText renderObject) {
    renderObject
      ..text = text
      ..style = _style(context)
      ..textAlign = textAlign
      ..maxLines = maxLines
      ..textDirection = Directionality.of(context)
      ..textScaler = MediaQuery.textScalerOf(context)
      ..dpr = MediaQuery.devicePixelRatioOf(context)
      ..light = light
      ..dark = dark
      ..vibrancy = vibrancy
      ..threshold = threshold
      ..page = GlassScope.surfaceOf(context);
  }
}

/// Lays out and paints [GlassVibrantText]: the glyphs drawn once into a mask, read by a backdrop
/// filter over the text's box that is worked out each frame where the box is on screen.
class RenderGlassVibrantText extends RenderBox {
  RenderGlassVibrantText({
    required this._text,
    required this._style,
    required TextAlign textAlign,
    required int? maxLines,
    required TextDirection textDirection,
    required TextScaler textScaler,
    required this._dpr,
    required this.light,
    required this.dark,
    required this.vibrancy,
    required this.threshold,
    required this._page,
  }) :
        _painter = TextPainter(textAlign: textAlign, maxLines: maxLines, textDirection: textDirection, textScaler: textScaler) {
    _setSpan();
    if (GlassVibrantText.program == null) {
      GlassVibrantText.load().then((_) {
        if (attached) markNeedsPaint();
      });
    }
  }

  final TextPainter _painter;
  String _text;
  TextStyle _style;
  double _dpr;
  Color _page;
  Color light, dark;
  double vibrancy, threshold;

  set text(String v) {
    if (v == _text) return;
    _text = v;
    _setSpan();
  }

  set style(TextStyle v) {
    if (v == _style) return;
    _style = v;
    _setSpan();
  }

  set textAlign(TextAlign v) => _relayoutIf(_painter.textAlign != v, () => _painter.textAlign = v);
  set maxLines(int? v) => _relayoutIf(_painter.maxLines != v, () => _painter.maxLines = v);
  set textDirection(TextDirection v) => _relayoutIf(_painter.textDirection != v, () => _painter.textDirection = v);
  set textScaler(TextScaler v) => _relayoutIf(_painter.textScaler != v, () => _painter.textScaler = v);

  set dpr(double v) {
    if (v == _dpr) return;
    _dpr = v;
    _dropMask();
    markNeedsPaint();
  }

  set page(Color v) {
    if (v == _page) return;
    _page = v;
    markNeedsPaint();
  }

  void _relayoutIf(bool changed, VoidCallback set) {
    if (!changed) return;
    set();
    _dropMask();
    markNeedsLayout();
  }

  void _setSpan() {
    _painter.text = TextSpan(text: _text, style: _style.copyWith(color: const Color(0xFFFFFFFF), foreground: null, background: null));
    _dropMask();
    markNeedsLayout();
    markNeedsSemanticsUpdate();
  }

  ui.Image? _mask;
  ui.FragmentShader? _shader;

  void _dropMask() {
    _mask?.dispose();
    _mask = null;
  }

  ui.Image _maskNow() {
    if (_mask != null) return _mask!;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_dpr);
    _painter.paint(canvas, Offset.zero);
    final picture = recorder.endRecording();
    final w = (size.width * _dpr).ceil().clamp(1, 16384), h = (size.height * _dpr).ceil().clamp(1, 16384);
    _mask = picture.toImageSync(w, h);
    picture.dispose();
    return _mask!;
  }

  @override
  void performLayout() {
    _painter.layout(minWidth: constraints.minWidth, maxWidth: constraints.maxWidth);
    size = constraints.constrain(_painter.size);
  }

  @override
  double computeMinIntrinsicWidth(double height) => (_painter..layout()).minIntrinsicWidth;
  @override
  double computeMaxIntrinsicWidth(double height) => (_painter..layout()).maxIntrinsicWidth;
  @override
  double computeMinIntrinsicHeight(double width) => (_painter..layout(maxWidth: width)).height;
  @override
  double computeMaxIntrinsicHeight(double width) => (_painter..layout(maxWidth: width)).height;
  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => _painter.computeDistanceToActualBaseline(baseline);

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = true
      ..label = _text
      ..textDirection = _painter.textDirection;
  }

  final _clip = LayerHandle<ClipRectLayer>();
  final _layer = LayerHandle<_VibrantLayer>();

  @override
  void paint(PaintingContext context, Offset offset) {
    final program = GlassVibrantText.program;
    if (program == null || size.isEmpty) {
      // Plain: inked for the page.
      final ink = ThemeData.estimateBrightnessForColor(_page) == Brightness.dark ? light : dark;
      final plain = TextPainter(
        text: TextSpan(text: _text, style: _style.copyWith(color: ink.withValues(alpha: 1), foreground: null)),
        textAlign: _painter.textAlign,
        maxLines: _painter.maxLines,
        textDirection: _painter.textDirection,
        textScaler: _painter.textScaler,
      )..layout(minWidth: constraints.minWidth, maxWidth: constraints.maxWidth);
      plain.paint(context.canvas, offset);
      plain.dispose();
      return;
    }
    _shader ??= program.fragmentShader();
    _clip.layer = context.pushClipRect(true, offset, Offset.zero & size, (context, offset) {
      final layer = _layer.layer ??= _VibrantLayer(this);
      context.pushLayer(layer, (_, _) {}, offset);
    }, oldLayer: _clip.layer);
  }

  /// The filter for this frame, where the box is on screen now.
  ui.ImageFilter _filterNow() {
    final shader = _shader!;
    final m = getTransformTo(null).storage;
    final pass = glassPassOrigin(_layer.layer!, glassScreenOf(this, _dpr, const ui.Size(1e6, 1e6)));
    final origin = Offset(m[12], m[13]) * _dpr;
    final scale = m[0] == 0 ? 1.0 : m[0];
    var i = 2;
    void put(double v) => shader.setFloat(i++, v);
    put(pass.dx);
    put(pass.dy);
    put(6 * _dpr);
    put(0);
    put(origin.dx);
    put(origin.dy);
    put(size.width * _dpr * scale);
    put(size.height * _dpr * scale);
    for (final c in [light, dark]) {
      put(c.r);
      put(c.g);
      put(c.b);
      put(c.a);
    }
    put(vibrancy.clamp(0, 1));
    put(threshold.clamp(0.05, 0.95));
    put(0.1);
    put(0);
    shader.setImageSampler(1, _maskNow());
    return ui.ImageFilter.shader(shader);
  }

  @override
  void dispose() {
    _layer.layer = null;
    _clip.layer = null;
    _dropMask();
    _shader?.dispose();
    _painter.dispose();
    super.dispose();
  }
}

/// A backdrop filter layer that asks its text for the filter each time the scene is built.
class _VibrantLayer extends ContainerLayer with GlassBackdropLayer {
  _VibrantLayer(this.text);
  final RenderGlassVibrantText text;

  @override
  String get glassKind => 'vibrant';

  @override
  bool get alwaysNeedsAddToScene => true;

  @override
  void addToScene(ui.SceneBuilder builder) {
    final filter = text.attached ? text._filterNow() : ui.ImageFilter.blur();
    engineLayer = builder.pushBackdropFilter(filter, oldLayer: engineLayer as ui.BackdropFilterEngineLayer?);
    addChildrenToScene(builder);
    builder.pop();
  }
}
