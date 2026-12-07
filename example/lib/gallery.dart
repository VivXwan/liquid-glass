import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'accordion.dart';
import 'action.dart';
import 'badge.dart';
import 'bars.dart';
import 'card.dart';
import 'checkbox.dart';
import 'choice.dart';
import 'compare.dart';
import 'droplet.dart';
import 'group.dart';
import 'hero.dart';
import 'main.dart' show DemoPage, appMode;
import 'popups.dart';
import 'ripple.dart';
import 'refresh.dart';
import 'screen.dart';
import 'sheet.dart';
import 'context_menu.dart';
import 'vibrant.dart';
import 'app_bar.dart';
import 'sweep.dart';
import 'toast.dart';
import 'tuner.dart';
import 'slide.dart';
import 'slider.dart';
import 'switch.dart';
import 'tabs.dart';

/// Every part ported so far on one page that fits a phone or a window, light or dark, and the
/// comparison scenes (built at the site's desktop sizes) behind the second tab.
class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key, this.controller});

  /// The components list's scroll (the capture harness scrolls it).
  final ScrollController? controller;

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  int _tab = 0;
  String _look = const String.fromEnvironment('LOOK', defaultValue: 'Clear');
  bool _haptics = true;

  /// The app's glass ([GlassTheme]) for the look picked in the bar, on this page.
  GlassTheme _glass(Color page) => switch (_look) {
        'Frosted' => GlassTheme.frosted,
        'Tinted' => GlassTheme.tinted(const Color(0xFFFFC46B), darkColor: const Color(0xFF5A3A10)),
        'iOS-like' => GlassTheme.ios,
        _ => GlassTheme.clear,
      }
          .copyWith(surface: page, haptics: _haptics);

  @override
  Widget build(BuildContext context) {
    // The app's mode (the system's, or the switch below).
    final dark = Theme.of(context).brightness == Brightness.dark;
    final page = dark ? const Color(0xFF121315) : const Color(0xFFECECEE);
    final ink = dark ? Colors.white : const Color(0xFF171717);
    return Theme(
      data: ThemeData(brightness: dark ? Brightness.dark : Brightness.light, useMaterial3: true, fontFamily: 'Geist', extensions: [_glass(page).copyWith(quality: GlassTheme.of(context).quality)]),
      // Scrolling the page on folds the bar into its shown tab; scrolling back opens it.
      child: GlassScrollMinimize(
        child: Scaffold(
        backgroundColor: page,
        // The page runs under the glass bar, to be seen bent through it (not the screen's, whose
        // own bars sit at its foot).
        extendBody: _tab != 2,
        // The screen has its own bar.
        appBar: _tab == 2
            ? null
            : AppBar(
          backgroundColor: page,
          surfaceTintColor: Colors.transparent,
          title: Text(_tab == 0 ? 'Liquid Glass' : 'Docs demos', style: TextStyle(fontWeight: FontWeight.w600, color: ink)),
          actions: [
            if (_tab == 0)
              PopupMenuButton<String>(
                tooltip: 'Glass: $_look',
                icon: Icon(Icons.blur_on_outlined, color: ink),
                initialValue: _look,
                onSelected: (v) => setState(() => v == 'Haptics' ? _haptics = !_haptics : _look = v),
                itemBuilder: (_) => [
                  for (final v in const ['Clear', 'Frosted', 'Tinted', 'iOS-like']) PopupMenuItem(value: v, child: Text(v)),
                  const PopupMenuDivider(),
                  CheckedPopupMenuItem(value: 'Haptics', checked: _haptics, child: const Text('Haptics')),
                ],
              ),
            if (_tab == 0)
              IconButton(
                tooltip: dark ? 'Light' : 'Dark',
                icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, color: ink),
                onPressed: () => appMode.value = dark ? ThemeMode.light : ThemeMode.dark,
              ),
          ],
        ),
        body: switch (_tab) {
          0 => _subpass(_Components(page: page, ink: ink, controller: widget.controller)),
          1 => const _Scenes(),
          _ => const SafeArea(bottom: false, child: ScreenScene()),
        },
        bottomNavigationBar: GlassNavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            GlassNavigationDestination(icon: Icon(Icons.widgets_outlined), selectedIcon: Icon(Icons.widgets), label: 'Components'),
            GlassNavigationDestination(icon: Icon(Icons.collections_bookmark_outlined), selectedIcon: Icon(Icons.collections_bookmark), label: 'Demos'),
            GlassNavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Screen'),
          ],
        ),
      ),
      ),
    );
  }
}

