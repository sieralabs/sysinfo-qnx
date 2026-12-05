#!/usr/bin/env bash
# Clone upstream sysinfo at the pinned SHA into build/sysinfo and apply the
# hackathon patch series. build/ is disposable and intentionally git-ignored.
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PINNED_SHA=${PINNED_SHA:-2dc5b474121117461ab469b096b8df1ba6bdba7a}
UPSTREAM=${UPSTREAM:-https://github.com/GuillaumeGomez/sysinfo.git}
DEST="$ROOT/build/sysinfo"

mkdir -p "$ROOT/build"
if [ ! -d "$DEST/.git" ]; then
    git clone "$UPSTREAM" "$DEST"
fi
cd "$DEST"
git fetch --tags "$UPSTREAM" '+refs/heads/*:refs/remotes/upstream/*'
git checkout --detach "$PINNED_SHA"
git reset --hard "$PINNED_SHA"
git clean -fdx
for patch in "$ROOT"/patches/*.patch; do
    [ -e "$patch" ] || continue
    git apply --check "$patch"
    git apply "$patch"
done
printf 'sysinfo pinned at %s with %s patch file(s) applied\n' "$PINNED_SHA" "$(find "$ROOT/patches" -name '*.patch' | wc -l)"
