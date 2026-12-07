import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// A whole screen of glass, after the site's "Building a screen": a video editor. Glass is on
/// the controls; the panels that hold them are plain. Each row is one height (a 40 px bar, the
/// inspector's 48 px rows), glass buttons stand 8 px apart, actions that belong together share
/// a group, actions are icons and choices are words, and there is one main action (Export).
///
/// Wide (a tablet, a desktop): the bar over three columns (media, the preview over the
/// timeline, the inspector), each scrolling inside itself. Narrow (a phone): the bar over the
/// preview, and the three panels behind tabs under it.
class ScreenScene extends StatefulWidget {
  const ScreenScene({super.key});

  @override
  State<ScreenScene> createState() => _ScreenSceneState();
}

/// The page, its panels and their ink, light or dark (the panels a tenth of the ink's colour).
class _Palette {
  const _Palette({required this.page, required this.panel, required this.line, required this.ink, required this.muted, required this.mark, required this.wave});
  final Color page, panel, line, ink, muted, mark, wave;

  static const dark = _Palette(
    page: Color(0xFF0E0F12),
    panel: Color(0x0DFFFFFF),
    line: Color(0x1AFFFFFF),
    ink: Color(0xFFF5F5F5),
    muted: Color(0x99FFFFFF),
    mark: Colors.white,
    wave: Color(0xFF7DD3FC),
  );
  static const light = _Palette(
    page: Color(0xFFF4F4F5),
    panel: Color(0x08000000),
    line: Color(0x14000000),
    ink: Color(0xFF171717),
    muted: Color(0x99000000),
    mark: Color(0xFF171717),
    wave: Color(0xFF0284C7),
  );

