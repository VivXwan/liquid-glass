import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'page.dart';

/// The original's Tabs demo (src/docs/demos/glass-tabs-basic.tsx): a large segmented control
/// of four ranges, at (40, 40) as tool/compare/tabs.mjs crops the site, its labels in Geist as
/// the site sets them. Below it, the icons demo and the custom one (rounded corners on a dark
/// track).
class TabsScene extends StatefulWidget {
  const TabsScene({super.key, this.dark});

  /// Left out: the app's light or dark mode.
  final bool? dark;

  @override
  State<TabsScene> createState() => _TabsSceneState();
}

class _TabsSceneState extends State<TabsScene> {
  String _range = 'week';
  String _layout = 'grid';
  String _plan = 'Yearly';

  static const _geist = TextStyle(fontFamily: 'Geist');

  @override
  Widget build(BuildContext context) {
    final page = (widget.dark ?? sceneDark(context)) ? const Color(0xFF121315) : const Color(0xFFECECEE);
    return GlassScope(
      surface: page,
      // PLAIN=true: the original's look where it cannot draw glass (tabs.mjs NOGL=1).
      reduceTransparency: const bool.fromEnvironment('PLAIN') ? true : null,
      child: Material(
        color: page,
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 60,
              children: [
                GlassTabs<String>(
                  semanticLabel: 'Range',
                  size: GlassTabsSize.lg,
                  textStyle: _geist,
                  value: _range,
                  onChanged: (v) => setState(() => _range = v),
                  options: const [
                    GlassTabOption(value: 'day', label: 'Day'),
                    GlassTabOption(value: 'week', label: 'Week'),
                    GlassTabOption(value: 'month', label: 'Month'),
                    GlassTabOption(value: 'year', label: 'Year'),
                  ],
                ),
                GlassTabs<String>(
                  semanticLabel: 'Layout',
                  size: GlassTabsSize.lg,
                  textStyle: _geist,
                  value: _layout,
                  onChanged: (v) => setState(() => _layout = v),
                  options: const [
                    GlassTabOption(value: 'list', label: 'List', icon: Icon(Icons.format_list_bulleted)),
                    GlassTabOption(value: 'grid', label: 'Grid', icon: Icon(Icons.grid_view_rounded)),
                    GlassTabOption(value: 'rows', label: 'Rows', icon: Icon(Icons.view_agenda_outlined)),
                  ],
                ),
                // Your own look: rounded corners, a dark track (glass-tabs-custom.tsx).
                GlassTabs<String>(
                  semanticLabel: 'Billing',
                  textStyle: _geist.copyWith(fontSize: 15, height: 1.5),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
