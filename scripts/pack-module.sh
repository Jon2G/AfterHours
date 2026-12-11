#!/usr/bin/env bash
# Pack Magisk/KernelSU zip (shell + WebUI + AppCatalog.dex).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${OUT_DIR:-${ROOT}/out}"
OUT_DIR="$(cd "$OUT_DIR" 2>/dev/null && pwd || true)"
if [[ -z "$OUT_DIR" ]]; then
  OUT_DIR="${ROOT}/out"
  mkdir -p "$OUT_DIR"
  OUT_DIR="$(cd "$OUT_DIR" && pwd)"
fi
mkdir -p "$OUT_DIR" "$ROOT/bin"

SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [[ -z "$SDK" || ! -d "$SDK" ]]; then
  if [[ -d "${HOME}/Library/Android/sdk" ]]; then
    SDK="${HOME}/Library/Android/sdk"
  elif [[ -d "${HOME}/android/android-sdk" ]]; then
    SDK="${HOME}/android/android-sdk"
  fi
fi
if [[ ! -d "$SDK" ]]; then
  echo "Android SDK not found. Set ANDROID_HOME." >&2
  exit 1
fi
BT=$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -1 || true)
ANDROID_JAR=$(ls -d "$SDK"/platforms/android-* 2>/dev/null | sort -V | tail -1)/android.jar
D8="$BT/d8"
if [[ -z "$BT" || ! -x "$D8" || ! -f "$ANDROID_JAR" ]]; then
  echo "Need build-tools d8 and platforms android.jar under $SDK" >&2
  exit 1
fi

DEX_SRC="$ROOT/tools/AppCatalog.java"
DEX_OUT="$ROOT/bin/AppCatalog.dex"
JAVAC_BIN="${JAVA_HOME:+$JAVA_HOME/bin/}javac"
command -v "$JAVAC_BIN" >/dev/null 2>&1 || JAVAC_BIN=javac
DEX_BUILD=$(mktemp -d)
mkdir -p "$DEX_BUILD/classes"
"$JAVAC_BIN" -classpath "$ANDROID_JAR" -d "$DEX_BUILD/classes" "$DEX_SRC"
# Include nest/inner classes (e.g. AppCatalog$AppRow.class) for D8.
CLASS_FILES=()
while IFS= read -r f; do
  CLASS_FILES+=("$f")
done < <(find "$DEX_BUILD/classes" -name '*.class' | sort)
"$D8" --output "$DEX_BUILD" --lib "$ANDROID_JAR" "${CLASS_FILES[@]}"
cp "$DEX_BUILD/classes.dex" "$DEX_OUT"
rm -rf "$DEX_BUILD"
echo "Built $DEX_OUT"

VERSION=$(grep '^version=' "$ROOT/module.prop" | cut -d= -f2)
ZIP="$OUT_DIR/AfterHours-${VERSION}.zip"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

cp "$ROOT/module.prop" "$STAGE/"
cp "$ROOT/service.sh" "$STAGE/"
cp "$ROOT/customize.sh" "$STAGE/"
cp "$ROOT/uninstall.sh" "$STAGE/"
cp "$ROOT/config.prop" "$STAGE/"
cp "$ROOT/icon.svg" "$STAGE/"
cp "$ROOT/icon.png" "$STAGE/"
cp -R "$ROOT/webroot" "$STAGE/"
cp "$ROOT/icon.svg" "$STAGE/webroot/icon.svg"
cp "$ROOT/icon.png" "$STAGE/webroot/icon.png"
cp -R "$ROOT/META-INF" "$STAGE/"
mkdir -p "$STAGE/bin"
cp "$DEX_OUT" "$STAGE/bin/AppCatalog.dex"

chmod 755 "$STAGE/service.sh" "$STAGE/customize.sh" "$STAGE/uninstall.sh" 2>/dev/null || true

(
  cd "$STAGE"
  zip -r9 "$ZIP" . >/dev/null
)

echo "Packed: $ZIP"
ls -la "$ZIP"
