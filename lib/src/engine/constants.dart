import 'spring.dart';

// The look and the motion of Liquid Glass UI, as its engine sets them
// (https://github.com/bilalgursen/liquid-glass, engine.ts and glass-layer.tsx, MIT).
// These values are the look: change them only to match the original.

/// A damped spring's constants: `omega` is its speed (rad/s), `zeta` its damping ratio.
class SpringSpec {
  const SpringSpec(this.omega, this.zeta);
  final double omega;
  final double zeta;
}

/// Every spring the kit uses (engine.ts `SPRINGS`).
abstract final class Springs {
  static const press = SpringSpec(16, 0.6);
  static const hoverX = SpringSpec(17, 0.42);
  static const hoverY = SpringSpec(12, 0.34);
  static const dropletOut = SpringSpec(5, 0.72);
  static const dropletIn = SpringSpec(13, 0.7);
  static const budBody = SpringSpec(9, 0.6);
  static const budOut = SpringSpec(10.8, 0.75);
  static const budIn = SpringSpec(31.46, 1);
  static const slide = SpringSpec(14, 0.75);
  static const drag = SpringSpec(40, 0.999);
}

/// The shading is designed for a lens this many units tall (engine.ts `DESIGN_HEIGHT`).
const double designHeight = 120;

/// How a button swells (glass-layer.tsx).
abstract final class Swell {
  static const pressScale = 1.08;
  static const hoverScale = 1.04;
  static const hoverGrow = 0.08;
  static const maxGrowPx = 6.0;
}

/// The light a press lets into a button (engine.ts `GLOW`, and `GLOW_SMALL` for small ones).
///
/// A choice pressed inside a surface (an option, a menu item, a [GlassChoice]) lights that
/// surface around itself with the `select` values: this much of a press, a wide soft light
/// measured in the choice's own height (`selectReach` at first, `selectSpread` more as it fades),
/// gone once the surface is `selectLeave` of the way back in. The press that opens a surface grows
/// with it until it covers it whole (`cover` × its diagonal), lets go once it is `coverUntil`
/// open and fades at `coverFadeSpeed`. `halo`: how much of the light spills past an open
/// surface's edge.
class GlowTune {
  const GlowTune({
    this.amount = 3.55,
    this.stack = 3,
    this.select = 0.45,
    this.selectReach = 1.6,
    this.selectSpread = 1.2,
    this.selectLeave = 0.5,
    this.reach = 1.65,
    this.spread = 3,
    this.hold = 0.2,
    this.riseSpeed = 60,
    this.fadeSpeed = 5.5,
    this.spreadSpeed = 5,
    this.cover = 0.9,
    this.coverUntil = 0.1,
    this.coverFadeSpeed = 10,
    this.halo = 0.35,
  });
  final double amount, stack, select, selectReach, selectSpread, selectLeave, reach, spread, hold;
  final double riseSpeed, fadeSpeed, spreadSpeed, cover, coverUntil, coverFadeSpeed, halo;

  static const regular = GlowTune();
  static const small = GlowTune(reach: 0.7, spread: 0.7, riseSpeed: 24, coverUntil: 0.5);

  /// A morphing popup's control (engine.ts `MORPH_GLOW`, `MORPH_GLOW_SMALL`): presses stack higher
  /// and hold longer.
  static const morph = GlowTune(stack: 3.5, hold: 0.5);
  static const morphSmall = GlowTune(reach: 0.7, spread: 0.7, riseSpeed: 24, coverUntil: 0.5, stack: 3.5, hold: 0.5);

  /// Between [a] and [b], [t] of the way (0–1).
  static GlowTune between(GlowTune a, GlowTune b, double t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    double l(double Function(GlowTune) f) => f(a) + (f(b) - f(a)) * t;
    return GlowTune(
      amount: l((t) => t.amount),
      stack: l((t) => t.stack),
      select: l((t) => t.select),
      selectReach: l((t) => t.selectReach),
      selectSpread: l((t) => t.selectSpread),
      selectLeave: l((t) => t.selectLeave),
      reach: l((t) => t.reach),
      spread: l((t) => t.spread),
      hold: l((t) => t.hold),
      riseSpeed: l((t) => t.riseSpeed),
      fadeSpeed: l((t) => t.fadeSpeed),
      spreadSpeed: l((t) => t.spreadSpeed),
      cover: l((t) => t.cover),
      coverUntil: l((t) => t.coverUntil),
      coverFadeSpeed: l((t) => t.coverFadeSpeed),
      halo: l((t) => t.halo),
    );
  }