/// SUBPASS=opacity|filter|stretch (captures): the list drawn into a layer of its own, as Android's
/// stretching overscroll does, so the glass's place in that layer can be checked on a desktop.
Widget _subpass(Widget child) => switch (const String.fromEnvironment('SUBPASS')) {
      'opacity' => Opacity(opacity: 0.9, child: child),
      'filter' => ImageFiltered(imageFilter: ui.ImageFilter.matrix(Matrix4.identity().storage), child: child),
      'stretch' => _Stretched(child: child),
      _ => child,
    };

/// The stretch, drawn again once its shader has loaded (it loads after the first frame).
class _Stretched extends StatefulWidget {
  const _Stretched({required this.child});
  final Widget child;

  @override
  State<_Stretched> createState() => _StretchedState();
}

class _StretchedState extends State<_Stretched> {
  double _strength = 0.19;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => _strength = 0.2);
    });
  }

  @override
  Widget build(BuildContext context) => StretchEffect(stretchStrength: _strength, axis: Axis.vertical, child: widget.child);
}

class _Components extends StatefulWidget {
  const _Components({required this.page, required this.ink, this.controller});
  final Color page, ink;
  final ScrollController? controller;

  @override
  State<_Components> createState() => _ComponentsState();
}

class _ComponentsState extends State<_Components> {
  String _range = 'week';
  String _layout = 'grid';
  String _plan = 'Yearly';
  int _run = 0;
  double _brightness = 40;
  double _volume = 70;
  bool _notifications = true;
  bool _wifi = false;
  bool _remember = true;
  bool _circle = false;
  String? _mantraError;
  bool _terms = false;
  int _taps = 0;
  String? _speed;
  bool _sidebar = true;
  String _sort = 'name';
  String _reminder = 'Remind me';
  String _board = 'Spring launch';

  /// How often the search has been summoned: each time it is built anew and arrives.
  int _arrivals = 0;

  Color get _muted => const Color(0xFF737373);

