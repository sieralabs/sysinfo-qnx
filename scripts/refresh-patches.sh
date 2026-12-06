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
replacement_started=0
install_started=0
rm -rf "$STAGE" "$BACKUP"
mkdir -p "$PATCHES" "$STAGE" "$BACKUP"
cleanup() {
    rm -rf "$STAGE"
    if ((replacement_started)); then
        if ((install_started)); then
            for patch in "${generated[@]}"; do
                rm -f "$PATCHES/$(basename "$patch")"
            done
        fi
        if compgen -G "$BACKUP/*.patch" >/dev/null; then
            if mv "$BACKUP"/*.patch "$PATCHES/" 2>/dev/null; then
                rm -rf "$BACKUP"
            else
                echo "rollback failed; original patches are preserved in $BACKUP" >&2
            fi
        else
            rm -rf "$BACKUP"
        fi
    else
        rm -rf "$BACKUP"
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
replacement_started=1
existing=("$PATCHES"/*.patch)
if ((${#existing[@]})); then
    mv "${existing[@]}" "$BACKUP/"
fi
install_started=1
for patch in "${generated[@]}"; do
    mv "$patch" "$PATCHES/$(basename "$patch")"
done
replacement_started=0
install_started=0
rm -rf "$BACKUP"
printf 'wrote %s patch file(s)\n' "${#generated[@]}"
