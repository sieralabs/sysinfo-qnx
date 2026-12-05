#!/usr/bin/env bash
# Atomically refresh patches/ from the commit series in build/sysinfo.
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BASE=${PINNED_SHA:-2dc5b474121117461ab469b096b8df1ba6bdba7a}
DEST="$ROOT/build/sysinfo"
[ -d "$DEST/.git" ] || { echo "run scripts/fetch-upstream.sh first" >&2; exit 1; }
cd "$DEST"
mkdir -p "$ROOT/patches"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
/usr/bin/git format-patch --output-directory "$TMP" "$BASE..HEAD"
shopt -s nullglob
generated=("$TMP"/*.patch)
if ((${#generated[@]} == 0)); then
    echo "no commits found above $BASE; keeping existing patches" >&2
    exit 1
fi
rm -f "$ROOT/patches"/*.patch
mv "$TMP"/*.patch "$ROOT/patches/"
printf 'wrote %s patch file(s)\n' "${#generated[@]}"
