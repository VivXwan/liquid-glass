import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// A menu for each verse ([GlassContextMenu]): long-press a card (or right-click it) and it
/// lifts over the page as it dims and blurs, with a glass menu beside it to save, copy or set it
/// aside. OPEN=n (captures): the nth card's menu opens on its own.
class ContextMenuScene extends StatefulWidget {
  const ContextMenuScene({super.key});

  @override
  State<ContextMenuScene> createState() => _ContextMenuSceneState();
}

const _verses = [
  ('Gita 2.47', 'Your right is to the work alone, never to its fruits.', Color(0xFFF97316)),
  ('Isha 1', 'All this is pervaded by the Lord; enjoy it by giving it up.', Color(0xFF3B82F6)),
  ('Katha 1.3.14', 'Arise, awake, and learn from the great ones.', Color(0xFF14B8A6)),
  ('Gita 6.5', 'Lift the self by the Self; let it not sink.', Color(0xFF8B5CF6)),
  ('Mundaka 3.1.6', 'Truth alone triumphs, not falsehood.', Color(0xFFEC4899)),
];

class _ContextMenuSceneState extends State<ContextMenuScene> {
  final _saved = <String>{};
  final _aside = <String>{};
  final _keys = [for (final _ in _verses) GlobalKey()];
  String? _said;

  @override
  void initState() {
    super.initState();
    const open = int.fromEnvironment('OPEN', defaultValue: -1);
    if (open >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        final c = _keys[open].currentContext;
        if (c != null && c.mounted) GlassContextMenu.open(c);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = scenePage(context);
    final ink = sceneInk(context);
    final shown = [for (final (i, v) in _verses.indexed) if (!_aside.contains(v.$1)) (i, v)];
    return GlassScope(
      surface: page,
      child: Material(
        color: page,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
          children: [
            Text('Long-press a verse', style: TextStyle(color: ink.withValues(alpha: 0.6), fontSize: 14)),
            const SizedBox(height: 12),
            for (final (i, (name, line, color)) in shown)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: GlassContextMenu(
                  items: [
                    GlassMenuItem(
                      icon: Icon(_saved.contains(name) ? Icons.bookmark : Icons.bookmark_border),
                      label: Text(_saved.contains(name) ? 'Unsave' : 'Save'),
                      onSelected: () => setState(() => _saved.contains(name) ? _saved.remove(name) : _saved.add(name)),
                    ),
                    GlassMenuItem(icon: const Icon(Icons.copy_rounded), label: const Text('Copy'), onSelected: () => setState(() => _said = 'Copied $name')),
                    GlassMenuSub(icon: const Icon(Icons.ios_share), label: const Text('Share'), items: [
                      GlassMenuItem(label: const Text('As text'), onSelected: () => setState(() => _said = 'Shared $name as text')),
                      GlassMenuItem(label: const Text('As image'), onSelected: () => setState(() => _said = 'Shared $name as an image')),
                    ]),
                    const GlassMenuSeparator(),
                    GlassMenuItem(icon: const Icon(Icons.visibility_off_outlined), label: const Text('Set aside'), destructive: true, onSelected: () => setState(() => _aside.add(name))),
                  ],
                  child: _Card(key: _keys[i], name: name, line: line, color: color, saved: _saved.contains(name)),
                ),
              ),
            if (_aside.isNotEmpty)
              Center(child: TextButton(onPressed: () => setState(_aside.clear), child: Text('Bring back ${_aside.length} set aside'))),
            if (_said != null) Center(child: Text(_said!, style: TextStyle(color: ink.withValues(alpha: 0.6)))),
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.name, required this.line, required this.color, required this.saved});
  final String name, line;
  final Color color;
  final bool saved;

  @override
  Widget build(BuildContext context) => Container(
        height: 120,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.white, 0.35)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Row(children: [
              Expanded(child: Text(name, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700))),
              if (saved) const Icon(Icons.bookmark, color: Colors.white),
            ]),
            Text(line, style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 14)),
          ],
        ),
      );
}