  /// Between the two sets, `small` of the way (0–1).
  static GlowTune mixed(double small) {
    if (small <= 0) return regular;
    if (small >= 1) return GlowTune.small;
    double l(double Function(GlowTune) f) => f(regular) + (f(GlowTune.small) - f(regular)) * small;
    return GlowTune(
      amount: l((t) => t.amount),
      stack: l((t) => t.stack),
      select: l((t) => t.select),
      selectReach: l((t) => t.selectReach),
      selectSpread: l((t) => t.selectSpread),
      selectLeave: l((t) => t.selectLeave),
      reach: l((t) => t.reach),
      spread: l((t) => t.spread),
      hold: l((t) => t.hold),
      riseSpeed: l((t) => t.riseSpeed),
      fadeSpeed: l((t) => t.fadeSpeed),
      spreadSpeed: l((t) => t.spreadSpeed),
      cover: l((t) => t.cover),
      coverUntil: l((t) => t.coverUntil),
      coverFadeSpeed: l((t) => t.coverFadeSpeed),
      halo: l((t) => t.halo),
    );
  }
}

/// White laid over glass under a press (engine.ts `LIGHT`).
abstract final class PressLight {
  static const strength = 0.3;
  static const strengthDark = 0.16;
  static const press = 1.0;
  static const size = 0.9;
  static const sizeMin = 36.0;
  static const sizeMax = 180.0;
  static const rise = 0.24;
  static const riseBounce = 0.2;
  static const fade = 0.42;
}

/// What the rim of clear glass mirrors of the page around it (engine.ts `MIRROR`).
abstract final class Mirror {
  static const line = 1.0;
  static const band = 0.7;
  static const depth = 0.58;
  static const fall = 1.0;
  static const soft = 1.0;
  static const gain = 1.8;
  static const dim = 0.65;
  static const under = 0.08;
  static const underFull = 0.24;
  static const reach = 0.55;
  static const reachMin = 24.0;
  static const reachMax = 96.0;
  static const near = 0.25;
  static const mid = 0.35;
  static const far = 0.4;
  static const bounce = 0.6;
  static const tint = 1.0;
}

/// Two buttons that come near each other melt into one body, as two drops of liquid do
/// (engine.ts `COHESION`). Within reach the sides that face each other lean out, nearer still a
/// bridge forms, and it thins and lets go as they part. Only buttons melt; a card, a menu or a lens
/// never does, and a button never melts into glass it sits inside.
abstract final class Cohesion {
  static const on = true;

  /// How soft the bridge is: `reach ×` the shorter glass's height, between [reachMin] and
  /// [reachMax] px. Two glasses begin to melt once the gap between them is under this, and join
  /// into one once it is under half of it.
  static const reach = 1.2;
  static const reachMin = 2.0;
  static const reachMax = 6.0;

  /// How much of the light of a press on one runs on into a glass it has melted into.
  static const light = 0.07;

  /// That light is down to a third this far from where the two meet (× that glass's half height).
  static const lightFade = 1.0;

  /// The bridge's softness between glass of this height (px) and glass as tall or taller; 0 while off.
  static double softness(double height) => !on
      ? 0
      : (height * reach).clamp(reachMin, reachMax < reachMin ? reachMin : reachMax).toDouble();

