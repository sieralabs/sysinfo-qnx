#!/usr/bin/env bash
# Refresh patches/ from the commit series in build/sysinfo. The Lane A patch
# names are preserved because Lanes B and C own the 0002/0003 slots.
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BASE=${PINNED_SHA:-2dc5b474121117461ab469b096b8df1ba6bdba7a}
DEST="$ROOT/build/sysinfo"
[ -d "$DEST/.git" ] || { echo "run scripts/fetch-upstream.sh first" >&2; exit 1; }
cd "$DEST"
mkdir -p "$ROOT/patches"
rm -f "$ROOT/patches"/*.patch
/usr/bin/git format-patch --output-directory "$ROOT/patches" "$BASE..HEAD"
printf 'wrote %s patch file(s)\n' "$(find "$ROOT/patches" -name '*.patch' | wc -l)"