  @override
  Widget build(BuildContext context) {
    final ink = widget.ink;
    return GlassScope(
      surface: widget.page,
      child: DefaultTextStyle.merge(
        style: TextStyle(fontFamily: 'Geist', color: ink),
        child: ListView(
          controller: widget.controller,
          // Clear of the glass bar the page runs under.
          padding: EdgeInsets.fromLTRB(20, 8, 20, 48 + MediaQuery.paddingOf(context).bottom),
          children: [
            _section('Button', 'Clear, tinted, sizes; press and drag it: it follows, stretches and lights.', [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  GlassButton(size: GlassButtonSize.lg, onPressed: () => setState(() => _taps++), child: Text('Tapped $_taps')),
                  GlassButton(
                    size: GlassButtonSize.lg,
                    material: GlassMaterial.tinted,
                    color: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    onPressed: () {},
                    child: const Text('Save'),
                  ),
                  GlassButton(
                    size: GlassButtonSize.lg,
                    material: GlassMaterial.tinted,
                    color: const Color(0xFFE11D48),
                    foregroundColor: Colors.white,
                    onPressed: () {},
                    child: const Text('Delete'),
                  ),
                  const GlassButton(onPressed: null, child: Text('Disabled')),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final s in GlassButtonSize.values)
                    GlassButton(size: s, onPressed: () {}, icon: const Icon(Icons.arrow_forward), child: Text(s.name)),
                ],
              ),
            ]),
            _section('Over a picture', 'The glass bends and frosts what lies behind it.', [
              _Picture(
                height: 180,
                child: Center(
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final t in [0.0, 0.5, 1.0]) GlassButton(tint: t, size: GlassButtonSize.lg, onPressed: () {}, child: Text('tint $t')),
                      GlassButton(
                        size: GlassButtonSize.lg,
                        material: GlassMaterial.tinted,
                        color: Colors.black,
                        foregroundColor: Colors.white,
                        tint: 0.35,
                        onPressed: () {},
                        icon: const Icon(Icons.play_arrow_rounded),
                        child: const Text('Play'),
                      ),
                    ],
                  ),
                ),
              ),
            ]),
            _section('Button Group', 'One body of glass; the labels reveal and merge.', [
              _scrollable(
                GlassButtonGroup(
                  semanticLabel: 'Message',
                  children: [
                    GlassButtonGroup(
                      color: const Color(0xFF171717),
                      foregroundColor: Colors.white,
                      children: [GlassButtonGroupItem(reveal: 'Back', onPressed: () {}, child: const Icon(Icons.arrow_back))],
                    ),
                    GlassButtonGroup(
                      children: [
                        GlassButtonGroupItem(reveal: 'Archive', revealed: true, onPressed: () {}, child: const Icon(Icons.archive_outlined)),
                        GlassButtonGroupItem(reveal: 'Report', onPressed: () {}, child: const Icon(Icons.outlined_flag)),
                      ],
                    ),
                    GlassButtonGroup(
                      children: [GlassButtonGroupItem(semanticLabel: 'More', onPressed: () {}, child: const Icon(Icons.more_horiz))],
                    ),
                  ],
                ),
              ),
            ]),
            _section('Badge', 'A small pill whose text flows through the glass.', [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const GlassBadge('New', color: Color(0xFFF54A00)),
                  const GlassBadge('Beta', color: Color(0xFF2563EB)),
                  const GlassBadge('Live', color: Color(0xFF16A34A)),
                ],
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: SizedBox(
                  height: 150,
                  child: Stack(
                    children: [
                      const Positioned.fill(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: ColoredBox(color: Color(0xFF0A84FF))),
                            Expanded(child: ColoredBox(color: Color(0xFFFF375F))),
                            Expanded(child: ColoredBox(color: Color(0xFFFFD60A))),
                            Expanded(child: ColoredBox(color: Color(0xFF30D158))),
                          ],
                        ),
                      ),
                      const Positioned(
                        top: 18,
                        left: 18,
                        child: GlassBadge('Sold out', width: 96, color: Colors.black, tint: 0.35, speed: 0.25, dotColor: Color(0xFFFFD60A)),
                      ),
                      Positioned(
                        left: 22,
                        bottom: 20,
                        child: Text('Colour Fields', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: Colors.white, letterSpacing: -0.5)),
                      ),
                    ],
                  ),
                ),
              ),
            ]),
            _section('Card', 'Frosted glass over moving colour; tap an event.', [
              _Picture(
                height: 220,
                child: Center(
                  child: GlassCard(
                    width: 256,
                    height: 176,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Sunday', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                            Text('6', style: TextStyle(fontSize: 34, height: 1, fontWeight: FontWeight.w600, letterSpacing: -1.7)),
                          ],
                        ),
                        Column(
                          spacing: 8,
                          children: [
                            _event('Design review', '10:00 · Room 4', const Color(0xFF0A84FF)),
                            _event('Lunch', '12:30 · Café', const Color(0xFFFF6B3D)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ]),
            _section('Tabs', 'The selection is a lens that slides; drag it across.', [
              _scrollable(
                GlassTabs<String>(
                  semanticLabel: 'Range',
                  value: _range,
                  onChanged: (v) => setState(() => _range = v),
                  options: const [
                    GlassTabOption(value: 'day', label: 'Day'),
                    GlassTabOption(value: 'week', label: 'Week'),
                    GlassTabOption(value: 'month', label: 'Month'),
                    GlassTabOption(value: 'year', label: 'Year'),
                  ],
                ),
              ),
              _scrollable(
                GlassTabs<String>(
                  semanticLabel: 'Layout',
                  value: _layout,
                  onChanged: (v) => setState(() => _layout = v),
                  options: const [
                    GlassTabOption(value: 'list', label: 'List', icon: Icon(Icons.format_list_bulleted)),
                    GlassTabOption(value: 'grid', label: 'Grid', icon: Icon(Icons.grid_view_rounded)),
                    GlassTabOption(value: 'rows', label: 'Rows', icon: Icon(Icons.view_agenda_outlined)),
                  ],
                ),
              ),
              _scrollable(
                GlassTabs<String>(
                  semanticLabel: 'Billing',
                  textStyle: const TextStyle(fontSize: 15, height: 1.5),
                  value: _plan,
                  onChanged: (v) => setState(() => _plan = v),
                  trackColor: const Color(0xFF171717),
                  trackRadius: 16,
                  highlightRadius: 12,
                  padding: 6,
                  optionHeight: 44,
                  optionPadding: 28,
                  labelColor: const Color(0x99FFFFFF),
                  hoverLabelColor: const Color(0x99FFFFFF),
                  selectedLabelColor: const Color(0xFF171717),
                  options: const [
                    GlassTabOption(value: 'Monthly', label: 'Monthly'),
                    GlassTabOption(value: 'Yearly', label: 'Yearly'),
                  ],
                ),
              ),
            ]),
            _section('Action Button', 'Its arrow floats apart as a droplet; it works, then lands.', [
              Row(
                spacing: 16,
                children: [
                  Flexible(
                    child: _scrollable(
                      GlassActionButton(
                        resetKey: _run,
                        material: GlassMaterial.tinted,
                        color: const Color(0xFF0A6CFF),
                        foregroundColor: Colors.white,
                        pendingLabel: const Text('Deploying'),
                        successLabel: const Text('Deployed'),
                        resetAfter: const Duration(seconds: 3),
                        onAction: () => Future<void>.delayed(const Duration(milliseconds: 1400)),
                        child: const Text('Deploy'),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => setState(() => _run++),
                    icon: Icon(Icons.refresh, size: 16, color: _muted),
                    label: Text('Start over', style: TextStyle(color: _muted)),
                  ),
                ],
              ),
              GlassActionButton(
                size: GlassActionButtonSize.sm,
                onAction: () => Future<void>.delayed(const Duration(milliseconds: 900)),
                resetAfter: const Duration(seconds: 2),
                child: const Text('Clear, small'),
              ),
            ]),
            _section('Slide to Confirm', 'Drag the thumb to the end and let go.', [
              LayoutBuilder(
                builder: (context, c) => SizedBox(
                  width: math.min(c.maxWidth, 320),
                  child: GlassSlideToConfirm(
                    label: 'Slide to send',
                    size: GlassSlideSize.lg,
                    pendingLabel: 'Sending',
                    successLabel: 'Sent',
                    resetAfter: const Duration(milliseconds: 2600),
                    onConfirm: () => Future<void>.delayed(const Duration(milliseconds: 1400)),
                  ),
                ),
              ),
            ]),
            _section('Slider', 'A small pill at rest that opens into a lens as you drag.', [
              GlassSlider(
                label: 'Brightness',
                value: _brightness,
                onChanged: (v) => setState(() => _brightness = v),
                startIcon: const Icon(Icons.dark_mode_outlined),
                endIcon: const Icon(Icons.light_mode_outlined),
              ),
              GlassSlider(
                label: 'Volume',
                size: GlassSliderSize.sm,
                color: const Color(0xFF30D158),
                value: _volume,
                onChanged: (v) => setState(() => _volume = v),
              ),
            ]),
            _section('Switch', 'Tap, or drag the knob; it swells into a lens as it crosses.', [
              GlassSwitch(
                label: 'Notifications',
                description: 'Banners and sounds',
                value: _notifications,
                onChanged: (v) => setState(() => _notifications = v),
              ),
              GlassSwitch(
                label: 'Wi-Fi',
                size: GlassSwitchSize.lg,
                color: const Color(0xFF30D158),
                value: _wifi,
                onChanged: (v) => setState(() => _wifi = v),
              ),
              const GlassSwitch(label: 'Disabled', value: true, onChanged: null),
            ]),
            _section('Checkbox', 'A cap of glass over the box; press and hold it.', [
              GlassCheckbox(label: 'Remember this device', value: _remember, onChanged: (v) => setState(() => _remember = v)),
              GlassCheckbox(label: 'Circle', shape: GlassCheckboxShape.circle, value: _circle, onChanged: (v) => setState(() => _circle = v)),
              GlassCheckbox(
                label: 'I agree to the terms',
                description: 'Large, in green',
                size: GlassCheckboxSize.lg,
                color: const Color(0xFF16A34A),
                value: _terms,
                onChanged: (v) => setState(() => _terms = v),
              ),
              const GlassCheckbox(label: 'Disabled', value: true, onChanged: null),
            ]),
            _section('Text field', 'A field of glass; focused, a ring runs round it.', [
              const GlassTextField(label: 'Seeker', hint: 'Your name', prefix: Icon(Icons.person_outline)),
              GlassTextField(
                label: 'Mantra',
                hint: 'Om …',
                textInputAction: TextInputAction.done,
                errorText: _mantraError,
                onChanged: (v) => setState(() => _mantraError = v.isNotEmpty && !v.toLowerCase().startsWith('om') ? 'A mantra here begins with Om' : null),
                suffix: const Icon(Icons.graphic_eq),
              ),
              const GlassTextField(label: 'Reflection', hint: 'What stayed with you from the Gita today?', maxLines: null, minLines: 3),
            ]),
            _section('Surfaces', 'Select, menus, a popover, a dialog and search: glass that opens out of its control.', [
              GlassSelect<String>(
                label: 'Delivery',
                placeholder: 'Choose a speed',
                value: _speed,
                onChanged: (v) => setState(() => _speed = v),
                options: const [
                  GlassSelectOption(value: 'standard', label: 'Standard'),
                  GlassSelectOption(value: 'express', label: 'Express'),
                  GlassSelectOption(value: 'same-day', label: 'Same day'),
                  GlassSelectOption(value: 'pickup', label: 'Pickup (closed today)', enabled: false),
                ],
              ),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  GlassDropdownMenu(
                    label: 'Options',
                    height: 48,
                    paddingX: 24,
                    fontSize: 15,
                    over: GlassPopupOver.center,
                    trailingIcon: const GlassChevron(),
                    items: [
                      GlassDropdownMenuItem(icon: const Icon(Icons.edit_outlined), label: const Text('Rename'), onSelected: () {}),
                      GlassDropdownMenuItem(icon: const Icon(Icons.copy_outlined), label: const Text('Duplicate'), onSelected: () {}),
                      const GlassDropdownMenuSeparator(),
                      GlassDropdownMenuItem(icon: const Icon(Icons.delete_outline), label: const Text('Delete'), destructive: true, onSelected: () {}),
                    ],
                  ),
                  GlassDropdownMenu(
                    label: 'Actions',
                    height: 48,
                    paddingX: 24,
                    fontSize: 15,
                    trailingIcon: const GlassChevron(),
                    items: [
                      GlassDropdownMenuItem(icon: const Icon(Icons.edit_outlined), label: const Text('Rename'), onSelected: () {}),
                      GlassDropdownMenuItem(icon: const Icon(Icons.share_outlined), label: const Text('Share'), onSelected: () {}),
                    ],
                  ),
                  GlassMenu(
                    icon: const Icon(Icons.tune),
                    label: 'View',
                    items: [
                      GlassMenuGroup(children: [
                        const GlassMenuLabel('Show'),
                        GlassMenuCheckboxItem(label: const Text('Sidebar'), checked: _sidebar, onChanged: (v) => setState(() => _sidebar = v)),
                      ]),
                      const GlassMenuSeparator(),
                      GlassMenuRadioGroup<String>(
                        value: _sort,
                        onChanged: (v) => setState(() => _sort = v),
                        children: const [
                          GlassMenuRadioItem(value: 'name', label: Text('Name')),
                          GlassMenuRadioItem(value: 'size', label: Text('Size')),
                        ],
                      ),
                      GlassMenuSub(
                        icon: const Icon(Icons.drive_file_move_outline),
                        label: const Text('Move to'),
                        items: [
                          GlassMenuItem(label: const Text('Favourites'), onSelected: () {}),
                          GlassMenuItem(label: const Text('Archive'), onSelected: () {}),
                        ],
                      ),
                      GlassMenuItem(label: const Text('Refresh'), trailing: const GlassMenuShortcut('⌘R'), onSelected: () {}),
                    ],
                  ),
                  GlassPopover(
                    icon: const Icon(Icons.alarm),
                    label: _reminder,
                    children: [
                      const GlassPopoverTitle('Remind me'),
                      const GlassPopoverDescription('We will send one notification, then leave you alone.'),
                      for (final t in ['In an hour', 'Tonight at 8'])
                        GlassPopoverClose(alignment: MainAxisAlignment.start, onPressed: () => setState(() => _reminder = t), child: Text(t)),
                    ],
                  ),
                  Builder(
                    builder: (context) => GlassButton(
                      icon: const Icon(Icons.edit_outlined),
                      iconPosition: GlassIconPosition.start,
                      onPressed: () async {
                        final field = TextEditingController(text: _board);
                        final saved = await showGlassDialog<bool>(
                          context: context,
                          builder: (context) => GlassDialog(
                            children: [
                              const GlassDialogTitle('Rename Board'),
                              const GlassDialogDescription('Everyone on the team will see the new name.'),
                              GlassDialogField(controller: field, semanticLabel: 'Board name'),
                              const GlassDialogFooter(children: [
                                GlassDialogClose<bool>(value: false, child: Text('Cancel')),
                                GlassDialogClose<bool>(value: true, variant: GlassDialogCloseVariant.solid, child: Text('Save')),
                              ]),
                            ],
                          ),
                        );
                        if (saved == true && field.text.trim().isNotEmpty) setState(() => _board = field.text.trim());
                      },
                      child: Text(_board),
                    ),
                  ),
                ],
              ),
              LayoutBuilder(
                builder: (context, box) => GlassSearch(
                  key: ValueKey(_arrivals),
                  label: 'Search',
                  placeholder: 'Search',
                  width: math.min(448, box.maxWidth),
                  limit: 3,
                  layers: SearchScene.layers,
                  arrive: _arrivals > 0,
                ),
              ),
              // As a field summoned on a shortcut would: built anew, it arrives.
              GlassButton(onPressed: () => setState(() => _arrivals++), child: const Text('Summon the search')),
            ]),
            _section('Page ripple', 'Press the page: it leans in towards you, lets go, and a ripple runs out.', [
              LayoutBuilder(builder: (context, box) => ClipRect(child: GlassPageRipple(child: RippleScene.page(width: math.min(720, box.maxWidth), height: 420)))),
            ]),
            _section('Accordion', 'Pills that grow into cards; tiles that part to let one open.', [
              LayoutBuilder(builder: (context, box) => AccordionScene.pills(width: math.min(576, box.maxWidth), height: 470)),
              LayoutBuilder(builder: (context, box) => AccordionScene.tiles(width: math.min(448, box.maxWidth))),
            ]),
            _section('Toast', 'Notify: the page leans in where the toast will stand, and a ripple runs out as it arrives. A press opens the pile into a list; swipe one away.', [
              LayoutBuilder(builder: (context, box) => SizedBox(width: math.min(720, box.maxWidth), height: 440, child: MediaQuery.removePadding(context: context, removeTop: true, removeBottom: true, child: const ClipRect(child: ToastScene())))),
              LayoutBuilder(builder: (context, box) => SizedBox(width: math.min(720, box.maxWidth), height: 440, child: MediaQuery.removePadding(context: context, removeTop: true, removeBottom: true, child: const ClipRect(child: ToastScene(kind: 'types'))))),
            ]),
            _section('Sweep', 'A page that turns behind a wave of colour: it leans in while the work runs, and the next page is behind the wave. Each turns its own box here; put GlassSweep over the app for a whole screen.', [
              LayoutBuilder(builder: (context, box) => SizedBox(width: math.min(720, box.maxWidth), height: 420, child: const ClipRect(child: SweepScene(kind: 'offer')))),
              LayoutBuilder(builder: (context, box) => SizedBox(width: math.min(720, box.maxWidth), height: 560, child: const ClipRect(child: SweepScene(kind: 'options')))),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, String note, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: 0)),
          const SizedBox(height: 2),
          Text(note, style: TextStyle(fontSize: 13, color: _muted, letterSpacing: 0)),
          const SizedBox(height: 16),
          Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: children),
        ],
      ),
    );
  }

  /// Wide parts scroll sideways on a narrow phone instead of overflowing.
  Widget _scrollable(Widget child) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: child),
      );

  Widget _event(String title, String note, Color colour) => GlassChoice(
        child: SizedBox(
          height: 32.75,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 10),
              Builder(
                builder: (context) {
                  final ink = DefaultTextStyle.of(context).style.color!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 13, height: 1.25, fontWeight: FontWeight.w600)),
                      Text(note, style: TextStyle(color: ink.withValues(alpha: 0.6), fontSize: 11, height: 1.4, fontWeight: FontWeight.w500)),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      );
}

