import 'package:flutter/widgets.dart';

import 'engine/glass_neighbours.dart';

/// The glass below it sees only each other: buttons in it melt into one another when they come
/// within reach (engine.ts `COHESION`), and the rim of clear glass mirrors the glass around it,
/// glass painted after it included.
///
/// The top [GlassScope] is a group already, so most apps need none. Give a part of the screen
/// its own when its glass should not melt into, or show in the rims of, the glass outside it:
/// a sheet over the page, say.
class GlassGroup extends SingleChildRenderObjectWidget {
  const GlassGroup({super.key, required super.child});

  @override
  RenderGlassGroup createRenderObject(BuildContext context) => RenderGlassGroup();
}
