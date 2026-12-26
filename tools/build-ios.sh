#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Для сборки iPhone нужен Mac с Xcode." >&2
  exit 1
fi
flutter pub get
flutter test --no-pub
flutter build ios --release --no-codesign --no-pub
open ios/Runner.xcworkspace
