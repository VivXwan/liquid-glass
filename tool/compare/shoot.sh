#!/bin/zsh
# shoot.sh OUT_DIR NAME [dart-define ...]: build the example in capture mode, run it, copy the PNG
# to OUT_DIR/NAME.png. Example: tool/compare/shoot.sh /tmp/shots cmp SCENE=compare PRESS=Clear
set -e
outdir=$1; name=$2; shift 2
defs=(--dart-define=CAPTURE=$name.png)
for d in "$@"; do defs+=(--dart-define=$d); done
cd "$(dirname $0)/../../example"
flutter build macos --debug $defs 2>&1 | grep -E "rror|✓"
out=$(timeout 60 ./build/macos/Build/Products/Debug/liquid_glass_ui_example.app/Contents/MacOS/liquid_glass_ui_example 2>&1 | tr -s ' ' | grep -E "captured|ERROR|rror:|Exception" | cut -c1-300)
echo "$out"
src=$(echo "$out" | sed -n 's/.*captured \(.*\.png\).*/\1/p')
mkdir -p "$outdir" && cp "$src" "$outdir/$name.png" && echo "-> $outdir/$name.png"
