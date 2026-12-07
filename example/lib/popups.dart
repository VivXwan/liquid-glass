import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

/// The popup demos' backdrop (src/docs/demos/glass-select-basic.tsx): a fine grid on the page's
/// own colour, 13 × 7 cells of 40 px, each drawing its own top and left line, fainter towards
/// the edge. Centred on its child's [centre] (from the child's top-left).
class DemoGrid extends StatelessWidget {
  const DemoGrid({super.key, required this.centre, required this.child, this.cols = 13, this.rows = 7});
  final Offset centre;
  final int cols, rows;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = ThemeData.estimateBrightnessForColor(GlassScope.surfaceOf(context)) == Brightness.dark;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: centre.dx - cols * 20,
          top: centre.dy - rows * 20,
          width: cols * 40.0,
          height: rows * 40.0,
          child: CustomPaint(painter: _Grid(dark ? const Color(0x1AFFFFFF) : const Color(0x1A000000), cols, rows)),
        ),
        child,
      ],
    );
  }
}

class _Grid extends CustomPainter {
  _Grid(this.line, this.cols, this.rows);
  final Color line;
  final int cols, rows;

  double fade(int col, int row) {
    final d = math.sqrt(math.pow((col - (cols - 1) / 2) / (cols / 2), 2) + math.pow((row - (rows - 1) / 2) / (rows / 2), 2));
    return ((1 - d) / 0.45).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final o = fade(c, r);
        if (o <= 0) continue;
        final p = Paint()..color = line.withValues(alpha: line.a * o);
        canvas.drawRect(Rect.fromLTWH(c * 40.0, r * 40.0, 40, 1), p);
        canvas.drawRect(Rect.fromLTWH(c * 40.0, r * 40.0, 1, 40), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Grid old) => old.line != line || old.cols != cols || old.rows != rows;
}

const _page = Color(0xFFECECEE);

/// The Select demo (glass-select-basic.tsx), its button at (82, 60) as tool/compare/popup.mjs
/// crops the site (a 420 px box around the button).
class SelectScene extends StatefulWidget {
  const SelectScene({super.key});

  @override
  State<SelectScene> createState() => _SelectSceneState();
}

class _SelectSceneState extends State<SelectScene> {
  String? _value;

