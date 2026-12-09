import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// A page's glass painted from a still picture of its [background] rather than run over the
/// screen behind it.
///
/// Glass run over the screen (a backdrop filter) costs a pass of its own on the GPU: the frame so
/// far is set aside, read, and drawn on again. A page of cards and buttons is dozens of passes, and
/// on a phone the passes alone outrun a 120 Hz frame. A card on a page has nothing behind it but
/// the page's background, and that holds still: this takes a picture of it (again only when it
/// repaints) and has the glass in [child] painted from it, as ordinary drawing, with no pass.
/// The glass looks the same, but it does not bend what moves beneath it; it should not have any.
///
/// Glass that floats over the page's content (a top bar, a dock, a drawer, a menu) must read what
/// is under it: put it in a [GlassLive]. The package's own floating glass (its dock, app bar,
/// dialogs, sheets, toasts, menus and popups) does so already. Glass in a route shown over the
/// page (a dialog) is not under [child] and stays live.
class GlassPaintedBackground extends StatefulWidget {
  const GlassPaintedBackground({super.key, required this.background, required this.child, this.enabled = true});

  /// What lies behind the glass: still, or seldom changing (each change is a new picture).
  final Widget background;

  /// The page, drawn over [background].
  final Widget child;

  /// Whether the glass in [child] is painted; otherwise it is run over the screen as ever.
  final bool enabled;

  @override
  State<GlassPaintedBackground> createState() => _GlassPaintedBackgroundState();
}

class _GlassPaintedBackgroundState extends State<GlassPaintedBackground> {
  final _picture = GlassBackgroundPicture._();

  @override
  void dispose() {
    _picture._dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _Capture(picture: _picture, child: widget.background),
        _PaintedScope(picture: widget.enabled ? _picture : null, child: widget.child),
      ],
    );
  }
}

/// Glass in [child] is run over the screen behind it, inside a [GlassPaintedBackground]: for glass
/// that floats over the page's content.
class GlassLive extends StatelessWidget {
  const GlassLive({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => _PaintedScope(picture: null, child: child);
}

/// The picture glass at [context] is painted from, or null where glass is run over the screen.
GlassBackgroundPicture? glassPictureOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_PaintedScope>()?.picture;

class _PaintedScope extends InheritedWidget {
  const _PaintedScope({required this.picture, required super.child});

  final GlassBackgroundPicture? picture;

  @override
  bool updateShouldNotify(_PaintedScope oldWidget) => !identical(picture, oldWidget.picture);
}

/// The picture of a [GlassPaintedBackground]'s background: physical px, taken after each frame it
/// was painted in. Glass listens, to be drawn again when a new one is taken.
class GlassBackgroundPicture extends ChangeNotifier {
  GlassBackgroundPicture._();

  _RenderCapture? _box;
  ui.Image? _image;
  final Map<double, ui.Image> _blurred = {};

  /// The picture, or null until the first is taken.
  ui.Image? get image => _image;

  /// Its top-left on screen now, physical px (it moves with its page, a route sliding in).
  ui.Offset get origin {
    final box = _box;
    if (box == null || !box.attached) return ui.Offset.zero;
    final m = box.getTransformTo(null).storage;
    return ui.Offset(m[12], m[13]) * box._dpr;
  }

  /// The picture blurred by [sigma] (physical px), for frosted glass: made once per picture.
  ui.Image? blurred(double sigma) {
    final image = _image;
    if (image == null || sigma <= 0) return image;
    return _blurred.putIfAbsent(sigma, () {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawImage(image, ui.Offset.zero, ui.Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: ui.TileMode.clamp));
      final picture = recorder.endRecording();
      final out = picture.toImageSync(image.width, image.height);
      picture.dispose();
      return out;
    });
  }

  void _take(ui.Image image) {
    _clear();
    _image = image;
    notifyListeners();
  }

  void _clear() {
    _image?.dispose();
    _image = null;
    for (final b in _blurred.values) {
      b.dispose();
    }
    _blurred.clear();
  }

  void _dispose() {
    _clear();
    _box = null;
    dispose();
  }
}

class _Capture extends SingleChildRenderObjectWidget {
  const _Capture({required this.picture, super.child});

  final GlassBackgroundPicture picture;

  @override
  _RenderCapture createRenderObject(BuildContext context) => _RenderCapture(picture, MediaQuery.devicePixelRatioOf(context));

  @override
  void updateRenderObject(BuildContext context, _RenderCapture renderObject) {
    renderObject
      ..picture = picture
      ..dpr = MediaQuery.devicePixelRatioOf(context);
  }
}

/// A repaint boundary that takes a picture of what it painted, after the frame it painted in.
class _RenderCapture extends RenderProxyBox {
  _RenderCapture(this._picture, this._dpr) {
    _picture._box = this;
  }

  GlassBackgroundPicture _picture;
  set picture(GlassBackgroundPicture value) {
    if (identical(value, _picture)) return;
    _picture = value.._box = this;
    markNeedsPaint();
  }

  double _dpr;
  set dpr(double value) {
    if (value == _dpr) return;
    _dpr = value;
    markNeedsPaint();
  }

  bool _pending = false;

  @override
  bool get isRepaintBoundary => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (_pending) return;
    _pending = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      final layer = this.layer;
      if (!attached || layer is! OffsetLayer || size.isEmpty) return;
      _picture._take(layer.toImageSync(Offset.zero & size, pixelRatio: _dpr));
    });
  }
}