/// Colourful stripes drifting slowly behind the glass, so its bend and frost show.
class _Picture extends StatefulWidget {
  const _Picture({required this.height, required this.child});
  final double height;
  final Widget child;

  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> with SingleTickerProviderStateMixin {
  late final _drift = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  static const _colours = [Color(0xFF0A84FF), Color(0xFFFF375F), Color(0xFFFFD60A), Color(0xFF30D158), Color(0xFFBF5AF2), Color(0xFFFF9F0A)];

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _drift,
                builder: (context, _) => CustomPaint(painter: _Stripes(_drift.value, _colours)),
              ),
            ),
            Positioned.fill(child: widget.child),
          ],
        ),
      ),
    );
  }
}

class _Stripes extends CustomPainter {
  _Stripes(this.t, this.colours);
  final double t;
  final List<Color> colours;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xFFF5F5F7), BlendMode.src);
    const w = 44.0;
    final shift = t * w * colours.length;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.35);
    final span = size.width + size.height;
    var i = 0;
    for (var x = -span - shift; x < span; x += w, i++) {
      canvas.drawRect(Rect.fromLTWH(x, -span, w * 0.55, span * 2), Paint()..color = colours[i % colours.length]);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Stripes old) => old.t != t;
}

/// The comparison scenes, at the sizes they were built for (the site's desktop layout): on a
/// phone they scroll both ways.
class _Scenes extends StatelessWidget {
  const _Scenes();