  @override
  Widget build(BuildContext context) {
    return Stage(
      child: Padding(
        padding: const EdgeInsets.only(left: 82, top: 32),
        child: DemoGrid(
          centre: const Offset(128, 52),
          child: GlassSelect<String>(
            label: 'Delivery',
            placeholder: 'Choose a speed',
            value: _value,
            onChanged: (v) => setState(() => _value = v),
            options: const [
              GlassSelectOption(value: 'standard', label: 'Standard'),
              GlassSelectOption(value: 'express', label: 'Express'),
              GlassSelectOption(value: 'same-day', label: 'Same day'),
              GlassSelectOption(value: 'pickup', label: 'Pickup (closed today)', enabled: false),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Dropdown Menu demos (glass-dropdown-menu-basic/stretch/group.tsx), laid out as
/// tool/compare/popup.mjs crops the site: a 420 px box, the control's top 170 px down, centred.
/// DD=stretch: "Actions" swells its list out below; DD=group: "More" in the message toolbar.
class DropdownScene extends StatelessWidget {
  const DropdownScene({super.key});

  static List<Widget> get _actions => [
    GlassDropdownMenuItem(icon: const Icon(Icons.edit_outlined), label: const Text('Rename'), onSelected: () {}),
    GlassDropdownMenuItem(icon: const Icon(Icons.copy_outlined), label: const Text('Duplicate'), onSelected: () {}),
    GlassDropdownMenuItem(icon: const Icon(Icons.share_outlined), label: const Text('Share'), onSelected: () {}),
    const GlassDropdownMenuSeparator(),
    GlassDropdownMenuItem(icon: const Icon(Icons.delete_outline), label: const Text('Delete'), destructive: true, onSelected: () {}),
  ];

  @override
  Widget build(BuildContext context) {
    const kind = String.fromEnvironment('DD', defaultValue: 'over');
    if (kind == 'group') {
      return Stage(
        child: SizedBox(
          width: 420,
          height: 460,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                right: 184,
                top: 170,
                child: GlassButtonGroup(
                  semanticLabel: 'Message',
                  children: [
                    GlassButtonGroup(
                      color: const Color(0xFF171717),
                      foregroundColor: Colors.white,
                      children: [GlassButtonGroupItem(semanticLabel: 'Back', onPressed: () {}, child: const Icon(Icons.arrow_back))],
                    ),
                    GlassButtonGroup(
                      children: [
                        GlassButtonGroupItem(reveal: 'Archive', revealed: true, onPressed: () {}, child: const Icon(Icons.archive_outlined)),
                        GlassButtonGroupItem(reveal: 'Report', revealed: true, onPressed: () {}, child: const Icon(Icons.outlined_flag)),
                      ],
                    ),
                    GlassButtonGroup(
                      material: GlassMaterial.clear,
                      children: [GlassButtonGroupItem(reveal: 'Snooze', revealed: true, onPressed: () {}, child: const Icon(Icons.schedule))],
                    ),
                    GlassDropdownMenu(
                      inGroup: true,
                      over: GlassPopupOver.center,
                      semanticLabel: 'More',
                      icon: const Icon(Icons.more_horiz),
                      items: [
                        GlassDropdownMenuItem(icon: const Icon(Icons.mark_email_read_outlined), label: const Text('Mark as read'), onSelected: () {}),
                        GlassDropdownMenuItem(icon: const Icon(Icons.label_outline), label: const Text('Add label'), onSelected: () {}),
                        GlassDropdownMenuItem(icon: const Icon(Icons.notifications_off_outlined), label: const Text('Mute thread'), onSelected: () {}),
                        const GlassDropdownMenuSeparator(),
                        GlassDropdownMenuItem(icon: const Icon(Icons.delete_outline), label: const Text('Delete'), destructive: true, onSelected: () {}),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    final stretch = kind == 'stretch';
    return Stage(
      child: SizedBox(
        width: 420,
        height: 460,
        child: Padding(
          padding: const EdgeInsets.only(top: 170),
          child: Align(
            alignment: Alignment.topCenter,
            child: DemoGrid(
              centre: Offset(stretch ? 64.5 : 65.5, 24),
              child: GlassDropdownMenu(
                label: stretch ? 'Actions' : 'Options',
                over: stretch ? null : GlassPopupOver.center,
                height: 48,
                paddingX: 24,
                fontSize: 15,
                trailingIcon: const GlassChevron(),
                items: _actions,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Popover demo (glass-popover-basic.tsx): "Remind me" unfolds into three times to pick, its
/// control 200 px down a 420 px box, centred, as tool/compare/popup.mjs crops the site.
class PopoverScene extends StatefulWidget {
  const PopoverScene({super.key});

  @override
  State<PopoverScene> createState() => _PopoverSceneState();
}

class _PopoverSceneState extends State<PopoverScene> {
  static const _times = [
    ('hour', 'In an hour', Icons.alarm),
    ('tonight', 'Tonight at 8', Icons.dark_mode_outlined),
    ('tomorrow', 'Tomorrow morning', Icons.wb_twilight),
  ];
  String? _picked;

  @override
  Widget build(BuildContext context) {
    final label = _times.where((t) => t.$1 == _picked).map((t) => t.$2).firstOrNull ?? 'Remind me';
    return Stage(
      child: SizedBox(
        width: 420,
        height: 460,
        child: Padding(
          padding: const EdgeInsets.only(top: 200),
          child: Align(
            alignment: Alignment.topCenter,
            child: DemoGrid(
              centre: const Offset(72.5, 24),
              child: GlassPopover(
                icon: const Icon(Icons.alarm),
                label: label,
                children: [
                  const GlassPopoverTitle('Remind me'),
                  const GlassPopoverDescription('We will send one notification, then leave you alone.'),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      for (final (id, text, icon) in _times)
                        GlassPopoverClose(
                          alignment: MainAxisAlignment.start,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          icon: Icon(icon),
                          onPressed: () => setState(() => _picked = id),
                          child: Text(text),
                        ),
                    ],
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

/// The Menu demos (glass-menu-basic/options.tsx), the control 100 px down a 420 px box, centred,
/// as tool/compare/popup.mjs crops the site. MENU=options: "View", with checks, a radio group
/// and a shortcut.
class MenuScene extends StatefulWidget {
  const MenuScene({super.key});

  @override
  State<MenuScene> createState() => _MenuSceneState();
}

class _MenuSceneState extends State<MenuScene> {
  bool _sidebar = true, _preview = false;
  String _sort = 'name';

  @override
  Widget build(BuildContext context) {
    const kind = String.fromEnvironment('MENU', defaultValue: 'basic');
    final Widget menu;
    if (kind == 'options') {
      menu = GlassMenu(
        icon: const Icon(Icons.tune),
        label: 'View',
        align: GlassPopupAlign.center,
        minWidth: 224,
        items: [
          GlassMenuGroup(
            children: [
              const GlassMenuLabel('Show'),
              GlassMenuCheckboxItem(label: const Text('Sidebar'), checked: _sidebar, onChanged: (v) => setState(() => _sidebar = v)),
              GlassMenuCheckboxItem(label: const Text('Preview'), checked: _preview, onChanged: (v) => setState(() => _preview = v)),
            ],
          ),
          const GlassMenuSeparator(),
          GlassMenuGroup(
            children: [
              const GlassMenuLabel('Sort by'),
              GlassMenuRadioGroup<String>(
                value: _sort,
                onChanged: (v) => setState(() => _sort = v),
                children: const [
                  GlassMenuRadioItem(value: 'name', label: Text('Name')),
                  GlassMenuRadioItem(value: 'date', label: Text('Date modified')),
                  GlassMenuRadioItem(value: 'size', label: Text('Size')),
                ],
              ),
            ],
          ),
          const GlassMenuSeparator(),
          GlassMenuItem(label: const Text('Refresh'), trailing: const GlassMenuShortcut('⌘R'), onSelected: () {}),
        ],
      );
    } else {
      menu = GlassMenu(
        icon: const Icon(Icons.more_horiz),
        semanticLabel: 'More',
        align: GlassPopupAlign.center,
        items: [
          GlassMenuItem(icon: const Icon(Icons.favorite_border), label: const Text('Save to library'), onSelected: () {}),
          GlassMenuItem(icon: const Icon(Icons.share_outlined), label: const Text('Share'), onSelected: () {}),
          GlassMenuItem(icon: const Icon(Icons.download_outlined), label: const Text('Download'), onSelected: () {}),
          GlassMenuSub(
            icon: const Icon(Icons.drive_file_move_outline),
            label: const Text('Move to'),
            items: [
              GlassMenuItem(label: const Text('Favourites'), onSelected: () {}),
              GlassMenuItem(label: const Text('Archive'), onSelected: () {}),
              GlassMenuItem(label: const Text('New folder…'), onSelected: () {}),
            ],
          ),
          const GlassMenuSeparator(),
          GlassMenuItem(icon: const Icon(Icons.delete_outline), label: const Text('Delete'), destructive: true, onSelected: () {}),
        ],
      );
    }
    return Stage(
      child: SizedBox(
        width: 420,
        height: 500,
        child: Padding(
          padding: const EdgeInsets.only(top: 100),
          child: Align(
            alignment: Alignment.topCenter,
            child: DemoGrid(centre: Offset(kind == 'options' ? 50 : 24, 24), child: menu),
          ),
        ),
      ),
    );
  }
}

/// The Dialog demos as the site has them (glass-dialog-basic/alert.tsx): "Spring launch" opens a
/// pane to rename the board; DIALOG=alert: "Empty trash" asks first.
class DialogScene extends StatefulWidget {
  const DialogScene({super.key});

  @override
  State<DialogScene> createState() => _DialogSceneState();
}

class _DialogSceneState extends State<DialogScene> {
  String _name = 'Spring launch';
  bool _emptied = false;

  /// "Don't ask again", ticked on a trash that was then emptied: the next one empties at once.
  bool _dontAsk = false;

  Future<void> _rename(BuildContext context) async {
    final field = TextEditingController(text: _name)..selection = TextSelection(baseOffset: 0, extentOffset: _name.length);
    final saved = await showGlassDialog<bool>(
      context: context,
      builder: (context) => GlassDialog(
        children: [
          const GlassDialogTitle('Rename Board'),
          const GlassDialogDescription('Everyone on the team will see the new name.'),
          GlassDialogField(controller: field, autofocus: true, semanticLabel: 'Board name', onSubmitted: (_) => Navigator.of(context).pop(true)),
          const GlassDialogFooter(
            children: [
              GlassDialogClose<bool>(value: false, child: Text('Cancel')),
              GlassDialogClose<bool>(value: true, variant: GlassDialogCloseVariant.solid, child: Text('Save')),
            ],
          ),
        ],
      ),
    );
    if (saved == true && field.text.trim().isNotEmpty) setState(() => _name = field.text.trim());
    field.dispose();
  }

  Future<void> _empty(BuildContext context) async {
    if (_dontAsk) return setState(() => _emptied = true);
    var tick = false;
    final sure = await showGlassDialog<bool>(
      context: context,
      alert: true,
      builder: (context) => GlassDialog(
        width: 320,
        children: [
          const GlassDialogIcon(Icon(Icons.delete_outline)),
          const GlassDialogTitle('Empty the trash?'),
          const GlassDialogDescription('Three boards will be deleted for good. You can\u2019t undo this.'),
          StatefulBuilder(
            builder: (context, setTick) => GlassCheckbox(
              value: tick,
              size: GlassCheckboxSize.sm,
              onChanged: (v) => setTick(() => tick = v),
              label: 'Don\u2019t ask again',
            ),
          ),
          const GlassDialogFooter(
            children: [
              GlassDialogClose<bool>(value: false, child: Text('Cancel')),
              GlassDialogClose<bool>(value: true, variant: GlassDialogCloseVariant.solid, child: Text('Empty Trash')),
            ],
          ),
        ],
      ),
    );
    if (sure == true) {
      setState(() {
        _emptied = true;
        _dontAsk = tick;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const alert = String.fromEnvironment('DIALOG') == 'alert';
    return Stage(
      child: SizedBox(
        width: 550,
        height: 450,
        child: Center(
          child: DemoGrid(
            centre: const Offset(88, 24),
            child: Builder(
              builder: (context) => alert
                  ? GlassButton(
                      size: GlassButtonSize.lg,
                      iconPosition: GlassIconPosition.start,
                      icon: Icon(_emptied ? Icons.restore : Icons.delete_outline),
                      onPressed: _emptied ? () => setState(() => _emptied = false) : () => _empty(context),
                      child: Text(_emptied ? 'Put them back' : 'Empty trash'),
                    )
                  : GlassButton(
                      size: GlassButtonSize.lg,
                      iconPosition: GlassIconPosition.start,
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _rename(context),
                      child: Text(_name),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Search demo (glass-search-basic.tsx): four layers, Files answering half a second late,
/// three results at once; the 448 px field 60 px down a 520 px box, centred, as
/// tool/compare/search.mjs crops the site.
class SearchScene extends StatefulWidget {
  const SearchScene({super.key});

  /// The demo's four layers, for the gallery too.
  static List<GlassSearchLayer> get layers => _SearchSceneState.layers;

  @override
  State<SearchScene> createState() => _SearchSceneState();
}

class _SearchSceneState extends State<SearchScene> {
  static const _files = ['Bhagavad Gita notes.md', 'Char Dham checklist.pdf', 'Yoga Sutras commentary.pdf', 'Navaratri plan.md', 'Upanishad reading list.md', 'Daana sheet.xlsx'];
  String? _opened;

  static final layers = [
    const GlassSearchLayer(
      value: 'apps',
      label: 'Apps',
      icon: Icon(Icons.grid_view_outlined),
      items: [
        GlassSearchItem(value: 'calendar', label: 'Calendar', keywords: ['panchang', 'tithi']),
        GlassSearchItem(value: 'maps', label: 'Maps'),
        GlassSearchItem(value: 'notes', label: 'Notes'),
        GlassSearchItem(value: 'puja-times', label: 'Puja times', keywords: ['aarti', 'sandhya']),
        GlassSearchItem(value: 'gita', label: 'Gita', keywords: ['scripture', 'shloka']),
        GlassSearchItem(value: 'upanishads', label: 'Upanishads', keywords: ['vedanta']),
      ],
    ),
    GlassSearchLayer(
      value: 'files',
      label: 'Files',
      icon: const Icon(Icons.folder_outlined),
      search: (query) => Future.delayed(
        const Duration(milliseconds: 500),
        () => [
          for (final name in _files)
            if (name.toLowerCase().contains(query.toLowerCase())) GlassSearchItem(value: name, label: name, description: 'Documents'),
        ],
      ),
    ),
    const GlassSearchLayer(
      value: 'people',
      label: 'People',
      icon: Icon(Icons.people_outline),
      items: [
        GlassSearchItem(value: 'shankara', label: 'Adi Shankaracharya', description: 'Teacher of Advaita'),
        GlassSearchItem(value: 'valmiki', label: 'Valmiki', description: 'Poet of the Ramayana'),
        GlassSearchItem(value: 'vyasa', label: 'Vyasa', description: 'Compiler of the Vedas'),
        GlassSearchItem(value: 'patanjali', label: 'Patanjali', description: 'Author of the Yoga Sutras'),
      ],
    ),
    const GlassSearchLayer(
      value: 'actions',
      label: 'Actions',
      icon: Icon(Icons.bolt_outlined),
      items: [
        GlassSearchItem(value: 'new-note', label: 'New note', keywords: ['create', 'write']),
        GlassSearchItem(value: 'daana', label: 'Give daana', keywords: ['charity', 'donate']),
        GlassSearchItem(value: 'mute', label: 'Mute for meditation', keywords: ['silence', 'quiet']),
        GlassSearchItem(value: 'night', label: 'Night mode', keywords: ['dark']),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Stage(
      child: SizedBox(
        width: 520,
        height: 460,
        child: Padding(
          padding: const EdgeInsets.only(top: 60),
          child: Align(
            alignment: Alignment.topCenter,
            child: DemoGrid(
              centre: const Offset(224, 24),
              child: GlassSearch(
                label: 'Search',
                // LONG (captures): a placeholder too long for the field, flowing through it.
                placeholder: _opened != null
                    ? 'Opened $_opened. Search again'
                    : const bool.fromEnvironment('LONG')
                        ? 'Search the Upanishads, the Gita, the Yoga Sutras and the teachers who wrote on them'
                        : 'Search',
                width: 448,
                limit: 3,
                layers: layers,
                onAction: (item, layer) => setState(() => _opened = item.label),
                // ARRIVE (captures): the field arrives as the scene opens.
                arrive: const bool.fromEnvironment('ARRIVE'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The page the popup demos sit on, the scene at the top-left, in Geist.
class Stage extends StatelessWidget {
  const Stage({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // DARK for a capture; in the gallery, its own light or dark.
    final dark = const bool.fromEnvironment('DARK') || Theme.of(context).brightness == Brightness.dark;
    final page = dark ? const Color(0xFF0A0A0A) : _page;
    return GlassScope(
      surface: page,
      reduceTransparency: const bool.fromEnvironment('PLAIN') ? true : null,
      child: Theme(
        data: ThemeData(brightness: dark ? Brightness.dark : Brightness.light, useMaterial3: true, fontFamily: 'Geist', scaffoldBackgroundColor: page),
        child: Material(
        color: page,
        child: Align(
          alignment: Alignment.topLeft,
          child: DefaultTextStyle.merge(style: const TextStyle(fontFamily: 'Geist'), child: child),
        ),
      ),
      ),
    );
  }
}
