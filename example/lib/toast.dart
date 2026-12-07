import 'package:flutter/material.dart';
import 'package:liquid_glass_ui/liquid_glass_ui.dart';

import 'popups.dart';

const _news = [
  (title: 'Event created', description: 'Friday, June 12 at 10:00', action: 'Undo'),
  (title: 'Message sent', description: 'To the whole design team', action: 'Undo'),
  (title: 'Hollis joined the board', description: 'They can edit the launch plan', action: 'Open'),
  (title: 'Invoice sent', description: 'Inès Moreau · \$240.00', action: 'View'),
];

/// The Toast demos (glass-toast-basic/types.tsx): Notify at the middle of the page, the stack at
/// its top end with "Notifications" over the open list. TOAST=types: one button per type and a
/// promise, the stack at the bottom end.
class ToastScene extends StatefulWidget {
  const ToastScene({super.key, this.kind = const String.fromEnvironment('TOAST')});
  final String kind;

  @override
  State<ToastScene> createState() => _ToastSceneState();
}

class _ToastSceneState extends State<ToastScene> {
  final _toasts = GlassToasts();
  int _count = 0, _uploads = 0;

  @override
  void initState() {
    super.initState();
    // TOAST_SEED=n: the capture starts with n toasts already shown (a pile to press).
    for (var i = 0; i < const int.fromEnvironment('TOAST_SEED'); i++) {
      _notify();
    }
  }

  @override
  void dispose() {
    _toasts.dispose();
    super.dispose();
  }

  void _notify() {
    final n = _news[_count++ % _news.length];
    _toasts.show(n.title, description: n.description, action: GlassToastButton(label: n.action));
  }

  /// An upload that takes two seconds, and fails every second time.
  void _send() {
    final ok = ++_uploads % 2 == 1;
    _toasts.promise(
      Future.delayed(const Duration(seconds: 2), () => ok ? null : throw StateError('Network error')),
      loading: const GlassToastMessage('Uploading photos…'),
      success: (_) => const GlassToastMessage('Photos uploaded', description: '12 photos added to Summer trip'),
      error: (_) => GlassToastMessage('Upload failed', description: 'Check your connection and try again.', action: GlassToastButton(label: 'Retry', onAction: _send)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final types = widget.kind == 'types';
    final buttons = types
        ? Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              GlassButton(onPressed: () => _toasts.success('Changes saved'), child: const Text('Success')),
              GlassButton(onPressed: () => _toasts.info('A new version is ready', description: 'Reload the page to use it.'), child: const Text('Info')),
              GlassButton(onPressed: () => _toasts.warning('Storage is almost full'), child: const Text('Warning')),
              GlassButton(onPressed: () => _toasts.error('Changes not saved', description: 'You are offline. Reconnect, then try again.'), child: const Text('Error')),
              GlassButton(onPressed: _send, child: const Text('Promise')),
            ],
          )
        : GlassButton(
            size: GlassButtonSize.lg,
            iconPosition: GlassIconPosition.start,
            icon: const Icon(Icons.notifications_none),
            onPressed: _notify,
            child: const Text('Notify'),
          );
    return Stage(
      child: GlassToaster(
        toasts: _toasts,
        title: types ? null : 'Notifications',
        side: types ? GlassToastSide.bottom : GlassToastSide.top,
        child: LayoutBuilder(
          builder: (context, box) => SizedBox(
            width: box.maxWidth,
            height: box.maxHeight,
            child: DemoGrid(
              centre: Offset(box.maxWidth / 2, box.maxHeight / 2),
              child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 384), child: buttons)),
            ),
          ),
        ),
      ),
    );
  }
}