  /// Under the screen's own theme.
  static _Palette of(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// A clip on the timeline: where it starts and how long it runs (seconds), and its colours.
typedef _Clip = ({String name, String verse, double start, double length, Color from, Color to});

const List<_Clip> _clips = [
  (name: 'Kurukshetra at dawn', verse: '1.1', start: 0, length: 9, from: Color(0xFFFF8A3D), to: Color(0xFF7A2E8E)),
  (name: 'Arjuna lays down his bow', verse: '1.47', start: 9, length: 7, from: Color(0xFF3D7BFF), to: Color(0xFF1B2A6B)),
  (name: 'The undying self', verse: '2.20', start: 16, length: 10, from: Color(0xFF14B8A6), to: Color(0xFF0B3D5C)),
  (name: 'Work without clinging', verse: '2.47', start: 26, length: 8, from: Color(0xFFF59E0B), to: Color(0xFFB4235A)),
  (name: 'The steady mind', verse: '2.56', start: 34, length: 9, from: Color(0xFF8B5CF6), to: Color(0xFF1E1B4B)),
];

/// What each clip's verse says, in the preview.
const _verses = {
  '1.1': 'dharma-kṣetre kuru-kṣetre samavetā yuyutsavaḥ',
  '1.47': 'visṛjya sa-śaraṁ cāpaṁ śoka-saṁvigna-mānasaḥ',
  '2.20': 'na jāyate mriyate vā kadācin',
  '2.47': 'karmaṇy evādhikāras te mā phaleṣu kadācana',
  '2.56': 'duḥkheṣv anudvigna-manāḥ sukheṣu vigata-spṛhaḥ',
};

const double _length = 43;

class _ScreenSceneState extends State<ScreenScene> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  final _toasts = GlassToasts();

  double _at = 27.5;
  bool _playing = false;
  final _undo = <double>[];
  int _clip = 3;
  String _panel = 'timeline';
  String _inspect = 'video';
  String? _blend = 'normal';
  double _opacity = 100, _scale = 100, _volume = 80, _zoom = 50;
  bool _loop = false, _lockAspect = true, _mute = false, _fade = true, _showVerse = true;
  String? _script = 'iast';

  @override
  void dispose() {
    _ticker.dispose();
    _toasts.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 0.0 : (now - _last).inMicroseconds / 1e6;
    _last = now;
    setState(() {
      _at += dt;
      if (_at >= _length) {
        if (_loop) {
          _at -= _length;
        } else {
          _at = _length;
          _play(false);
        }
      }
      _clip = _clipAt(_at);
    });
  }

  int _clipAt(double t) => _clips.lastIndexWhere((c) => c.start <= t).clamp(0, _clips.length - 1);

  void _play(bool on) {
    _playing = on;
    _last = Duration.zero;
    on ? _ticker.start() : _ticker.stop();
  }

  void _seek(double t) => setState(() {
        _undo.add(_at);
        _at = t.clamp(0, _length);
        _clip = _clipAt(_at);
      });

  Future<void> _export(BuildContext context) async {
    final go = await showGlassDialog<bool>(
      context: context,
      builder: (context) => const GlassDialog(
        width: 360,
        children: [
          GlassDialogTitle('Export the film?'),
          GlassDialogDescription('Gita, chapter 2: five clips, 43 seconds, 1080p. You can keep editing while it renders.'),
          GlassDialogFooter(
            children: [
              GlassDialogClose<bool>(value: false, child: Text('Not yet')),
              GlassDialogClose<bool>(value: true, variant: GlassDialogCloseVariant.solid, child: Text('Export')),
            ],
          ),
        ],
      ),
    );
    if (go != true) return;
    await _toasts.promise<void>(
      Future.delayed(const Duration(seconds: 2)),
      loading: const GlassToastMessage('Exporting', description: 'Gita, chapter 2'),
      success: (_) => const GlassToastMessage('Exported', description: 'Saved to Films.'),
      error: (e) => GlassToastMessage('Export failed', description: '$e'),
    );
  }

  _Palette _p = _Palette.dark;

  @override
  Widget build(BuildContext context) {
    final dark = sceneDark(context);
    _p = dark ? _Palette.dark : _Palette.light;
    return Theme(
      data: ThemeData(brightness: dark ? Brightness.dark : Brightness.light, useMaterial3: true, fontFamily: 'Geist', scaffoldBackgroundColor: _p.page),
      child: GlassScope(
        surface: _p.page,
        child: Material(
          color: _p.page,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: _p.ink, fontSize: 14),
            child: GlassToaster(
              toasts: _toasts,
              side: GlassToastSide.bottom,
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = box.maxWidth >= 1000;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _bar(context, wide: wide, narrow: box.maxWidth < 520),
                      Expanded(child: wide ? _wide() : _narrow()),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The bar across the top: the name at one end, the main action at the other, the transport
  /// (the screen's main control) between them.
  Widget _bar(BuildContext context, {required bool wide, required bool narrow}) {
    final transport = GlassButtonGroup(
      semanticLabel: 'Transport',
      children: [
        GlassButtonGroupItem(semanticLabel: 'Back 2 seconds', onPressed: () => _seek(_at - 2), child: const Icon(Icons.replay)),
        GlassButtonGroupItem(
          semanticLabel: _playing ? 'Pause' : 'Play',
          onPressed: () => setState(() => _play(!_playing)),
          child: Icon(_playing ? Icons.pause : Icons.play_arrow),
        ),
        GlassButtonGroupItem(semanticLabel: 'Forward 2 seconds', onPressed: () => _seek(_at + 2), child: const Icon(Icons.forward)),
      ],
    );
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: Text(
                narrow ? 'Gita 2' : 'Gita, chapter 2',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            transport,
            if (wide) _edit(),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: GlassButton(
                  material: GlassMaterial.tinted,
                  color: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  onPressed: () => _export(context),
                  child: const Text('Export'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Undo, redo (nothing to redo: disabled), and split, in one group.
  Widget _edit() => GlassButtonGroup(
        semanticLabel: 'Edit',
        children: [
          GlassButtonGroupItem(
            semanticLabel: 'Undo',
            onPressed: _undo.isEmpty ? null : () => setState(() => _at = _undo.removeLast()),
            child: const Icon(Icons.undo),
          ),
          const GlassButtonGroupItem(semanticLabel: 'Redo', child: Icon(Icons.redo)),
          const GlassButtonGroupSeparator(),
          GlassButtonGroupItem(
            semanticLabel: 'Split',
            onPressed: () => _toasts.info('Split at ${_time(_at)}', description: _clips[_clip].name),
            child: const Icon(Icons.content_cut),
          ),
        ],
      );

  Widget _wide() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            SizedBox(width: 280, child: _Panel(child: _media())),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Expanded(child: _preview()),
                  SizedBox(height: 260, child: _Panel(child: _timeline())),
                ],
              ),
            ),
            SizedBox(width: 320, child: _Panel(child: _inspector())),
          ],
        ),
      );

  Widget _narrow() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            AspectRatio(aspectRatio: 16 / 9, child: _preview()),
            Center(
              child: GlassTabs<String>(
                semanticLabel: 'Panel',
                value: _panel,
                onChanged: (v) => setState(() => _panel = v),
                options: const [
                  GlassTabOption(value: 'timeline', label: 'Timeline'),
                  GlassTabOption(value: 'media', label: 'Media'),
                  GlassTabOption(value: 'inspect', label: 'Inspector'),
                ],
              ),
            ),
            Expanded(
              child: _Panel(
                child: switch (_panel) {
                  'media' => _media(),
                  'inspect' => _inspector(),
                  _ => _timeline(edit: true),
                },
              ),
            ),
          ],
        ),
      );