  /// The bridge between two glasses `gap` px apart, the shorter `height` px tall: how soft it is
  /// (px) and how joined the two are for the light of a press (0–[light]). Null: they do not melt.
  /// It eases in as they near each other, none at the softness apart and all of it at half that;
  /// they are joined from the moment it forms, fully once it has some body.
  static ({double k, double join})? bridge(double gap, double height) {
    final soft = softness(height);
    if (soft <= 0 || gap >= soft) return null;
    final k = soft * (1 - smooth(0.5, 1, gap / soft));
    if (k <= 0.05) return null;
    return (k: k, join: (1 - smooth(soft / 4, soft / 2, gap)) * clamp01(light));
  }
}

/// A row of droplets budding off a body's end as one chain (engine.ts `BUD`): the body pulls
/// back, and its end leaves the first droplet behind where that one belongs; the others come out
/// of the first one's far side as one small string, and grow as they spread to their places.
abstract final class Bud {
  /// The body has pulled back this long (s) before the first droplet shows; the others follow
  /// `lead` later, each `stagger` after the one before.
  static const wait = 0.117;
  static const lead = 0.05;
  static const stagger = 0.02;

  /// Where the others start from: this share of the way from the first droplet's place to their own.
  static const from = 0.5;

  /// A droplet's size as it comes out (× its own); full size this far along its way, each one
  /// after the first that much later.
  static const seed = 0.35;
  static const grown = 0.55;
  static const grownStep = 0.05;

  /// The furthest a droplet swings past its place (× its way there).
  static const overshoot = 0.06;

  /// The bridge between a droplet and what it buds from: its softness at most, × the height at rest.
  static const softness = 0.26;
}

/// A single droplet (glass-layer.tsx): its gap from the body, as a share of the height, and how far
/// in a droplet melting back is when the glass nods (0–1 of the way out).
abstract final class Droplet {
  static const gap = 0.25;
  static const nodAt = 0.15;
}

/// Glass a held pointer pulls after itself (engine.ts `PULL`, after Glass HQ's liquid-glass 0.0.2,
/// MIT, https://github.com/Glass-HQ/liquid-glass): it follows a little way through a rubber band,
/// stretches along the pull and thins across it, then swings back like gel when let go. Buttons
/// only, the innermost one under the press.
abstract final class Pull {
  static const on = true;

  /// Glass whose longer side is at most this (px) is small: it follows the pointer from where it
  /// was pressed. Larger glass moves only once the pointer is past its edge, by how far past.
  static const smallUntil = 72.0;

  /// The furthest the pull moves small glass: `smallReach + smallReachPerPx ×` its longer side.
  static const smallReach = 4.0;
  static const smallReachPerPx = 0.15;

  /// The same for larger glass, `reachMax` at most.
  static const reach = 3.0;
  static const reachPerPx = 0.04;
  static const reachMax = 10.0;

  /// How fast the band stiffens (0.55 is a scroll view's).
  static const resistance = 0.55;

  /// Following takes `follow + followPerPx ×` the longer side seconds, without bounce.
  static const follow = 0.18;
  static const followPerPx = 5e-4;

  /// Let go: back to rest in about `release` seconds, overshooting like gel.
  static const release = 0.5;
  static const releaseBounce = 0.42;

  /// The stretch along one axis: `stretch ×` the pull ÷ the glass's size that way, plus
  /// `stretchPerSpeed ×` the pull's speed and `stretchPerDrift ×` the speed the glass's place moves
  /// at (px/s); `smallStretchMax` or `stretchMax` at most. Across, it thins by the square root.
  static const stretch = 0.5;
  static const stretchPerSpeed = 7e-5;
  static const stretchPerDrift = 5e-5;
  static const smallStretchMax = 0.2;
  static const stretchMax = 0.12;

  /// The drift speed is smoothed in at this rate while held, and dies out at `driftOut` (per second).
  static const driftIn = 12.0;
  static const driftOut = 10.0;
}

/// The gooey popup (engine.ts `GOOEY`): a surface that swells out of its control as one body of
/// glass, holds on by a neck that thins and snaps, and plays the same motion backwards to close.
/// These values are the look.
abstract final class Gooey {
  /// How heavy the two halves are: heavier glass is thrown less by a jolt and swings back slower.
  static const weight = 6.0;
  static const openSpeed = 11.0;
  static const openDamping = 1.0;

