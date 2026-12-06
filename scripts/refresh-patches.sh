#!/usr/bin/env bash
# Atomically refresh patches/ from the commit series in build/sysinfo.
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BASE=${PINNED_SHA:-2dc5b474121117461ab469b096b8df1ba6bdba7a}
DEST="$ROOT/build/sysinfo"
[ -d "$DEST/.git" ] || { echo "run scripts/fetch-upstream.sh first" >&2; exit 1; }
cd "$DEST"
PATCHES="$ROOT/patches"
STAGE="$ROOT/patches.new.$$"
BACKUP="$ROOT/patches.old.$$"
rm -rf "$STAGE" "$BACKUP"
mkdir -p "$PATCHES" "$STAGE"
cleanup() {
    rm -rf "$STAGE"
    if [ -d "$BACKUP" ] && [ ! -d "$PATCHES" ]; then
        mv "$BACKUP" "$PATCHES"
    fi
}
trap cleanup EXIT
/usr/bin/git format-patch --output-directory "$STAGE" "$BASE..HEAD"
shopt -s nullglob
generated=("$STAGE"/*.patch)
if ((${#generated[@]} == 0)); then
    echo "no commits found above $BASE; keeping existing patches" >&2
    exit 1
fi
mv "$PATCHES" "$BACKUP"
if ! mv "$STAGE" "$PATCHES"; then
    mv "$BACKUP" "$PATCHES"
    echo "failed to install refreshed patches; restored previous series" >&2
    exit 1
fi
rm -rf "$BACKUP"
printf 'wrote %s patch file(s)\n' "${#generated[@]}"