  /// The frame under the playhead: colour and the verse, for the clear glass over it to bend.
  Widget _preview() {
    final clip = _clips[_clip];
    final into = ((_at - clip.start) / clip.length).clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-1 + into, -1),
                end: Alignment(1 - into * 0.5, 1),
                colors: [clip.from, clip.to],
              ),
            ),
          ),
          // A sun over the field, for the glass to bend.
          Align(
            alignment: Alignment(-0.6 + into * 1.2, -0.2 - math.sin(into * math.pi) * 0.4),
            child: Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.85)),
            ),
          ),
          if (_showVerse)
            Align(
              alignment: const Alignment(0, 0.45),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  _verses[clip.verse]!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: Colors.white, height: 1.3),
                ),
              ),
            ),
          const Positioned(left: 16, top: 16, child: GlassBadge('Draft')),
          Positioned(
            left: 16,
            bottom: 16,
            child: GlassCard(
              borderRadius: const BorderRadius.all(Radius.circular(18)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(clip.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  Text('Gita ${clip.verse} · ${_time(_at)}', style: const TextStyle(fontSize: 12, fontFeatures: [FontFeature.tabularFigures()])),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The clips in a row, scaled by the zoom; a tap moves the playhead.
  Widget _timeline({bool edit = false}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            spacing: 8,
            children: [
              const Expanded(child: Text('Timeline', style: TextStyle(fontWeight: FontWeight.w600))),
              Text(_time(_at), style: TextStyle(color: _p.muted, fontFeatures: [FontFeature.tabularFigures()])),
              if (edit) _edit(),
            ],
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final perSecond = box.maxWidth / _length * (0.5 + _zoom / 50);
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => _seek(d.localPosition.dx / perSecond),
                    child: SizedBox(
                      width: perSecond * _length,
                      height: box.maxHeight,
                      child: Stack(
                        children: [
                          for (final (i, c) in _clips.indexed)
                            Positioned(
                              left: c.start * perSecond,
                              width: c.length * perSecond - 3,
                              top: 0,
                              height: math.min(56, box.maxHeight),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  gradient: LinearGradient(colors: [c.from, c.to]),
                                  border: i == _clip ? Border.all(color: _p.mark, width: 2) : null,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                ),
                              ),
                            ),
                          // The narration under the clips, and each verse's caption.
                          Positioned(
                            left: 0,
                            right: 0,
                            top: 64,
                            height: 40,
                            child: CustomPaint(painter: _Wave(perSecond: perSecond, at: _at, color: _p.wave)),
                          ),
                          for (final c in _clips)
                            Positioned(
                              left: c.start * perSecond + 1,
                              width: c.length * perSecond * 0.7,
                              top: 112,
                              height: 28,
                              child: DecoratedBox(
                                decoration: BoxDecoration(color: _p.panel, borderRadius: BorderRadius.circular(8), border: Border.all(color: _p.line)),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                  child: Text('Verse ${c.verse}', maxLines: 1, overflow: TextOverflow.clip, style: TextStyle(fontSize: 11, color: _p.muted)),
                                ),
                              ),
                            ),
                          Positioned(
                            left: _at * perSecond - 1,
                            top: 0,
                            bottom: 0,
                            width: 2,
                            child: ColoredBox(color: _p.mark),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          GlassSlider(
            label: 'Zoom',
            size: GlassSliderSize.sm,
            value: _zoom,
            onChanged: (v) => setState(() => _zoom = v),
            startIcon: const Icon(Icons.zoom_out),
            endIcon: const Icon(Icons.zoom_in),
          ),
        ],
      );

  /// The clips, found by name or verse.
  Widget _media() => LayoutBuilder(
        builder: (context, box) => ListView(
          padding: EdgeInsets.zero,
          children: [
            GlassSearch(
              label: 'Search clips',
              placeholder: 'Search clips',
              width: box.maxWidth,
              limit: 5,
              layers: [
                GlassSearchLayer(
                  value: 'clips',
                  label: 'Clips',
                  icon: const Icon(Icons.movie_outlined),
                  items: [
                    for (final c in _clips) GlassSearchItem(value: c.verse, label: c.name, description: 'Gita ${c.verse}', keywords: [c.verse, _verses[c.verse]!]),
                  ],
                ),
              ],
              onAction: (item, layer) => _seek(_clips.firstWhere((c) => c.verse == item.value).start),
            ),
            const SizedBox(height: 12),
            for (final (i, c) in _clips.indexed)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _seek(c.start),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    spacing: 12,
                    children: [
                      Container(
                        width: 64,
                        height: 36,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          gradient: LinearGradient(colors: [c.from, c.to]),
                          border: i == _clip ? Border.all(color: _p.mark, width: 2) : null,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500)),
                            Text('Gita ${c.verse}', style: TextStyle(fontSize: 12, color: _p.muted)),
                          ],
                        ),
                      ),
                      Text(_time(c.length), style: TextStyle(fontSize: 12, color: _p.muted, fontFeatures: [FontFeature.tabularFigures()])),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );

  /// The clip under the playhead: its settings, label on the leading edge, value on the trailing.
  Widget _inspector() => LayoutBuilder(
        builder: (context, box) {
          final clip = _clips[_clip];
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              Row(
                children: [
                  Expanded(child: Text(clip.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                  GlassDropdownMenu(
                    icon: const Icon(Icons.more_horiz),
                    align: GlassPopupAlign.end,
                    items: [
                      GlassDropdownMenuItem(
                        label: const Text('Duplicate'),
                        icon: const Icon(Icons.copy_outlined),
                        onSelected: () => _toasts.success('Duplicated', description: clip.name),
                      ),
                      GlassDropdownMenuItem(
                        label: const Text('Replace media'),
                        icon: const Icon(Icons.swap_horiz),
                        onSelected: () => setState(() => _panel = 'media'),
                      ),
                      GlassDropdownMenuItem(
                        label: const Text('Delete'),
                        icon: const Icon(Icons.delete_outline),
                        destructive: true,
                        onSelected: () => _toasts.warning('Clip deleted', description: clip.name),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: GlassTabs<String>(
                  semanticLabel: 'Settings',
                  value: _inspect,
                  onChanged: (v) => setState(() => _inspect = v),
                  options: const [
                    GlassTabOption(value: 'video', label: 'Video'),
                    GlassTabOption(value: 'audio', label: 'Audio'),
                    GlassTabOption(value: 'text', label: 'Text'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ...switch (_inspect) {
                'audio' => [
                    GlassSlider(label: 'Volume', value: _volume, onChanged: (v) => setState(() => _volume = v)),
                    GlassSwitch(label: 'Mute', value: _mute, onChanged: (v) => setState(() => _mute = v)),
                    GlassCheckbox(label: 'Fade in and out', value: _fade, onChanged: (v) => setState(() => _fade = v)),
                  ],
                'text' => [
                    GlassSwitch(label: 'Show the verse', value: _showVerse, onChanged: (v) => setState(() => _showVerse = v)),
                    GlassSelect<String>(
                      label: 'Script',
                      width: box.maxWidth,
                      value: _script,
                      onChanged: (v) => setState(() => _script = v),
                      options: const [
                        GlassSelectOption(value: 'iast', label: 'Roman (IAST)'),
                        GlassSelectOption(value: 'devanagari', label: 'Devanagari'),
                        GlassSelectOption(value: 'both', label: 'Both'),
                      ],
                    ),
                  ],
                _ => [
                    GlassSelect<String>(
                      label: 'Blend',
                      width: box.maxWidth,
                      value: _blend,
                      onChanged: (v) => setState(() => _blend = v),
                      options: const [
                        GlassSelectOption(value: 'normal', label: 'Normal'),
                        GlassSelectOption(value: 'screen', label: 'Screen'),
                        GlassSelectOption(value: 'multiply', label: 'Multiply'),
                        GlassSelectOption(value: 'overlay', label: 'Overlay'),
                      ],
                    ),
                    GlassSlider(label: 'Opacity', value: _opacity, onChanged: (v) => setState(() => _opacity = v)),
                    GlassSlider(label: 'Scale', min: 50, max: 200, value: _scale, onChanged: (v) => setState(() => _scale = v)),
                    GlassSwitch(label: 'Loop', description: 'Start again at the end', value: _loop, onChanged: (v) => setState(() => _loop = v)),
                    GlassCheckbox(label: 'Keep the aspect ratio', value: _lockAspect, onChanged: (v) => setState(() => _lockAspect = v)),
                  ],
              }.expand((w) => [w, const SizedBox(height: 12)]),
            ],
          );
        },
      );

  static String _time(double s) {
    final t = s.clamp(0, 3600).toDouble();
    return '${t ~/ 60}:${(t % 60).floor().toString().padLeft(2, '0')}.${((t * 10) % 10).floor()}';
  }
}

/// The narration's loudness, a bar every quarter second: what has played is brighter.
class _Wave extends CustomPainter {
  _Wave({required this.perSecond, required this.at, required this.color});
  final double perSecond, at;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final played = Paint()..color = color.withValues(alpha: 0.8);
    final ahead = Paint()..color = color.withValues(alpha: 0.33);
    for (var t = 0.0; t < _length; t += 0.25) {
      final h = size.height * (0.2 + 0.8 * (0.5 + 0.5 * math.sin(t * 2.1) * math.cos(t * 0.7 + 1)).abs());
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(t * perSecond, (size.height - h) / 2, math.max(1, perSecond * 0.25 - 2), h), const Radius.circular(1)),
        t < at ? played : ahead,
      );
    }
  }

  @override
  bool shouldRepaint(_Wave old) => old.perSecond != perSecond || old.at != at || old.color != color;
}

/// A plain panel: its own background and border, 16 px inside.
class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = _Palette.of(context);
    return DecoratedBox(
        decoration: BoxDecoration(
          color: p.panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: p.line),
        ),
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      );
  }
}
