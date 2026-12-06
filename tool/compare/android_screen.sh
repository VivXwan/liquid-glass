#!/bin/zsh
# android_screen.sh BACKEND OUT.png [dart-define ...]: run the example on the connected Android
# device or emulator with Impeller's BACKEND (opengles or vulkan) and save a screenshot.
# The backend is set in the manifest for the build only; the manifest is restored after it.
#   ./android_screen.sh opengles gles.png SCENE=compare
#   ./android_screen.sh vulkan vulkan.png SCENE=compare
set -e
backend=$1; out=${2:A}; shift 2
A=${ADB:-adb}
PKG=com.example.liquid_glass_ui_example
cd ${0:A:h}/../../example
M=android/app/src/main/AndroidManifest.xml
orig=$(mktemp)
cp $M $orig
trap 'cp $orig $M; rm -f $orig' EXIT
python3 - "$M" "$backend" <<'PY'
import sys
p, b = sys.argv[1:]
s = open(p).read()
s = s.replace('    </application>', f'        <meta-data android:name="io.flutter.embedding.android.ImpellerBackend" android:value="{b}" />\n    </application>', 1)
open(p, 'w').write(s)
PY
defs=()
for d in "$@"; do defs+=(--dart-define=$d); done
flutter build apk --debug $defs 2>&1 | grep -E "rror|✓" || true
cp $orig $M
$A install -r build/app/outputs/flutter-apk/app-debug.apk >/dev/null
$A shell am force-stop $PKG; sleep 2
$A logcat -c
$A shell am start -n $PKG/.MainActivity >/dev/null
sleep 8
$A logcat -d -s flutter | grep -o "Using the Impeller rendering backend ([A-Za-z]*)" | tail -1
$A exec-out screencap -p > $out
echo "-> $out"
