# liquid_glass_ui

Liquid glass widgets for Flutter, drawn with a fragment shader over the real backdrop.
A port of [Liquid Glass UI](https://github.com/bilalgursen/liquid-glass) by Bilal Abdullah Gürşen (MIT).

Status: phase 0 (a spike). Only `GlassButton` exists. See [PLAN.md](PLAN.md).

```dart
GlassScope(                       // once, near the top: pointer light and surface colour
  child: GlassButton(
    onPressed: () {},
    child: const Text('Get started'),
  ),
)
```

Needs Impeller (iOS, Android, macOS). Where it isn't available (web), buttons fall back to a plain frosted look.

Run the demo: `cd example && flutter run -d macos`.