  static final _all = <(String, String, Widget Function())>[
    ('Buttons (phase 0)', 'demo', () => const GlassScope(child: DemoPage())),
    ('Compare', 'compare', () => const CompareScene()),
    ('Droplets', 'droplet', () => const DropletScene()),
    ('Choice', 'choice', () => const ChoiceScene()),
    ('Badge', 'badge', () => const BadgeScene()),
    ('Card', 'card', () => const CardScene()),
    ('Tabs', 'tabs', () => const TabsScene()),
    ('Button Group', 'group', () => const GroupScene()),
    ('Action Button', 'action', () => const ActionScene()),
    ('Slide to Confirm', 'slide', () => const SlideScene()),
    ('Slider', 'slider', () => const SliderScene()),
    ('Switch', 'switch', () => const SwitchScene()),
    ('Checkbox', 'checkbox', () => const CheckboxScene()),
    ('Select', 'select', () => const SelectScene()),
    ('Dropdown Menu', 'dropdown', () => const DropdownScene()),
    ('Popover', 'popover', () => const PopoverScene()),
    ('Menu', 'menu', () => const MenuScene()),
    ('Dialog', 'dialog', () => const DialogScene()),
    ('Search', 'search', () => const SearchScene()),
    ('Accordion', 'accordion', () => const AccordionScene(kind: 'pills')),
    ('Accordion, tiles', 'accordion', () => const AccordionScene(kind: 'tiles')),
    ('Page ripple', 'ripple', () => const RippleScene()),
    ('Toast', 'toast', () => const ToastScene(kind: '')),
    ('Toast, types', 'toast', () => const ToastScene(kind: 'types')),
    ('Sweep', 'sweep', () => const SweepScene(kind: 'offer')),
    ('Sweep, options', 'sweep', () => const SweepScene(kind: 'options')),
    ('Sweep, a route', 'sweep', () => const SweepScene(kind: 'route')),
    ('Sweep, a slide', 'sweep', () => const SweepScene(kind: 'slide')),
    ('Navigation and tab bars', 'bars', () => const BarsScene()),
    ('Glass across routes', 'hero', () => const HeroScene()),
    ('Pull to refresh', 'refresh', () => const RefreshScene()),
    ('Sheet', 'sheet', () => const SheetScene()),
    ('Context menu', 'context', () => const ContextMenuScene()),
    ('Vibrant text', 'vibrant', () => const VibrantScene()),
    ('App bar', 'appbar', () => const AppBarScene()),
    ('Tuner', 'tuner', () => const TunerScene()),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        for (final (title, scene, build) in _all)
          ListTile(
            title: Text(title),
            subtitle: Text('SCENE=$scene'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _SceneView(title: title, scene: build()))),
          ),
      ],
    );
  }
}

class _SceneView extends StatelessWidget {
  const _SceneView({required this.title, required this.scene});
  final String title;
  final Widget scene;

  @override
  Widget build(BuildContext context) {
    // A droplet scene splits when told to: a button here does it.
    final droplet = scene is DropletScene;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (droplet)
            TextButton(
              onPressed: () => DropletScene.go.value = !DropletScene.go.value,
              child: const Text('Split / merge'),
            ),
        ],
      ),
      body: scene is GlassScope
          ? scene
          : LayoutBuilder(
              builder: (context, c) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SingleChildScrollView(
                  child: SizedBox(width: math.max(c.maxWidth, 800), height: math.max(c.maxHeight, 640), child: scene),
                ),
              ),
            ),
    );
  }
}
