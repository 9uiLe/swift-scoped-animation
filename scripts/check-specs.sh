#!/usr/bin/env bash
# 判断の仕様を検査する。TLA+ は TLC、実装は Swift の網羅テスト。
# SwiftUI の伝播はここでは見ない。macOS / iOS のホストテストが受け持つ。

set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"

python3 "$root/scripts/check-spec-claims.py"

jar="${TLA2TOOLS_JAR:-$root/.cache/tla2tools.jar}"
if [[ ! -f "$jar" ]]; then
  if [[ -f /opt/tla/tla2tools.jar ]]; then
    jar=/opt/tla/tla2tools.jar
  else
    mkdir -p "$root/.cache"
    curl -fsSL --retry 3 -o "$jar" \
      https://github.com/tlaplus/tlaplus/releases/download/v1.8.0/tla2tools.jar
  fi
fi

if ! command -v java >/dev/null 2>&1; then
  echo "java が見つかりません。TLC には Java 21 以降が必要です。" >&2
  exit 1
fi

mkdir -p "$root/.cache/tlc"
java -XX:+UseParallelGC -cp "$jar" tlc2.TLC \
  -workers auto \
  -nowarning \
  -metadir "$root/.cache/tlc" \
  -config "$root/Specs/ScopedAnimation.cfg" \
  "$root/Specs/ScopedAnimation.tla"

if ! command -v swift >/dev/null 2>&1; then
  echo "swift が見つかりません。判断の核の網羅テストには Swift 6.2 以降が必要です。" >&2
  exit 1
fi

# マニフェストがこの変数で SwiftUI ターゲットを外す。通常の .build とは混ぜない。
export SCOPED_ANIMATION_DECISION_ONLY=1
build_path="$root/.build/decision-specs"
swift test --package-path "$root" --build-path "$build_path"
swift test --package-path "$root" --build-path "$build_path" -c release
