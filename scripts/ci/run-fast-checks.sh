#!/usr/bin/env bash
set -euo pipefail
if command -v xcodebuild >/dev/null 2>&1; then
  echo "Running Flapline fast checks via xcodebuild."
  xcodebuild \
    -project SplitFlap.xcodeproj \
    -scheme SplitFlap \
    -configuration Release \
    -derivedDataPath build \
    ONLY_ACTIVE_ARCH=NO \
    build

  for suite in Tests/*.swift; do
    echo "Running $suite"
    binary="build/$(basename "$suite" .swift)"
    swiftc -module-cache-path "$PWD/build/modules" SplitFlap/*.swift "$suite" \
      -framework ScreenSaver -o "$binary"
    "$binary"
  done
else
  echo "xcodebuild is unavailable on this runner; skipping the macOS build step."
  echo "Flapline must be validated on a macOS runner before release."
fi

if grep -q 'DispatchQueue\.main\.asyncAfter' SplitFlap/DisplayClock.swift; then
  echo "DisplayClock must not schedule wave work with DispatchQueue.main.asyncAfter."
  exit 1
fi

awk '
  /(static let|static var|lazy var).*DateFormatter/ {
    in_cached_formatter = 1
  }
  /(Foundation\.)?DateFormatter[[:space:]]*\(/ && !in_cached_formatter {
    print "DisplayClock must cache DateFormatter instances instead of constructing them on the tick path."
    exit 1
  }
  in_cached_formatter && /^[[:space:]]*}\(\)/ {
    in_cached_formatter = 0
  }
' SplitFlap/DisplayClock.swift

if ! grep -q 'let dimensionsChanged =' SplitFlap/CharacterGrid.swift; then
  echo "CharacterGrid must distinguish grid dimension changes from same-grid resizes."
  exit 1
fi

if ! grep -q 'panel.resize(to: ps, scale: scale)' SplitFlap/CharacterGrid.swift; then
  echo "CharacterGrid must resize existing panels when grid dimensions are unchanged."
  exit 1
fi

if ! grep -q 'func resize(to size: CGSize, scale: CGFloat)' SplitFlap/SplitFlapPanel.swift; then
  echo "SplitFlapPanel must expose a layer-preserving resize path."
  exit 1
fi

if grep -q 'CATextLayer\|NSBitmapImageRep' SplitFlap/SplitFlapPanel.swift; then
  echo "SplitFlapPanel must use pre-rendered IOSurface glyph contents instead of text layers or bitmap reps."
  exit 1
fi

if ! grep -q 'import IOSurface' SplitFlap/SplitFlapPanel.swift; then
  echo "SplitFlapPanel must render cached glyph contents through IOSurface."
  exit 1
fi

bash scripts/ci/check-action-pins.sh
bash scripts/ci/test-action-pins.sh

python3 scripts/ci/check-native-contract.py
python3 -B scripts/ci/test-native-contract.py
python3 -B scripts/ci/test-nightly-health.py
