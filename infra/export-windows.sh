#!/usr/bin/env bash
# Build the Windows PC client into sim/build/windows/.
#
#   infra/export-windows.sh
#
# Then runs the exported package with the Linux release build of Godot, because
# some scripts that work in the editor don't compile in a release (#98).
#
# Installs Godot's export templates first if they're missing. The official
# download is 1.3 GB; only the x86_64 release templates for Windows and Linux
# are kept, in Godot's own templates folder (cache that folder in CI).
# GODOT_TEMPLATES_TPZ=<file> uses an archive that's already downloaded.
set -euo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PRESET="Windows Desktop"
OUT="$ROOT/sim/build/windows"
TEMPLATES=(windows_release_x86_64.exe linux_release.x86_64)

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fail() { echo "export-windows: $*" >&2; exit 1; }

# "4.7.2.stable.official.ed1daf0bf" -> 4.7.2 stable
IFS=. read -r major minor patch channel _ < <("$GODOT" --headless --version)
case "$patch" in *[!0-9]*) fail "can't read the Godot version" ;; esac
version="$major.$minor.$patch"
templates="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$version.$channel"

missing=0
for file in "${TEMPLATES[@]}"; do [ -f "$templates/$file" ] || missing=1; done
if [ "$missing" = 1 ]; then
  tpz="Godot_v$version-${channel}_export_templates.tpz"
  base="https://github.com/godotengine/godot/releases/download/$version-$channel"
  archive="${GODOT_TEMPLATES_TPZ:-$TMP/$tpz}"
  [ -f "$archive" ] || curl -fsSL -o "$archive" "$base/$tpz"
  curl -fsSL -o "$TMP/sums" "$base/SHA512-SUMS.txt"
  expected="$(awk -v name="$tpz" '$2 == name { print $1 }' "$TMP/sums")"
  [ -n "$expected" ] || fail "no checksum published for $tpz"
  echo "$expected  $archive" | sha512sum --check --quiet - || fail "$tpz doesn't match its checksum"
  mkdir -p "$templates"
  unzip -q -j -o "$archive" "${TEMPLATES[@]/#/templates/}" templates/version.txt -d "$TMP/templates"
  mv "$TMP/templates/"* "$templates/"
fi

mkdir -p "$OUT"
rm -f "$OUT"/*
"$GODOT" --headless --path "$ROOT/sim" --export-release "$PRESET" "$OUT/god-world.exe" 2>&1 | tee "$TMP/log"
# Godot can log an export error and still exit 0.
grep -qE '(^|[^A-Z_])(ERROR|SCRIPT ERROR):' "$TMP/log" && fail "errors in the export log"
for file in god-world.exe god-world.pck libgdsqlite.windows.template_release.x86_64.dll; do
  [ -s "$OUT/$file" ] || fail "$file is missing from the export"
done

# A release build takes the package next to it, and content/ from the folder
# above. The package has no Linux SQLite library, so nothing here saves.
mkdir "$TMP/run"
cp "$templates/linux_release.x86_64" "$TMP/run/god-world"
chmod +x "$TMP/run/god-world"
cp "$OUT/god-world.pck" "$TMP/run/"
cp -r "$ROOT/content" "$TMP/content"
check_release() { # <text it has to print> <arguments>...
  local expected="$1"
  shift
  timeout 60 "$TMP/run/god-world" --headless -- "$@" >"$TMP/release.log" 2>&1 \
    || { cat "$TMP/release.log" >&2; fail "the exported release failed with $*"; }
  if grep -q 'SCRIPT ERROR' "$TMP/release.log" || ! grep -q "$expected" "$TMP/release.log"; then
    cat "$TMP/release.log" >&2
    fail "script errors, or no '$expected', from the exported release with $*"
  fi
}
check_release '^smoke-test: main scene ready' --smoke-test
check_release '^run-ticks: finished at tick 60 ' --run-ticks 60
echo "export-windows: built, and its scripts run in a release build"
du -h "$OUT"/*
