import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// The original's Card demo (src/docs/demos/glass-card-basic.tsx) as the site lays it out at a
/// 1100 × 900 viewport, under reduced motion (its rows of colour stand still): the stage,
/// 736 × 288, at the top-left, as tool/compare/card.mjs crops it. The radial bend is 6.5% of the
/// viewport, so the scene tells the glass the site's. With motion allowed the rows slide by, a
/// half (six pills) every 40 and 48 s, the second the other way, as on the site.
class CardScene extends StatefulWidget {
  const CardScene({super.key, this.dark});

  /// Left out: the app's light or dark mode.
  final bool? dark;

  @override
  State<CardScene> createState() => _CardSceneState();
}

class _CardSceneState extends State<CardScene> with SingleTickerProviderStateMixin {
  late final _ticker = createTicker((now) => _t.value = now.inMicroseconds / 1e6);
  final _t = ValueNotifier<double>(0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _ticker.stop();
      _t.value = 0;
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = (widget.dark ?? sceneDark(context)) ? const Color(0xFF121315) : const Color(0xFFECECEE);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(size: const Size(1100, 900)),
      child: GlassScope(
        surface: page,
        // PLAIN=true: the original's look where it cannot draw glass (card.mjs NOGL=1).
        reduceTransparency: const bool.fromEnvironment('PLAIN') ? true : null,
        child: Material(
          color: page,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 736,
              height: 288,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (r) => const LinearGradient(
                        colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
                        stops: [0, 0.1, 0.9, 1],
                      ).createShader(r),
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          maxWidth: double.infinity,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 90),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 12,
                              children: [ColourRow(t: _t, shift: 0, seconds: 40), ColourRow(t: _t, shift: 3, seconds: 48, reverse: true)],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // STRESS=n: n more cards over the whole stage, for the frost's cost.
                  for (var i = 0; i < const int.fromEnvironment('STRESS'); i++)
                    Positioned(left: 4.0 + i, top: 4.0 + i, child: const GlassCard(width: 700, height: 270)),
                  Positioned(
                    left: 142,
                    top: 56,
                    child: GlassCard(
                      width: 176,
                      height: 176,
                      padding: const EdgeInsets.all(16),
                      child: const WeatherFace(),
                    ),
                  ),
                  Positioned(
                    left: 338,
                    top: 56,
                    child: GlassCard(
                      width: 256,
                      height: 176,
                      padding: const EdgeInsets.all(20),
                      child: const CalendarFace(day: 'Sunday', date: '6'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Card demo's colours, its rows' pills in turn (glass-card-basic.tsx `colours`).
const cardColours = [Color(0xFF0A84FF), Color(0xFFFF6B3D), Color(0xFF30D158), Color(0xFFFF375F), Color(0xFFFFD60A), Color(0xFFBF5AF2)];

/// A row of the Card demo's pills sliding by, a half (six pills) every [seconds] at time [t], the
/// other way when [reverse].
class ColourRow extends StatelessWidget {
  const ColourRow({super.key, required this.t, required this.shift, required this.seconds, this.reverse = false});
  final ValueListenable<double> t;
  final int shift;
  final double seconds;
  final bool reverse;

  static const _half = 6 * 108.0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: t,
        builder: (context, t, child) {
          final f = (t / seconds) % 1;
          return Transform.translate(offset: Offset(-(reverse ? (f == 0 ? 0 : 1 - f) : f) * _half, 0), child: child);
        },
        child: Row(
          children: [
            for (var i = 0; i < 14; i++)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Container(
                  width: 96,
                  height: 48,
                  decoration: BoxDecoration(color: cardColours[(i + shift) % 6], borderRadius: BorderRadius.circular(24)),
                ),
              ),
          ],
        ),
      );
}

/// The weather card's face (176 × 176, 16 px in).
class WeatherFace extends StatelessWidget {
  const WeatherFace({super.key});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                spacing: 4,
                children: [
                  Text('Istanbul', style: TextStyle(fontSize: 13, height: 1.54, fontWeight: FontWeight.w600)),
                  Icon(Icons.navigation, size: 10),
                ],
              ),
              SizedBox(height: 2),
              Text('16°', style: TextStyle(fontSize: 44, height: 1, fontWeight: FontWeight.w300, letterSpacing: -1.76)),
            ],
          ),
          DefaultTextStyle.merge(
            style: const TextStyle(fontSize: 12, height: 1.375, fontWeight: FontWeight.w600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(padding: EdgeInsets.only(bottom: 4), child: Icon(Icons.cloud, size: 16)),
                const Text('Cloudy'),
                Builder(
                  builder: (context) => Text('H:19° L:15°', style: TextStyle(color: DefaultTextStyle.of(context).style.color!.withValues(alpha: 0.6))),
                ),
              ],
            ),
          ),
        ],
      );
}

/// The calendar card's face (256 × 176, 20 px in): the day, its date, two events.
class CalendarFace extends StatelessWidget {
  const CalendarFace({super.key, required this.day, required this.date});
  final String day, date;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(day, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              Text(date, style: const TextStyle(fontSize: 34, height: 1, fontWeight: FontWeight.w600, letterSpacing: -1.7)),
            ],
          ),
          Column(
            spacing: 8,
            children: [
              _event('Visit my GitHub', 'github.com/bilalgursen', const Color(0xFF0A84FF)),
              _event('Star liquid-glass', 'Leave a star on the repo', const Color(0xFFFF6B3D)),
            ],
          ),
        ],
      );

  Widget _event(String title, String note, Color colour) => GlassChoice(
        child: SizedBox(
          height: 32.75,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 10),
              Expanded(
                child: Builder(
                  builder: (context) {
                    final ink = DefaultTextStyle.of(context).style.color!;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, height: 1.25, fontWeight: FontWeight.w600)),
                        Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: ink.withValues(alpha: 0.6), fontSize: 11, height: 1.4, fontWeight: FontWeight.w500)),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
}
