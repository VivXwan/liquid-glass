import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import 'glass_group.dart';
import 'glass_theme.dart';

/// Shared state for the glass below it: where the pointer is (the rim light leans towards it)
/// and the colour of the surface the glass sits on.
///
/// The original reads the surface colour from the page under each glass; Flutter cannot, so a
/// [GlassScope] says it. Put one at the top of the app, and another inside any panel of a
/// different colour. The top scope is also a [GlassGroup]: the glass in it melts into its
/// neighbours and mirrors them.
class GlassScope extends StatefulWidget {
  const GlassScope({super.key, this.surface, this.reduceTransparency, required this.child});

  /// The colour the glass below sits on. Left out: the [GlassTheme]'s surface, or the theme's
  /// scaffold background.
  final Color? surface;

  /// Draw the glass below plainly, as the original does where it cannot draw glass: a frosted
  /// or filled shape that does not swell, bend or move. Flutter is not told of the system's
  /// "reduce transparency", so an app that knows it passes it here. Left out: as the scope
  /// above, or the system's high contrast at the top.
  final bool? reduceTransparency;
  final Widget child;

  /// The nearest scope's state, or null outside any scope.
  static GlassScopeData? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GlassScopeMarker>()?.data;

  /// Whether the glass at [context] is drawn plainly (see [reduceTransparency]).
  static bool plainOf(BuildContext context) =>
      maybeOf(context)?.plain ?? GlassTheme.of(context).reduceTransparency ?? MediaQuery.maybeHighContrastOf(context) ?? false;

  /// The surface colour the glass at [context] sits on.
  static Color surfaceOf(BuildContext context) =>
      maybeOf(context)?.surface ?? GlassTheme.of(context).surface ?? Theme.of(context).scaffoldBackgroundColor;

  @override
  State<GlassScope> createState() => _GlassScopeState();
}

class GlassScopeData {
  GlassScopeData({required this.surface, required this.pointer, this.plain = false});
  final Color surface;

  /// The glass is drawn plainly (see [GlassScope.reduceTransparency]).
  final bool plain;

  /// The pointer in global logical px while it is over the app (a mouse or a stylus hovering);
  /// null when there is none.
  final ValueNotifier<Offset?> pointer;
}

class _GlassScopeState extends State<GlassScope> {
  final ValueNotifier<Offset?> _pointer = ValueNotifier<Offset?>(null);
  GlassScopeData? _parent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _parent = context.dependOnInheritedWidgetOfExactType<_GlassScopeMarker>()?.data;
  }

  @override
  void dispose() {
    _pointer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = GlassTheme.of(context);
    final surface = widget.surface ?? _parent?.surface ?? theme.surface ?? Theme.of(context).scaffoldBackgroundColor;
    final plain = widget.reduceTransparency ?? _parent?.plain ?? theme.reduceTransparency ?? MediaQuery.maybeHighContrastOf(context) ?? false;
    // A nested scope only changes the surface; the pointer is tracked once, at the top.
    if (_parent != null) {
      return _GlassScopeMarker(
        data: GlassScopeData(surface: surface, pointer: _parent!.pointer, plain: plain),
        child: widget.child,
      );
    }
    return _GlassScopeMarker(
      data: GlassScopeData(surface: surface, pointer: _pointer, plain: plain),
      child: MouseRegion(
        opaque: false,
        hitTestBehavior: HitTestBehavior.translucent,
        onHover: (e) => _pointer.value = e.position,
        onExit: (_) => _pointer.value = null,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerMove: (e) => _pointer.value = e.kind == PointerDeviceKind.touch ? null : e.position,
          child: GlassGroup(child: widget.child),
        ),
      ),
    );
  }
}

class _GlassScopeMarker extends InheritedWidget {
  const _GlassScopeMarker({required this.data, required super.child});
  final GlassScopeData data;

  @override
  bool updateShouldNotify(_GlassScopeMarker oldWidget) =>
      oldWidget.data.surface != data.surface || oldWidget.data.pointer != data.pointer || oldWidget.data.plain != data.plain;
}