  /// Closing replays the opening backwards, at closeSpeed / openSpeed × its pace.
  static const closeSpeed = 26.0;

  /// The panel lets go of the control once it is this far open (0–1).
  static const detachAt = 0.1;
  static const snapSpeed = 5.6;

  /// The bridge's softness at full strength (px), and how far the panel leans back towards the control.
  static const neckSoftness = 50.0;
  static const neckPull = 11.0;

  /// The jolt when the neck snaps.
  static const kick = 6.0;
  static const recoilSpeed = 4.0;
  static const recoilDamping = 1.0;
  static const triggerJolt = 0.0;
  static const panelJolt = 0.0;
  static const triggerSag = 6.0;

  /// The list: how far open when the first item shows, the delay between items and each one's fade (s).
  static const itemsAt = 0.85;
  static const itemsGap = 0.06;
  static const itemsFade = 0.22;

  /// Small controls (an icon, about five letters): their own softness, its fade towards the far
  /// edge (and how far in it recovers, × the height) and the neck's least width (× the height).
  static const smallNeckSoftness = 14.0;
  static const smallEdgeFade = 1.0;
  static const smallEdgeReach = 0.5;
  static const smallNeck = 0.6;
  static const smallNeckWide = 1.2;
}

/// The morphing popup (engine.ts `MORPH`): the control becomes its surface. These values are the look.
abstract final class Morph {
  static const openSpeed = 30.0;
  static const openDamping = 1.0;
  static const crossSpeed = 16.0;
  static const crossDamping = 0.58;
  static const pinch = 0.0;
  static const calmSpeed = 12.0;
  static const closePace = 1.7;
  static const labelOut = 0.02;
  static const contentFade = 0.75;
  static const labelBlur = 0.0;
  static const contentBlur = 5.5;
  static const zoom = 1.0;
  static const gooey = 0.0;
  static const softness = 40.0;
  static const seed = 1.0;
  static const cornersFrom = 0.3;
  static const weight = 8.0;
  static const kick = 8.0;
  static const swingSpeed = 17.5;
  static const swingDamping = 0.6;
  static const throwPx = 80.0;
  static const openDelay = 0.1;
  static const drop = 60.0;
  static const dropDelay = 0.2;
  static const dropSpeed = 9.0;
  static const dropDamping = 1.0;
  static const closeDelay = 0.0;
  static const closeSoft = 1.0;
  static const closeSpeed = 14.0;
  static const closeFade = 0.12;
  static const closeGlowReach = 1.0;
  static const closeKick = 1.0;
  static const frostFrom = 0.0;
  static const frostTo = 0.05;
}

/// The growing popup (engine.ts `MENU`): the control's glass becomes its menu, on one spring.
/// Glass HQ's liquid-glass 0.0.2 (MIT). These values are the look.
abstract final class MenuGrow {
  /// The opening spring's period (s) and bounce; the closing one's.
  static const open = 0.94;
  static const openBounce = 0.18;
  static const close = 0.56;
  static const closeBounce = 0.1;

  /// The leading side goes as 1 − (1 − p)^lead, the other as p^follow.
  static const lead = 1.6;
  static const follow = 1.4;
  static const round = 0.34;
  static const roundFrom = 0.35;
  static const roundUntil = 0.8;
  static const labelFrom = 0.02;
  static const labelTo = 0.3;
  static const labelBlur = 3.0;
  static const contentFrom = 0.4;
  static const contentTo = 0.9;
  static const closeFade = 0.12;
  static const contentBlur = 6.0;
  static const frostFrom = 0.0;
  static const frostTo = 0.3;
}

/// The quick tempo's pace for popups (engine.ts `QUICK`): × the stretch's and the morph's pace,
/// and the growing menu's spring periods (s).
abstract final class QuickPace {
  static const stretchOpen = 2.12;
  static const stretchClose = 1.12;
  static const morphOpen = 3.4;
  static const morphClose = 2.08;
  static const menuOpen = 0.4;
  static const menuClose = 0.27;
}
