import 'package:flutter/widgets.dart';

/// The glass under it reads one picture of what lies behind it, taken where the first of it is
/// drawn, instead of each glass taking its own (Impeller's shared backdrop: one copy of the
/// screen for them all, not one each). On a phone each copy is a full-screen read and write, so
/// a list of thirty glass cards takes one where it took thirty.
///
/// It is for glass that does not lie over other glass, nor over anything painted after the first
/// glass of the group: a list of cards over a page, the items of a bar. Each glass sees the page
/// as it was when the first was drawn, so text painted between two glass would be missing from
/// the later one's picture.
///
/// Only glass that can share does: a [GlassLayer] (cards, buttons) without a frost pass of its own,
/// not glass drawn over content of its own (a badge's running text, the tabs' travelling lens).
/// What sits on a glass lies over that glass and must see it, so it cannot share the page's
/// picture: every [GlassLayer] makes its content a group of its own, whose picture is taken with
/// that glass in it. The buttons and fields of a card share one read between them.
///
/// ```dart
/// GlassBackdropGroup(
///   child: ListView(children: [for (final s in sutras) GlassCard(child: Text(s))]),
/// )
/// ```
class GlassBackdropGroup extends StatefulWidget {
  const GlassBackdropGroup({super.key, required this.child});
  final Widget child;

  /// The shared backdrop's id for glass under [context], or null outside a group.
  static int? idOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_GroupScope>()?.id;

  @override
  State<GlassBackdropGroup> createState() => _GlassBackdropGroupState();
}

class _GlassBackdropGroupState extends State<GlassBackdropGroup> {
  // Ids of our own, far from those Flutter's BackdropKey gives out (they count up from 0).
  static int _next = 1 << 30;
  final int _id = _next++;

  @override
  Widget build(BuildContext context) => _GroupScope(id: _id, child: widget.child);
}

class _GroupScope extends InheritedWidget {
  const _GroupScope({required this.id, required super.child});
  final int id;

  @override
  bool updateShouldNotify(_GroupScope old) => old.id != id;
}
